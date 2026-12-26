import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shallara/admin_features/curriculum_seed.dart';
import 'package:shallara/admin_features/subject_catalogue_screen.dart';
import 'package:shallara/shared/curriculum_model.dart';

String _nameOf(Map<String, dynamic>? d) =>
    '${d?['firstName'] ?? ''} ${d?['lastName'] ?? ''}'.trim();

class _Staff {
  final String uid;
  final String name;
  final String customId;

  const _Staff(this.uid, this.name, this.customId);
}

class CurriculumScreen extends StatefulWidget {
  const CurriculumScreen({super.key});

  @override
  State<CurriculumScreen> createState() => _CurriculumScreenState();
}

class _CurriculumScreenState extends State<CurriculumScreen> {
  final _db = FirebaseFirestore.instance;

  String _grade = allGrades.first;
  late Stream<QuerySnapshot<Map<String, dynamic>>> _rows = _streamFor(_grade);
  List<_Staff> _staff = [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadStaff();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> _streamFor(String grade) =>
      _db.collection('curriculum').where('grade', isEqualTo: grade).snapshots();

  Future<void> _loadStaff() async {
    try {
      final snap = await _db.collection('users').where('role', isEqualTo: 'staff').get();
      final list = snap.docs
          .map((d) => _Staff(
        d.id,
        _nameOf(d.data()),
        (d.data()['customId'] ?? '').toString(),
      ))
          .toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      if (!mounted) return;
      setState(() => _staff = list);
    } catch (_) {
      // The teacher picker shows an empty-state message if this fails.
    }
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Future<bool> _confirm(String title, String body, String action,
      {bool danger = false}) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action, style: TextStyle(color: danger ? Colors.red : null)),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      _snack(done);
    } catch (e) {
      if (!mounted) return;
      _snack('Could not save: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _changeGrade(String grade) {
    setState(() {
      _grade = grade;
      _rows = _streamFor(grade);
    });
  }

  Future<void> _loadDefaults() async {
    final ok = await _confirm(
      'Load the default curriculum?',
      'This adds the subjects for Grades 1 to 12. Teachers already assigned are kept. '
          'Subject names go back to the defaults.',
      'Load',
    );
    if (!ok) return;
    await _run(() async {
      final n = await CurriculumSeed.loadDefaults();
      if (!mounted) return;
      _snack('Loaded $n subject rows across 12 grades.');
    }, 'Default curriculum loaded.');
  }

  Future<void> _addSubject() async {
    final catalogue = await _db.collection('subjects').get();
    final existing = await _db.collection('curriculum').where('grade', isEqualTo: _grade).get();
    final taken = existing.docs.map((d) => (d.data()['subjectId'] ?? '').toString()).toSet();

    final available = catalogue.docs.where((d) => !taken.contains(d.id)).toList()
      ..sort((a, b) => (a.data()['name'] ?? '')
          .toString()
          .compareTo((b.data()['name'] ?? '').toString()));

    if (!mounted) return;
    if (available.isEmpty) {
      _snack('Every subject is already in $_grade. Create new ones in Subject Catalogue.');
      return;
    }

    final picked = await showDialog<({String id, bool compulsory})>(
      context: context,
      builder: (_) => _AddSubjectDialog(options: available),
    );
    if (picked == null) return;

    final data = available.firstWhere((d) => d.id == picked.id).data();
    await _run(
          () => _db.collection('curriculum').doc(curriculumDocId(_grade, picked.id)).set({
        'grade': _grade,
        'gradeNo': gradeNo(_grade),
        'subjectId': picked.id,
        'subject': (data['name'] ?? '').toString(),
        'category': (data['category'] ?? '').toString(),
        'compulsory': picked.compulsory,
      }, SetOptions(merge: true)),
      'Added to $_grade.',
    );
  }

  Future<void> _setTeacher(CurriculumRow row, _Staff? s) => _run(
        () => _db.collection('curriculum').doc(row.id).update({
      'teacherUid': s?.uid ?? '',
      'teacherName': s?.name ?? '',
    }),
    s == null
        ? 'Teacher cleared.'
        : '${s.name.isEmpty ? 'Teacher' : s.name} assigned to ${row.subject}.',
  );

  Future<void> _pickTeacher(CurriculumRow row) async {
    final picked = await showModalBottomSheet<_Staff>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
          child: _staff.isEmpty
              ? const Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'No staff accounts yet. Create them in Accounts first.',
              textAlign: TextAlign.center,
            ),
          )
              : ListView(
            shrinkWrap: true,
            children: [
              for (final s in _staff)
                ListTile(
                  selected: s.uid == row.teacherUid,
                  leading: const CircleAvatar(child: Icon(Icons.person)),
                  title: Text(s.name.isEmpty ? 'Unnamed teacher' : s.name),
                  subtitle: Text(s.customId),
                  trailing: s.uid == row.teacherUid
                      ? const Icon(Icons.check, color: Colors.teal)
                      : null,
                  onTap: () => Navigator.pop(ctx, s),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked == null) return;
    await _setTeacher(row, picked);
  }

  Future<void> _removeFromGrade(CurriculumRow row) async {
    final ok = await _confirm(
      'Remove ${row.subject} from $_grade?',
      'Students in $_grade will no longer have this subject. Results already '
          'entered are kept.',
      'Remove',
      danger: true,
    );
    if (!ok) return;
    await _run(
          () => _db.collection('curriculum').doc(row.id).delete(),
      'Removed from $_grade.',
    );
  }

  void _rowActions(CurriculumRow row) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(row.subject, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('$_grade  •  ${row.category}'),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.person_add_alt),
              title: Text(row.teacherUid.isEmpty ? 'Assign teacher' : 'Change teacher'),
              onTap: () {
                Navigator.pop(ctx);
                _pickTeacher(row);
              },
            ),
            if (row.teacherUid.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.person_remove_outlined),
                title: const Text('Clear teacher'),
                onTap: () {
                  Navigator.pop(ctx);
                  _setTeacher(row, null);
                },
              ),
            ListTile(
              leading: Icon(row.compulsory ? Icons.tune : Icons.lock),
              title: Text(row.compulsory ? 'Make it a choice subject' : 'Make it compulsory'),
              onTap: () {
                Navigator.pop(ctx);
                _run(
                      () => _db.collection('curriculum').doc(row.id).update({
                    'compulsory': !row.compulsory,
                  }),
                  row.compulsory ? 'Now a choice subject.' : 'Now compulsory.',
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Colors.red),
              title: Text('Remove from $_grade', style: const TextStyle(color: Colors.red)),
              onTap: () {
                Navigator.pop(ctx);
                _removeFromGrade(row);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Curriculum'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Subject catalogue',
            icon: const Icon(Icons.library_books_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SubjectCatalogueScreen()),
            ),
          ),
          IconButton(
            tooltip: 'Load default curriculum',
            icon: const Icon(Icons.auto_fix_high),
            onPressed: _busy ? null : _loadDefaults,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _busy ? null : _addSubject,
        backgroundColor: Colors.teal,
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text('Add subject', style: TextStyle(color: Colors.white)),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: DropdownButtonFormField<String>(
              initialValue: _grade,
              decoration: InputDecoration(
                labelText: 'Grade',
                helperText: levelLabel(_grade),
                border: const OutlineInputBorder(),
              ),
              items: [
                for (final g in allGrades) DropdownMenuItem(value: g, child: Text(g)),
              ],
              onChanged: (v) {
                if (v != null) _changeGrade(v);
              },
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _rows,
              builder: (context, snap) {
                if (snap.hasError) {
                  return const Center(child: Text('Could not load the curriculum.'));
                }
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final rows = snap.data!.docs.map(CurriculumRow.fromDoc).toList()
                  ..sort(compareRows);

                if (rows.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'No subjects for $_grade yet. Tap Load default curriculum '
                            'or Add subject.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }

                final noTeacher = rows.where((r) => r.teacherUid.isEmpty).length;

                return ListView(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: noTeacher > 0 ? Colors.orange.shade50 : Colors.green.shade50,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${rows.length} subject${rows.length == 1 ? '' : 's'}'
                            '  •  ${noTeacher == 0 ? 'every subject has a teacher' : '$noTeacher without a teacher'}',
                        style: TextStyle(
                          color: noTeacher > 0 ? Colors.orange.shade900 : Colors.green.shade800,
                        ),
                      ),
                    ),
                    for (final row in rows)
                      Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          onTap: _busy ? null : () => _rowActions(row),
                          leading: CircleAvatar(
                            backgroundColor:
                            row.compulsory ? Colors.teal.shade50 : Colors.grey.shade200,
                            child: Icon(
                              row.compulsory ? Icons.menu_book : Icons.tune,
                              color: row.compulsory ? Colors.teal : Colors.black54,
                            ),
                          ),
                          title: Text(
                            row.subject,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            '${row.category}  •  ${row.compulsory ? 'Compulsory' : 'Choice'}\n'
                                '${row.teacherUid.isEmpty ? 'No teacher assigned' : 'Taught by ${row.teacherName}'}',
                            style: TextStyle(
                              color: row.teacherUid.isEmpty ? Colors.orange.shade800 : null,
                            ),
                          ),
                          isThreeLine: true,
                          trailing: const Icon(Icons.more_vert),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _AddSubjectDialog extends StatefulWidget {
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> options;

  const _AddSubjectDialog({required this.options});

  @override
  State<_AddSubjectDialog> createState() => _AddSubjectDialogState();
}

class _AddSubjectDialogState extends State<_AddSubjectDialog> {
  String? _id;
  bool _compulsory = false;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add subject'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _id,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Subject',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final d in widget.options)
                  DropdownMenuItem(
                    value: d.id,
                    child: Text(
                      '${d.data()['name'] ?? ''}  •  ${d.data()['category'] ?? ''}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (v) => setState(() => _id = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Compulsory for every student'),
              subtitle: const Text('Off means students choose it'),
              value: _compulsory,
              onChanged: (v) => setState(() => _compulsory = v),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: _id == null
              ? null
              : () => Navigator.pop(context, (id: _id!, compulsory: _compulsory)),
          child: const Text('Add'),
        ),
      ],
    );
  }
}