import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

typedef _Snap = QueryDocumentSnapshot<Map<String, dynamic>>;

class _Op {
  final DocumentReference<Map<String, dynamic>> ref;
  final String label;
  final String reason;
  final String? newStatus;

  const _Op(this.ref, this.label, this.reason, {this.newStatus});
}

class _Plan {
  final List<_Op> deletes = [];
  final List<_Op> fixes = [];
  final List<String> review = [];

  bool get isEmpty => deletes.isEmpty && fixes.isEmpty;
}

DateTime _when(_Snap d) {
  final t = d.data()['timestamp'];
  return t is Timestamp ? t.toDate() : DateTime(2000);
}

bool _blank(Map<String, dynamic> m, String key) =>
    (m[key] ?? '').toString().trim().isEmpty;

class DataCleanupScreen extends StatefulWidget {
  const DataCleanupScreen({super.key});

  @override
  State<DataCleanupScreen> createState() => _DataCleanupScreenState();
}

class _DataCleanupScreenState extends State<DataCleanupScreen> {
  final _db = FirebaseFirestore.instance;

  _Plan? _plan;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scan();
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _scan() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final plan = await _buildPlan();
      if (!mounted) return;
      setState(() {
        _plan = plan;
        _busy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not check the records: $e';
        _busy = false;
      });
    }
  }

  Future<_Plan> _buildPlan() async {
    final plan = _Plan();
    final att = await _db.collection('attendance').get();
    final grd = await _db.collection('grades').get();

    // Attendance: records with no year or term can never be approved or shown.
    final attKept = <_Snap>[];
    for (final d in att.docs) {
      final m = d.data();
      final name = (m['studentName'] ?? d.id).toString();

      if (_blank(m, 'year') || _blank(m, 'term')) {
        if (m['approved'] == true) {
          plan.review.add('Attendance for $name has no year or term, but is approved.');
        } else {
          plan.deletes.add(_Op(d.reference, name, 'Old record with no year or term'));
        }
        continue;
      }

      // Old lowercase statuses become the standard Present, Absent, Late.
      final s = (m['status'] ?? '').toString();
      final cap = s.isEmpty ? '' : s[0].toUpperCase() + s.substring(1).toLowerCase();
      if (cap != s && const ['Present', 'Absent', 'Late'].contains(cap)) {
        plan.fixes.add(_Op(d.reference, name, 'status "$s" → "$cap"', newStatus: cap));
      }

      attKept.add(d);
    }

    final attGroups = <String, List<_Snap>>{};
    for (final d in attKept) {
      final m = d.data();
      final key = [m['studentId'], m['date'], m['year'], m['subject'] ?? '', m['classId'] ?? '']
          .join('|');
      attGroups.putIfAbsent(key, () => []).add(d);
    }
    _duplicates(attGroups, 'attendance', plan);

    // Grades: results with no year or term are unreachable.
    final grdKept = <_Snap>[];
    for (final d in grd.docs) {
      final m = d.data();
      final name = (m['studentName'] ?? d.id).toString();

      if (_blank(m, 'year') || _blank(m, 'term')) {
        if (m['approved'] == true) {
          plan.review.add('Result for $name (${m['subject'] ?? ''}) has no year or term, but is approved.');
        } else {
          plan.deletes.add(_Op(d.reference, name, 'Old result with no year or term'));
        }
        continue;
      }
      grdKept.add(d);
    }

    final grdGroups = <String, List<_Snap>>{};
    for (final d in grdKept) {
      final m = d.data();
      final key = [m['studentId'], m['subject'], m['term'], m['year']].join('|');
      grdGroups.putIfAbsent(key, () => []).add(d);
    }
    _duplicates(grdGroups, 'result', plan);

    return plan;
  }

  // Keeps one record per group: an approved one if there is one, otherwise the newest.
  // Unapproved extras are deleted. Approved extras are never deleted automatically.
  void _duplicates(Map<String, List<_Snap>> groups, String kind, _Plan plan) {
    for (final docs in groups.values) {
      if (docs.length < 2) continue;

      docs.sort((a, b) => _when(b).compareTo(_when(a)));
      final approved = docs.where((d) => d.data()['approved'] == true).toList();
      final keep = approved.isNotEmpty ? approved.first : docs.first;

      for (final d in docs) {
        if (d.id == keep.id) continue;
        final name = (d.data()['studentName'] ?? d.id).toString();

        if (d.data()['approved'] == true) {
          plan.review.add('Duplicate approved $kind for $name. Check which one is right.');
        } else {
          plan.deletes.add(_Op(d.reference, name, 'Duplicate $kind (a newer one is kept)'));
        }
      }
    }
  }

  Future<void> _clean() async {
    final plan = _plan;
    if (plan == null || plan.isEmpty) return;

    // A record that is being deleted doesn't also need a status fix.
    final deletedIds = {for (final d in plan.deletes) d.ref.id};
    final fixes = plan.fixes.where((f) => !deletedIds.contains(f.ref.id)).toList();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clean up records?'),
        content: Text(
          'Delete ${plan.deletes.length} record${plan.deletes.length == 1 ? '' : 's'} '
              'and fix ${fixes.length} status${fixes.length == 1 ? '' : 'es'}.\n\n'
              'This cannot be undone. Approved records are not included.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clean up', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _busy = true);
    try {
      final writes = <void Function(WriteBatch)>[
        for (final f in fixes) (b) => b.update(f.ref, {'status': f.newStatus}),
        for (final d in plan.deletes) (b) => b.delete(d.ref),
      ];

      for (var i = 0; i < writes.length; i += 400) {
        final batch = _db.batch();
        for (final w in writes.skip(i).take(400)) {
          w(batch);
        }
        await batch.commit();
      }

      _snack('Deleted ${plan.deletes.length} and fixed ${fixes.length}.');
      await _scan();
    } catch (e) {
      if (!mounted) return;
      _snack('Stopped: $e. Run it again to finish.');
      setState(() => _busy = false);
    }
  }

  Widget _count(String label, int n, Color color) => Card(
    margin: const EdgeInsets.only(bottom: 8),
    child: ListTile(
      title: Text(label),
      trailing: Text(
        '$n',
        style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 18),
      ),
    ),
  );

  Widget _list(String title, List<String> lines) => Card(
    margin: const EdgeInsets.only(bottom: 8),
    child: ExpansionTile(
      title: Text(title),
      children: [
        for (final l in lines) ListTile(dense: true, title: Text(l)),
      ],
    ),
  );

  Widget _body(_Plan plan) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        _count('To delete', plan.deletes.length, Colors.red),
        _count('Statuses to fix', plan.fixes.length, Colors.orange),
        _count('Needs your review (not changed)', plan.review.length, Colors.blueGrey),
        const SizedBox(height: 4),
        const Text(
          'Approved records are never deleted automatically. Review them in Approve Records.',
          style: TextStyle(color: Colors.black54),
        ),
        const SizedBox(height: 12),
        if (plan.deletes.isNotEmpty)
          _list('Records to delete', [
            for (final d in plan.deletes.take(100)) '${d.label}: ${d.reason}',
          ]),
        if (plan.fixes.isNotEmpty)
          _list('Statuses to fix', [
            for (final f in plan.fixes.take(100)) '${f.label}: ${f.reason}',
          ]),
        if (plan.review.isNotEmpty)
          _list('Review by hand', plan.review.take(100).toList()),
        if (plan.isEmpty && plan.review.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: Text('Nothing to clean up. Records look good.')),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final plan = _plan;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Data Cleanup'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Check again',
            icon: const Icon(Icons.refresh),
            onPressed: _busy ? null : _scan,
          ),
        ],
      ),
      body: _busy && plan == null
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(_error!, textAlign: TextAlign.center),
        ),
      )
          : plan == null
          ? const SizedBox.shrink()
          : _body(plan),
      bottomNavigationBar: plan == null
          ? null
          : SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: SizedBox(
            height: 48,
            child: ElevatedButton.icon(
              onPressed: (_busy || plan.isEmpty) ? null : _clean,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
              ),
              icon: _busy
                  ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
                  : const Icon(Icons.cleaning_services),
              label: Text(plan.isEmpty ? 'Nothing to clean up' : 'Clean up'),
            ),
          ),
        ),
      ),
    );
  }
}