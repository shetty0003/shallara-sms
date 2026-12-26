import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shallara/admin_features/academic_settings_screen.dart';

typedef _Doc = QueryDocumentSnapshot<Map<String, dynamic>>;

const _attendanceStatuses = ['Present', 'Absent', 'Late'];
const _gradeFields = [
  'test1', 'test2', 'homework', 'classwork', 'exam', 'total', 'grade', 'comment',
];
const _numericGradeFields = {'test1', 'test2', 'homework', 'classwork', 'exam', 'total'};

bool _isPending(_Doc d) => d.data()['approved'] != true;

String _nameOf(Map<String, dynamic>? d) =>
    '${d?['firstName'] ?? ''} ${d?['lastName'] ?? ''}'.trim();

String _dateText(dynamic v) {
  if (v is Timestamp) {
    final d = v.toDate();
    return '${d.day}/${d.month}/${d.year}';
  }
  return v?.toString() ?? '';
}

DateTime _sortDate(dynamic v) {
  if (v is Timestamp) return v.toDate();
  return DateTime.tryParse(v?.toString() ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0);
}

Color _statusColor(String s) => switch (s) {
  'Present' => Colors.green,
  'Absent' => Colors.red,
  'Late' => Colors.orange,
  _ => Colors.grey,
};

class RecordsApprovalScreen extends StatefulWidget {
  const RecordsApprovalScreen({super.key});

  @override
  State<RecordsApprovalScreen> createState() => _RecordsApprovalScreenState();
}

class _RecordsApprovalScreenState extends State<RecordsApprovalScreen> {
  final _db = FirebaseFirestore.instance;

  String _type = 'attendance'; // or 'grades'
  AcademicConfig? _config;
  String? _year;
  String? _term;

  bool _loading = true;
  bool _busy = false;
  String? _error;

  Map<String, Map<String, dynamic>> _students = {};
  List<_Doc> _records = [];

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final snap = await AcademicConfig.docRef.get();
      final c = AcademicConfig.fromMap(snap.data());
      if (!mounted) return;
      setState(() {
        _config = c;
        _year = c.year;
        _term = c.term;
      });
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load academic settings: $e';
        _loading = false;
      });
    }
  }

  Future<void> _load() async {
    final year = _year;
    final term = _term;
    if (year == null || term == null) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final studentSnap = await _db
          .collection('users')
          .where('role', isEqualTo: 'student')
          .get();
      final recordSnap = await _db
          .collection(_type)
          .where('year', isEqualTo: year)
          .where('term', isEqualTo: term)
          .get();

      if (!mounted) return;
      setState(() {
        _students = {for (final s in studentSnap.docs) s.id: s.data()};
        _records = recordSnap.docs;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load records: $e';
        _loading = false;
      });
    }
  }

  // Records grouped by student, newest first.
  Map<String, List<_Doc>> get _byStudent {
    final map = <String, List<_Doc>>{};
    for (final d in _records) {
      final sid = (d.data()['studentId'] ?? '').toString();
      map.putIfAbsent(sid, () => []).add(d);
    }
    for (final list in map.values) {
      list.sort((a, b) {
        final da = _sortDate(a.data()['date'] ?? a.data()['timestamp']);
        final db = _sortDate(b.data()['date'] ?? b.data()['timestamp']);
        return db.compareTo(da);
      });
    }
    return map;
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _guard(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      await _load();
      if (!mounted) return;
      _snack(done);
    } catch (e) {
      if (!mounted) return;
      _snack('Could not save: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _approve(List<_Doc> docs, String done) => _guard(() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    var batch = _db.batch();
    var count = 0;
    for (final d in docs) {
      batch.update(d.reference, {
        'approved': true,
        'approvedBy': uid,
        'approvedAt': FieldValue.serverTimestamp(),
      });
      count++;
      if (count == 400) {
        await batch.commit();
        batch = _db.batch();
        count = 0;
      }
    }
    if (count > 0) await batch.commit();
  }, done);

  Future<void> _approveAllPending() async {
    final pending = _records.where(_isPending).toList();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(
          'Approve ${pending.length} ${_type == 'attendance' ? 'attendance' : 'grade'} '
              'records for $_term, $_year? Parents and students will see them.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Approve'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await _approve(pending, 'Approved ${pending.length} records.');
    }
  }

  Future<void> _editAttendance(_Doc d) async {
    var status = (d.data()['status'] ?? _attendanceStatuses.first).toString();
    if (!_attendanceStatuses.contains(status)) status = _attendanceStatuses.first;

    final chosen = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Edit attendance'),
          content: DropdownButtonFormField<String>(
            initialValue: status,
            items: _attendanceStatuses
                .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                .toList(),
            onChanged: (v) => setD(() => status = v ?? status),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, status),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (chosen == null) return;
    await _guard(() => d.reference.update({'status': chosen}), 'Attendance updated.');
  }

  Future<void> _editGrade(_Doc d) async {
    final data = d.data();
    final controllers = {
      for (final f in _gradeFields)
        f: TextEditingController(text: (data[f] ?? '').toString()),
    };

    final values = await showDialog<Map<String, String>>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Edit ${(data['subject'] ?? 'grade').toString()}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final f in _gradeFields)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: TextField(
                    controller: controllers[f],
                    keyboardType: _numericGradeFields.contains(f)
                        ? TextInputType.number
                        : TextInputType.text,
                    decoration: InputDecoration(
                      labelText: f.toUpperCase(),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, {
              for (final e in controllers.entries) e.key: e.value.text.trim(),
            }),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    // Dispose after the dialog's closing animation has finished.
    Future.delayed(const Duration(milliseconds: 300), () {
      for (final c in controllers.values) {
        c.dispose();
      }
    });

    if (values == null) return;

    final update = <String, dynamic>{};
    for (final f in _gradeFields) {
      final raw = values[f] ?? '';
      update[f] = _numericGradeFields.contains(f) ? (num.tryParse(raw) ?? raw) : raw;
    }
    await _guard(() => d.reference.update(update), 'Grade updated.');
  }

  Widget _recordTile(_Doc d) {
    final data = d.data();
    final approved = data['approved'] == true;

    final String title;
    final String subtitle;
    final Widget leading;

    if (_type == 'attendance') {
      final status = (data['status'] ?? '').toString();
      title = _dateText(data['date']);
      subtitle = status;
      leading = Icon(Icons.event_available, color: _statusColor(status));
    } else {
      title = (data['subject'] ?? 'Subject').toString();
      subtitle = 'Total ${data['total'] ?? '-'}  •  Grade ${data['grade'] ?? '-'}';
      leading = const Icon(Icons.grade_outlined, color: Colors.blue);
    }

    return ListTile(
      dense: true,
      leading: leading,
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            approved ? Icons.verified : Icons.hourglass_top,
            size: 18,
            color: approved ? Colors.green : Colors.orange,
          ),
          if (!approved)
            IconButton(
              tooltip: 'Approve',
              icon: const Icon(Icons.check_circle_outline, color: Colors.green),
              onPressed: _busy ? null : () => _approve([d], 'Approved.'),
            ),
          IconButton(
            tooltip: 'Edit',
            icon: const Icon(Icons.edit_outlined),
            onPressed: _busy
                ? null
                : () {
              if (_type == 'attendance') {
                _editAttendance(d);
              } else {
                _editGrade(d);
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(_error!, textAlign: TextAlign.center),
        ),
      );
    }

    final label = _type == 'attendance' ? 'attendance' : 'grade';
    if (_records.isEmpty) {
      return Center(child: Text('No $label records for $_term, $_year.'));
    }

    final grouped = _byStudent;
    final sids = grouped.keys.toList()
      ..sort((a, b) => _nameOf(_students[a])
          .toLowerCase()
          .compareTo(_nameOf(_students[b]).toLowerCase()));

    final pendingCount = _records.where(_isPending).length;

    return Column(
      children: [
        if (pendingCount > 0)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: SizedBox(
              width: double.infinity,
              height: 44,
              child: ElevatedButton.icon(
                onPressed: _busy ? null : _approveAllPending,
                style: ElevatedButton.styleFrom(backgroundColor: Colors.teal),
                icon: const Icon(Icons.done_all, color: Colors.white),
                label: Text(
                  'Approve all pending ($pendingCount)',
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ),
          ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              for (final sid in sids)
                _studentCard(sid, grouped[sid]!),
            ],
          ),
        ),
      ],
    );
  }

  Widget _studentCard(String sid, List<_Doc> items) {
    final pending = items.where(_isPending).toList();
    final name = _nameOf(_students[sid]);
    final label = name.isEmpty ? 'Unknown student' : name;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ExpansionTile(
        title: Text(label),
        subtitle: Text(
          '${pending.length} pending  •  ${items.length - pending.length} approved',
        ),
        children: [
          for (final d in items) _recordTile(d),
          if (pending.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(8),
              child: TextButton.icon(
                onPressed: _busy
                    ? null
                    : () => _approve(pending, 'Approved for $label.'),
                icon: const Icon(Icons.done_all),
                label: Text('Approve all ${pending.length} for $label'),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cfg = _config;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Approve Records'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
      ),
      body: cfg == null
          ? (_error != null
          ? Center(child: Text(_error!))
          : const Center(child: CircularProgressIndicator()))
          : Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'attendance', label: Text('Attendance')),
                ButtonSegment(value: 'grades', label: Text('Grades')),
              ],
              selected: {_type},
              onSelectionChanged: (s) {
                setState(() => _type = s.first);
                _load();
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _year,
                    decoration: const InputDecoration(
                      labelText: 'Year',
                      border: OutlineInputBorder(),
                    ),
                    items: cfg.yearOptions
                        .map((y) => DropdownMenuItem(value: y, child: Text(y)))
                        .toList(),
                    onChanged: (v) {
                      setState(() => _year = v);
                      _load();
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _term,
                    decoration: const InputDecoration(
                      labelText: 'Term',
                      border: OutlineInputBorder(),
                    ),
                    items: AcademicConfig.terms
                        .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                        .toList(),
                    onChanged: (v) {
                      setState(() => _term = v);
                      _load();
                    },
                  ),
                ),
              ],
            ),
          ),
          Expanded(child: _body()),
        ],
      ),
    );
  }
}