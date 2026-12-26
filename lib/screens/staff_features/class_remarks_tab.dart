import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shallara/admin_features/academic_settings_screen.dart';
import 'package:shallara/shared/report_model.dart';

class _Row {
  final String uid;
  final String name;
  final String customId;
  final String reportId;
  final TextEditingController remark = TextEditingController();
  bool exists = false;
  bool published = false;
  bool saving = false;
  String saved = '';

  _Row(this.uid, this.name, this.customId, this.reportId);

  bool get changed => remark.text.trim() != saved;
}

class ClassRemarksTab extends StatefulWidget {
  final String classId;

  const ClassRemarksTab({super.key, required this.classId});

  @override
  State<ClassRemarksTab> createState() => _ClassRemarksTabState();
}

class _ClassRemarksTabState extends State<ClassRemarksTab> {
  final _db = FirebaseFirestore.instance;

  bool _loading = true;
  String? _error;
  String _year = '';
  String _term = '';
  List<_Row> _rows = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final r in _rows) {
      r.remark.dispose();
    }
    super.dispose();
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final cfg = AcademicConfig.fromMap((await AcademicConfig.docRef.get()).data());

      final studentsSnap = await _db
          .collection('users')
          .where('role', isEqualTo: 'student')
          .where('classId', isEqualTo: widget.classId)
          .get();

      final rows = studentsSnap.docs.map((d) {
        final m = d.data();
        final name = '${m['firstName'] ?? ''} ${m['lastName'] ?? ''}'.trim();
        return _Row(
          d.id,
          name.isEmpty ? 'Unnamed student' : name,
          (m['customId'] ?? '').toString(),
          reportDocId(cfg.year, cfg.term, d.id),
        );
      }).toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

      // Each report is read by its ID, which the rules check one document at a time.
      final snaps = await Future.wait(
        rows.map((r) => _db.collection('reports').doc(r.reportId).get()),
      );

      for (var i = 0; i < rows.length; i++) {
        final data = snaps[i].data();
        rows[i]
          ..exists = snaps[i].exists
          ..published = data?['published'] == true
          ..saved = (data?['remark'] ?? '').toString()
          ..remark.text = rows[i].saved;
      }

      for (final old in _rows) {
        old.remark.dispose();
      }

      if (!mounted) return;
      setState(() {
        _year = cfg.year;
        _term = cfg.term;
        _rows = rows;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load the class: $e';
        _loading = false;
      });
    }
  }

  Future<void> _save(_Row r) async {
    final text = r.remark.text.trim();
    if (text.length > 500) {
      _snack('Keep the remark under 500 characters.');
      return;
    }

    setState(() => r.saving = true);
    try {
      await _db.collection('reports').doc(r.reportId).update({'remark': text});
      if (!mounted) return;
      setState(() => r.saved = text);
      _snack('Remark saved for ${r.name}.');
    } on FirebaseException catch (e) {
      if (!mounted) return;
      _snack(e.code == 'permission-denied'
          ? 'This report is published. Ask the admin to unpublish it to change the remark.'
          : 'Could not save (${e.code}).');
    } finally {
      if (mounted) setState(() => r.saving = false);
    }
  }

  Widget _statusChip(String label, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: color.withOpacity(0.12),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      label,
      style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
    ),
  );

  Widget _card(_Row r) {
    final String label;
    final Color color;
    if (!r.exists) {
      label = 'Not built';
      color = Colors.grey;
    } else if (r.published) {
      label = 'Published (locked)';
      color = Colors.green;
    } else {
      label = 'Draft';
      color = Colors.orange;
    }

    final canEdit = r.exists && !r.published && !r.saving;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    r.name,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                Text(r.customId, style: const TextStyle(color: Colors.black54)),
                const SizedBox(width: 8),
                _statusChip(label, color),
              ],
            ),
            const SizedBox(height: 8),
            if (!r.exists)
              const Text(
                'The admin has not built this report yet.',
                style: TextStyle(color: Colors.black54),
              )
            else ...[
              TextField(
                controller: r.remark,
                enabled: canEdit,
                maxLines: 3,
                maxLength: 500,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: "Class teacher's remark",
                  border: const OutlineInputBorder(),
                  helperText: r.published ? 'Locked: the report is published.' : null,
                ),
              ),
              if (!r.published)
                Align(
                  alignment: Alignment.centerRight,
                  child: ElevatedButton(
                    onPressed: (canEdit && r.changed) ? () => _save(r) : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.teal,
                      foregroundColor: Colors.white,
                    ),
                    child: r.saving
                        ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                        : const Text('Save remark'),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(_error!, textAlign: TextAlign.center),
        ),
      );
    }

    if (_rows.isEmpty) {
      return const Center(child: Text('No students in this class yet.'));
    }

    final built = _rows.where((r) => r.exists).length;
    final published = _rows.where((r) => r.published).length;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
            '$_term, $_year  •  $built of ${_rows.length} reports built  •  $published published',
            style: const TextStyle(color: Colors.black54),
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            itemCount: _rows.length,
            itemBuilder: (context, i) => _card(_rows[i]),
          ),
        ),
      ],
    );
  }
}