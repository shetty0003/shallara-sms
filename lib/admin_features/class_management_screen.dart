import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

String _nameOf(Map<String, dynamic>? d) =>
    '${d?['firstName'] ?? ''} ${d?['lastName'] ?? ''}'.trim();

int _gradeNumber(String grade) {
  final m = RegExp(r'\d+').firstMatch(grade);
  return m == null ? 0 : int.parse(m.group(0)!);
}

class ClassManagementScreen extends StatefulWidget {
  const ClassManagementScreen({super.key});

  @override
  State<ClassManagementScreen> createState() => _ClassManagementScreenState();
}

class _ClassManagementScreenState extends State<ClassManagementScreen> {
  // Created once so rebuilds don't re-subscribe to Firestore.
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _classes =
  FirebaseFirestore.instance.collection('classes').snapshots();

  Future<void> _addClass() async {
    final created = await showDialog<bool>(
      context: context,
      builder: (_) => const _NewClassDialog(),
    );
    if (created == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Class created.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Classes'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addClass,
        backgroundColor: Colors.teal,
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text('Add class', style: TextStyle(color: Colors.white)),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _classes,
        builder: (context, snap) {
          if (snap.hasError) {
            return const Center(child: Text('Could not load classes.'));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snap.data!.docs.toList()
            ..sort((a, b) {
              final ga = _gradeNumber((a.data()['grade'] ?? '').toString());
              final gb = _gradeNumber((b.data()['grade'] ?? '').toString());
              if (ga != gb) return ga.compareTo(gb);
              return (a.data()['section'] ?? '')
                  .toString()
                  .compareTo((b.data()['section'] ?? '').toString());
            });

          if (docs.isEmpty) {
            return const Center(child: Text('No classes yet. Tap Add class.'));
          }

          final withoutTeacher = docs
              .where((d) => (d.data()['classTeacherUid'] ?? '').toString().isEmpty)
              .length;

          return ListView(
            padding: const EdgeInsets.all(12),
            children: [
              if (withoutTeacher > 0)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.orange.shade50,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$withoutTeacher class${withoutTeacher == 1 ? '' : 'es'} '
                        'without a class teacher.',
                    style: TextStyle(color: Colors.orange.shade900),
                  ),
                ),
              for (final doc in docs)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: const CircleAvatar(
                      backgroundColor: Color(0xFFE0F2F1),
                      child: Icon(Icons.class_outlined, color: Colors.teal),
                    ),
                    title: Text(
                      (doc.data()['name'] ?? doc.id).toString(),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                      (doc.data()['classTeacherName'] ?? '').toString().isEmpty
                          ? 'No class teacher'
                          : 'Class teacher: ${doc.data()['classTeacherName']}',
                      style: TextStyle(
                        color: (doc.data()['classTeacherName'] ?? '').toString().isEmpty
                            ? Colors.orange.shade800
                            : Colors.black87,
                      ),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ClassDetailScreen(
                          classId: doc.id,
                          name: (doc.data()['name'] ?? doc.id).toString(),
                          grade: (doc.data()['grade'] ?? '').toString(),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _NewClassDialog extends StatefulWidget {
  const _NewClassDialog();

  @override
  State<_NewClassDialog> createState() => _NewClassDialogState();
}

class _NewClassDialogState extends State<_NewClassDialog> {
  final _db = FirebaseFirestore.instance;
  final _sectionController = TextEditingController();
  static final _gradeOptions = List.generate(12, (i) => 'Grade ${i + 1}');

  String? _grade;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _sectionController.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final grade = _grade;
    final section = _sectionController.text.trim().toUpperCase();

    if (grade == null) {
      setState(() => _error = 'Choose a grade.');
      return;
    }
    if (!RegExp(r'^[A-Z0-9]{1,3}$').hasMatch(section)) {
      setState(() => _error = 'Section must be 1 to 3 letters or numbers, e.g. A.');
      return;
    }

    final id = '${grade.toLowerCase().replaceAll(' ', '')}${section.toLowerCase()}';
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final ref = _db.collection('classes').doc(id);
      if ((await ref.get()).exists) {
        if (!mounted) return;
        setState(() {
          _saving = false;
          _error = '$grade$section already exists.';
        });
        return;
      }

      await ref.set({
        'name': '$grade$section',
        'grade': grade,
        'section': section,
        'classTeacherUid': null,
        'classTeacherName': '',
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Could not create class: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('New class'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<String>(
            initialValue: _grade,
            decoration: const InputDecoration(labelText: 'Grade'),
            items: _gradeOptions
                .map((g) => DropdownMenuItem(value: g, child: Text(g)))
                .toList(),
            onChanged: (v) => setState(() => _grade = v),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _sectionController,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              labelText: 'Section',
              hintText: 'e.g. A',
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: Colors.red)),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: _saving ? null : _create,
          child: const Text('Create'),
        ),
      ],
    );
  }
}

class _Option {
  final String uid;
  final String label;
  final String subtitle;
  const _Option(this.uid, this.label, this.subtitle);
}

class ClassDetailScreen extends StatefulWidget {
  final String classId;
  final String name;
  final String grade;

  const ClassDetailScreen({
    super.key,
    required this.classId,
    required this.name,
    required this.grade,
  });

  @override
  State<ClassDetailScreen> createState() => _ClassDetailScreenState();
}

class _ClassDetailScreenState extends State<ClassDetailScreen> {
  final _db = FirebaseFirestore.instance;

  bool _loading = true;
  bool _saving = false;
  String? _error;

  String? _teacherUid;
  List<_Option> _teachers = [];
  List<_Option> _students = [];
  final Map<String, String> _studentClass = {}; // student uid -> classId

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final classSnap = await _db.collection('classes').doc(widget.classId).get();
      final staffSnap = await _db
          .collection('users')
          .where('role', isEqualTo: 'staff')
          .get();
      final studentSnap = await _db
          .collection('users')
          .where('role', isEqualTo: 'student')
          .where('grade', isEqualTo: widget.grade)
          .get();

      // Only staff who teach this grade can be class teacher.
      final teachers = staffSnap.docs
          .where((d) => ((d.data()['grades'] as List?) ?? const []).contains(widget.grade))
          .map((d) => _Option(
        d.id,
        _nameOf(d.data()),
        (d.data()['subject'] ?? '').toString(),
      ))
          .toList()
        ..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));

      final students = studentSnap.docs
          .map((d) => _Option(
        d.id,
        _nameOf(d.data()),
        (d.data()['customId'] ?? '').toString(),
      ))
          .toList()
        ..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));

      if (!mounted) return;
      setState(() {
        _teacherUid = classSnap.data()?['classTeacherUid'] as String?;
        _teachers = teachers;
        _students = students;
        _studentClass
          ..clear()
          ..addEntries(studentSnap.docs.map(
                (d) => MapEntry(d.id, (d.data()['classId'] ?? '').toString()),
          ));
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load class: $e';
        _loading = false;
      });
    }
  }

  Future<void> _setTeacher(String? uid) async {
    setState(() => _saving = true);
    try {
      final name = uid == null ? '' : _teachers.firstWhere((t) => t.uid == uid).label;

      await _db.collection('classes').doc(widget.classId).update({
        'classTeacherUid': uid,
        'classTeacherName': name,
      });

      if (!mounted) return;
      setState(() => _teacherUid = uid);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(uid == null ? 'Class teacher removed.' : 'Class teacher set.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _toggleStudent(_Option s, bool on) async {
    setState(() => _saving = true);
    try {
      await _db.collection('users').doc(s.uid).update({
        'classId': on ? widget.classId : '',
      });
      if (!mounted) return;
      setState(() {
        _studentClass[s.uid] = on ? widget.classId : '';
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not update student: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _subtitleFor(String uid, String customId) {
    final current = _studentClass[uid] ?? '';
    if (current == widget.classId) return '$customId  •  in this class';
    if (current.isEmpty) return '$customId  •  no class';
    return '$customId  •  in another class';
  }

  @override
  Widget build(BuildContext context) {
    final teacherValue = _teachers.any((t) => t.uid == _teacherUid) ? _teacherUid : null;
    final inClass = _studentClass.values.where((c) => c == widget.classId).length;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.name),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(_error!, textAlign: TextAlign.center),
        ),
      )
          : ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Class teacher',
            style: TextStyle(fontWeight: FontWeight.bold, color: Colors.teal),
          ),
          const SizedBox(height: 8),
          if (_teachers.isEmpty)
            Text(
              "No staff teach ${widget.grade} yet. Set the subject and grades "
                  "on the teacher's record first.",
              style: const TextStyle(color: Colors.black54),
            )
          else
            DropdownButtonFormField<String>(
              initialValue: teacherValue,
              hint: const Text('Choose a class teacher'),
              decoration: const InputDecoration(border: OutlineInputBorder()),
              items: _teachers
                  .map((t) => DropdownMenuItem(
                value: t.uid,
                child: Text('${t.label} – ${t.subtitle}'),
              ))
                  .toList(),
              onChanged: _saving ? null : (v) => _setTeacher(v),
            ),
          if (teacherValue != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: _saving ? null : () => _setTeacher(null),
                child: const Text(
                  'Remove class teacher',
                  style: TextStyle(color: Colors.red),
                ),
              ),
            ),
          const SizedBox(height: 20),
          Text(
            'Students in ${widget.name} ($inClass)',
            style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.teal),
          ),
          const SizedBox(height: 4),
          if (_students.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text('No students in ${widget.grade} yet.'),
            ),
          for (final s in _students)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(s.label.isEmpty ? 'Unnamed student' : s.label),
              subtitle: Text(_subtitleFor(s.uid, s.subtitle)),
              value: _studentClass[s.uid] == widget.classId,
              onChanged: _saving ? null : (v) => _toggleStudent(s, v ?? false),
            ),
        ],
      ),
    );
  }
}