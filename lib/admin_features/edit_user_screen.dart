import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shallara/admin_features/user_link_service.dart';
import 'package:shallara/shared/curriculum_model.dart';
import 'package:shallara/admin_features/school_directory.dart';

class EditUserScreen extends StatefulWidget {
  final String uid;

  const EditUserScreen({super.key, required this.uid});

  @override
  State<EditUserScreen> createState() => _EditUserScreenState();
}

class _EditUserScreenState extends State<EditUserScreen> {
  final _db = FirebaseFirestore.instance;
  final _formKey = GlobalKey<FormState>();
  final _firstController = TextEditingController();
  final _lastController = TextEditingController();

  static final _gradeOptions = List.generate(12, (i) => 'Grade ${i + 1}');
  static const _subjectOptions = [
    'Mathematics',
    'English',
    'Biology',
    'Physics',
    'Chemistry',
    'Economics',
    'Geography',
  ];

  bool _loading = true;
  bool _saving = false;
  String? _error;
  SchoolDirectory? _dir;

  String _role = '';
  String _customId = '';
  String _email = '';

  // Saved in Firestore. Assignment buttons use these.
  String _savedGrade = '';
  List<String> _savedGradesTaught = [];
  String _classId = '';
  String? _parentUid;
  String _parentId = '';
  List<String> _childUids = [];

  // Edited on this screen. Written by Save changes.
  String? _grade;
  final List<String> _subjects = [];
  String? _subject;
  final List<String> _gradesTaught = [];

  // Subjects the selected grade offers, from the curriculum.
  List<String> _compulsoryOptions = [];
  List<String> _choiceOptions = [];

  SchoolDirectory get _directory => _dir!;

  @override
  void initState() {
    super.initState();
    _load(initial: true).catchError((Object e) {
      if (!mounted) return;
      setState(() {
        _error = e is StateError ? e.message.toString() : 'Could not load user: $e';
        _loading = false;
      });
    });
  }

  @override
  void dispose() {
    _firstController.dispose();
    _lastController.dispose();
    super.dispose();
  }

  static List<String> _strings(dynamic v) =>
      ((v as List?) ?? const []).map((e) => e.toString()).toList();

  // Reads the user and the classes. The initial load also fills the form.
  // Later reloads only refresh assignments, so unsaved edits are kept.
  Future<void> _load({bool initial = false}) async {
    final usersSnap = await _db.collection('users').get();
    final classesSnap = await _db.collection('classes').get();
    final dir = SchoolDirectory.fromSnapshots(
      users: usersSnap.docs,
      classes: classesSnap.docs,
    );

    final d = dir.usersByUid[widget.uid];
    if (d == null) throw StateError('This user no longer exists.');

    if (initial) {
      _firstController.text = (d['firstName'] ?? '').toString();
      _lastController.text = (d['lastName'] ?? '').toString();
      _role = (d['role'] ?? '').toString();
      _customId = (d['customId'] ?? '').toString();
      _email = (d['email'] ?? '').toString();

      final grade = (d['grade'] ?? '').toString();
      _grade = _gradeOptions.contains(grade) ? grade : null;
      _subjects
        ..clear()
        ..addAll(_strings(d['subjects']));

      final subject = (d['subject'] ?? '').toString();
      _subject = _subjectOptions.contains(subject) ? subject : null;
      _gradesTaught
        ..clear()
        ..addAll(_strings(d['grades']));
    }

    _savedGrade = (d['grade'] ?? '').toString();
    _savedGradesTaught = _strings(d['grades']);
    _classId = (d['classId'] ?? '').toString();
    _parentUid = dir.parentUidOf(widget.uid);
    final parentDoc = _parentUid == null ? null : dir.usersByUid[_parentUid];
    _parentId = (parentDoc?['customId'] ?? '').toString();
    _childUids = dir.childUidsOf(widget.uid);

    if (!mounted) return;
    setState(() {
      _dir = dir;
      _loading = false;
      _error = null;
    });

    if (initial) await _loadChoices(_grade);
  }

  // Loads the grade's compulsory and choice subjects. Drops any picked
  // subject the grade no longer offers.
  Future<void> _loadChoices(String? grade) async {
    if (grade == null) {
      if (!mounted) return;
      setState(() {
        _compulsoryOptions = [];
        _choiceOptions = [];
      });
      return;
    }

    final snap = await _db.collection('curriculum').where('grade', isEqualTo: grade).get();
    final rows = snap.docs.map(CurriculumRow.fromDoc).toList()..sort(compareRows);

    List<String> pick(bool compulsory) => rows
        .where((r) => r.compulsory == compulsory)
        .map((r) => r.subject)
        .where((s) => s.isNotEmpty)
        .toList();

    final choices = pick(false);
    if (!mounted) return;
    setState(() {
      _compulsoryOptions = pick(true);
      _choiceOptions = choices;
      _subjects.removeWhere((s) => !choices.contains(s));
    });
  }

  void _snack(String msg, {Duration duration = const Duration(seconds: 4)}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: duration),
    );
  }

  Future<bool> _confirm(String message) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  // Runs an action that writes to Firestore, then refreshes the screen.
  Future<void> _run(Future<void> Function() action, String doneMessage) async {
    setState(() => _saving = true);
    try {
      await action();
      await _load();
      if (!mounted) return;
      _snack(doneMessage);
    } catch (e) {
      if (!mounted) return;
      _snack(e is StateError ? e.message.toString() : 'Something went wrong: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  bool get _gradesMatchSaved =>
      _gradesTaught.length == _savedGradesTaught.length &&
          _gradesTaught.every(_savedGradesTaught.contains);

  // ---------- Save the form ----------

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    // A teacher can't drop a grade while still leading a class in it.
    if (_role == 'staff') {
      final blocking = _directory
          .classesTaughtBy(widget.uid)
          .where((c) => !_gradesTaught.contains(c.grade))
          .toList();
      if (blocking.isNotEmpty) {
        _snack(
          '${blocking.map((c) => c.name).join(', ')} still needs this teacher. '
              'Keep ${blocking.first.grade} ticked, or remove them as class teacher first.',
          duration: const Duration(seconds: 6),
        );
        return;
      }
    }

    setState(() => _saving = true);
    try {
      final data = <String, dynamic>{
        'firstName': _firstController.text.trim(),
        'lastName': _lastController.text.trim(),
      };

      if (_role == 'student') {
        data['grade'] = _grade ?? '';
        data['subjects'] = _subjects;
        // If the grade changed, the current class no longer fits.
        final cls = _directory.classById(_classId);
        if (cls != null && cls.grade != _grade) data['classId'] = '';
      } else if (_role == 'staff') {
        data['subject'] = _subject ?? '';
        data['grades'] = _gradesTaught;
      }

      await _db.collection('users').doc(widget.uid).update(data);
      if (!mounted) return;
      _snack('Saved.');
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      _snack('Could not save: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ---------- Student: class ----------

  Future<SchoolClass?> _pickClass(String title, List<SchoolClass> options) {
    return showModalBottomSheet<SchoolClass>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Text(
                  title,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
              if (options.isEmpty)
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 8, 16, 24),
                  child: Text(
                    'No classes available. Create one on the Classes screen first.',
                  ),
                ),
              for (final c in options)
                ListTile(
                  leading: const Icon(Icons.class_outlined, color: Colors.teal),
                  title: Text(c.name),
                  subtitle: Text(_directory.teacherNameFor(c)),
                  onTap: () => Navigator.pop(ctx, c),
                ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _assignStudentClass() async {
    if (_grade != _savedGrade || _savedGrade.isEmpty) {
      _snack('Save the grade first, then assign a class.');
      return;
    }

    final options = _directory.classes.where((c) => c.grade == _savedGrade).toList();
    final picked = await _pickClass('Assign class', options);
    if (picked == null) return;

    await _run(
          () => _db.collection('users').doc(widget.uid).update({'classId': picked.id}),
      'Assigned to ${picked.name}.',
    );
  }

  Future<void> _removeStudentClass() async {
    final cls = _directory.classById(_classId);
    if (cls == null) return;

    await _run(
          () => _db.collection('users').doc(widget.uid).update({'classId': ''}),
      'Removed from ${cls.name}.',
    );
  }

  // ---------- Staff: class teacher ----------

  Future<void> _assignClassTeacher() async {
    if (!_gradesMatchSaved) {
      _snack('Save the grades taught first, then assign a class.');
      return;
    }
    if (_savedGradesTaught.isEmpty) {
      _snack('Tick the grades this teacher teaches and save first.');
      return;
    }

    final options = _directory.classes
        .where((c) => _savedGradesTaught.contains(c.grade) && c.teacherUid != widget.uid)
        .toList();
    final picked = await _pickClass('Assign class teacher of', options);
    if (picked == null) return;

    final current = picked.teacherUid;
    if (current != null) {
      final ok = await _confirm(
        '${_directory.nameOf(current)} is the class teacher of ${picked.name}. '
            'Replace them with ${_directory.nameOf(widget.uid)}?',
      );
      if (!ok) return;
    }

    await _run(
          () => _db.collection('classes').doc(picked.id).update({
        'classTeacherUid': widget.uid,
        'classTeacherName': _directory.nameOf(widget.uid),
      }),
      '${picked.name} assigned.',
    );
  }

  Future<void> _removeClassTeacher(SchoolClass cls) async {
    final ok = await _confirm(
      'Remove ${_directory.nameOf(widget.uid)} as class teacher of ${cls.name}?',
    );
    if (!ok) return;

    await _run(
          () => _db.collection('classes').doc(cls.id).update({
        'classTeacherUid': null,
        'classTeacherName': '',
      }),
      '${cls.name} unassigned.',
    );
  }

  // ---------- Parent: links ----------

  Future<String?> _askId(String title, String hint) async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(hintText: hint),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    Future.delayed(const Duration(milliseconds: 300), controller.dispose);
    final value = result?.trim() ?? '';
    return value.isEmpty ? null : value;
  }

  Future<void> _changeParent() async {
    final id = await _askId('Parent ID', 'e.g. par-001');
    if (id == null) return;
    await _run(() async {
      final parent = await UserLinkService.findByCustomId(id, 'parent');
      if (parent == null) throw StateError('No parent found with ID $id.');
      await UserLinkService.setParent(
        studentUid: widget.uid,
        parentUid: parent.id,
        parentCustomId: id.toLowerCase(),
      );
    }, 'Parent updated.');
  }

  Future<void> _removeParent() => _run(
        () => UserLinkService.setParent(studentUid: widget.uid, parentUid: null),
    'Parent removed.',
  );

  Future<void> _addChild() async {
    final id = await _askId('Student ID', 'e.g. stu-001');
    if (id == null) return;
    await _run(() async {
      final student = await UserLinkService.findByCustomId(id, 'student');
      if (student == null) throw StateError('No student found with ID $id.');
      await UserLinkService.setParent(
        studentUid: student.id,
        parentUid: widget.uid,
        parentCustomId: _customId,
      );
    }, 'Student linked.');
  }

  Future<void> _unlinkChild(String childUid, String label) => _run(
        () => UserLinkService.setParent(studentUid: childUid, parentUid: null),
    '$label unlinked.',
  );

  // ---------- UI helpers ----------

  static String? _required(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Required' : null;

  static InputDecoration _decoration(String label) =>
      InputDecoration(labelText: label, border: const OutlineInputBorder());

  Widget _sectionTitle(String text) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 6),
    child: Text(
      text,
      style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.teal),
    ),
  );

  Widget _infoRow(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        SizedBox(
          width: 90,
          child: Text(label, style: const TextStyle(color: Colors.black54)),
        ),
        Expanded(child: Text(value.isEmpty ? '—' : value)),
      ],
    ),
  );

  Widget _checkboxes(List<String> options, List<String> selected) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final option in options)
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: Text(option),
          value: selected.contains(option),
          onChanged: _saving
              ? null
              : (v) => setState(() {
            if (v == true) {
              selected.add(option);
            } else {
              selected.remove(option);
            }
          }),
        ),
    ],
  );

  // ---------- Student section ----------

  Widget _studentSection() {
    final cls = _directory.classById(_classId);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('School'),
        DropdownButtonFormField<String>(
          initialValue: _grade,
          decoration: _decoration('Grade'),
          items: _gradeOptions
              .map((g) => DropdownMenuItem(value: g, child: Text(g)))
              .toList(),
          onChanged: _saving
              ? null
              : (v) {
            setState(() => _grade = v);
            _loadChoices(v);
          },
        ),
        _sectionTitle('Class'),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.class_outlined, color: Colors.teal),
          title: Text(cls?.name ?? 'Not assigned'),
          subtitle: Text(
            cls == null
                ? 'No class yet'
                : 'Class teacher: ${_directory.teacherNameFor(cls)}',
          ),
        ),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: _saving ? null : _assignStudentClass,
              icon: const Icon(Icons.add),
              label: Text(cls == null ? 'Assign class' : 'Change class'),
            ),
            if (cls != null)
              TextButton(
                onPressed: _saving ? null : _removeStudentClass,
                child: const Text('Remove', style: TextStyle(color: Colors.red)),
              ),
          ],
        ),
        _sectionTitle('Compulsory subjects'),
        Text(
          _compulsoryOptions.isEmpty
              ? 'None set for this grade yet.'
              : _compulsoryOptions.join(', '),
          style: const TextStyle(color: Colors.black54),
        ),
        _sectionTitle('Choice subjects'),
        if (_choiceOptions.isEmpty)
          const Text(
            'No choice subjects for this grade.',
            style: TextStyle(color: Colors.black54),
          )
        else
          _checkboxes(_choiceOptions, _subjects),
        _sectionTitle('Parent'),
        Row(
          children: [
            Expanded(
              child: Text(
                _parentUid == null
                    ? 'No parent linked'
                    : '${_directory.nameOf(_parentUid!)}  •  $_parentId',
              ),
            ),
            TextButton(
              onPressed: _saving ? null : _changeParent,
              child: Text(_parentUid == null ? 'Link' : 'Change'),
            ),
            if (_parentUid != null)
              TextButton(
                onPressed: _saving ? null : _removeParent,
                child: const Text('Remove', style: TextStyle(color: Colors.red)),
              ),
          ],
        ),
      ],
    );
  }

  // ---------- Staff section ----------

  Widget _staffSection() {
    final taught = _directory.classesTaughtBy(widget.uid);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Teaching'),
        DropdownButtonFormField<String>(
          initialValue: _subject,
          decoration: _decoration('Subject taught'),
          items: _subjectOptions
              .map((s) => DropdownMenuItem(value: s, child: Text(s)))
              .toList(),
          onChanged: _saving ? null : (v) => setState(() => _subject = v),
        ),
        _sectionTitle('Grades taught'),
        _checkboxes(_gradeOptions, _gradesTaught),
        _sectionTitle('Class teacher of'),
        if (taught.isEmpty)
          const Text(
            'Not a class teacher of any class yet.',
            style: TextStyle(color: Colors.black54),
          ),
        for (final c in taught)
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: const Icon(Icons.class_outlined, color: Colors.teal),
            title: Text(c.name),
            subtitle: Text(c.grade),
            trailing: TextButton(
              onPressed: _saving ? null : () => _removeClassTeacher(c),
              child: const Text('Remove', style: TextStyle(color: Colors.red)),
            ),
          ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _saving ? null : _assignClassTeacher,
          icon: const Icon(Icons.add),
          label: const Text('Assign class teacher'),
        ),
      ],
    );
  }

  // ---------- Parent section ----------

  Widget _parentSection() {
    final rows = <Widget>[];
    for (final childUid in _childUids) {
      final child = _directory.usersByUid[childUid];
      if (child == null) continue;

      final label = fullName(child).isEmpty ? 'Unnamed student' : fullName(child);
      final cls = _directory.classById((child['classId'] ?? '').toString());

      rows.add(ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.child_care),
        title: Text(label),
        subtitle: Text(
          '${child['customId'] ?? ''}  •  ${cls?.name ?? 'No class'}\n'
              '${cls == null ? 'No class teacher' : _directory.teacherNameFor(cls)}',
        ),
        isThreeLine: true,
        trailing: TextButton(
          onPressed: _saving ? null : () => _unlinkChild(childUid, label),
          child: const Text('Unlink', style: TextStyle(color: Colors.red)),
        ),
      ));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Children'),
        if (rows.isEmpty)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text('No students linked.'),
          ),
        ...rows,
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _saving ? null : _addChild,
          icon: const Icon(Icons.add),
          label: const Text('Link a student'),
        ),
      ],
    );
  }

  // ---------- Build ----------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit user'),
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
          : Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _infoRow('Login ID', _customId),
                    _infoRow('Email', _email),
                    _infoRow('Role', _role),
                    const SizedBox(height: 6),
                    const Text(
                      'Login ID, email and role cannot be changed here.',
                      style: TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _firstController,
              decoration: _decoration('First name'),
              validator: _required,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _lastController,
              decoration: _decoration('Last name'),
              validator: _required,
            ),
            if (_role == 'student') _studentSection(),
            if (_role == 'staff') _staffSection(),
            if (_role == 'parent') _parentSection(),
            const SizedBox(height: 24),
            SizedBox(
              height: 48,
              child: ElevatedButton(
                onPressed: _saving ? null : _save,
                style: ElevatedButton.styleFrom(backgroundColor: Colors.teal),
                child: _saving
                    ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
                    : const Text(
                  'Save changes',
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}