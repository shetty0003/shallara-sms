import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:shallara/admin_features/academic_settings_screen.dart';
import 'package:shallara/shared/timetable_view.dart';
import 'package:shallara/screens/staff_features/class_remarks_tab.dart';

const _statuses = ['Present', 'Absent', 'Late'];

class ClassRef {
  final String id;
  final String name;
  final String grade;

  const ClassRef({required this.id, required this.name, required this.grade});
}

int _gradeNo(String g) {
  final m = RegExp(r'\d+').firstMatch(g);
  return m == null ? 0 : int.parse(m.group(0)!);
}

// Classes where this staff member is the class teacher, in grade order.
Future<List<ClassRef>> loadClassesTaughtBy(String uid) async {
  final snap = await FirebaseFirestore.instance
      .collection('classes')
      .where('classTeacherUid', isEqualTo: uid)
      .get();

  final list = snap.docs
      .map((d) => ClassRef(
    id: d.id,
    name: (d.data()['name'] ?? d.id).toString(),
    grade: (d.data()['grade'] ?? '').toString(),
  ))
      .toList()
    ..sort((a, b) {
      final g = _gradeNo(a.grade).compareTo(_gradeNo(b.grade));
      return g != 0 ? g : a.name.compareTo(b.name);
    });
  return list;
}

DateTime _dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

String _nameOf(Map<String, dynamic> d) =>
    '${d['firstName'] ?? ''} ${d['lastName'] ?? ''}'.trim();

class MyClassScreen extends StatefulWidget {
  final List<ClassRef> classes;

  const MyClassScreen({super.key, required this.classes});

  @override
  State<MyClassScreen> createState() => _MyClassScreenState();
}

class _MyClassScreenState extends State<MyClassScreen> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final cls = widget.classes[_index];

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text('My Class  •  ${cls.name}'),
          backgroundColor: Colors.teal,
          foregroundColor: Colors.white,
          bottom: const TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Colors.white,
            tabs: [
              Tab(text: 'Attendance'),
              Tab(text: 'Students'),
              Tab(text: 'Timetable'),
              Tab(text: 'Remarks'),
            ],
          ),
        ),
        body: Column(
          children: [
            if (widget.classes.length > 1)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                child: DropdownButtonFormField<int>(
                  initialValue: _index,
                  decoration: const InputDecoration(
                    labelText: 'Class',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (var i = 0; i < widget.classes.length; i++)
                      DropdownMenuItem(value: i, child: Text(widget.classes[i].name)),
                  ],
                  onChanged: (v) => setState(() => _index = v ?? 0),
                ),
              ),
            Expanded(
              child: TabBarView(
                children: [
                  _ClassAttendanceTab(key: ValueKey('att-${cls.id}'), cls: cls),
                  _ClassStudentsTab(key: ValueKey('stu-${cls.id}'), cls: cls),
                  TimetableView(key: ValueKey('tt-${cls.id}'), classId: cls.id),
                  ClassRemarksTab(key: ValueKey('rem-${cls.id}'), classId: cls.id),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Attendance: the class teacher's daily register.
// ---------------------------------------------------------------------------

class _Saved {
  final DocumentReference<Map<String, dynamic>> ref;
  final String status;
  final bool approved;

  const _Saved(this.ref, this.status, this.approved);
}

class _ClassAttendanceTab extends StatefulWidget {
  final ClassRef cls;

  const _ClassAttendanceTab({super.key, required this.cls});

  @override
  State<_ClassAttendanceTab> createState() => _ClassAttendanceTabState();
}

class _ClassAttendanceTabState extends State<_ClassAttendanceTab> {
  final _db = FirebaseFirestore.instance;
  final _uid = FirebaseAuth.instance.currentUser?.uid ?? '';
  final _dateFmt = DateFormat('yyyy-MM-dd');

  AcademicConfig? _config;
  DateTime _date = _dayOnly(DateTime.now());
  List<Map<String, dynamic>> _students = [];
  final Map<String, String> _status = {};
  final Map<String, _Saved> _saved = {};

  bool _loading = true;
  bool _saving = false;
  String? _error;

  String get _year => _config?.year ?? '';

  bool get _yearOpen =>
      _config != null && _config!.exists && !_config!.isLocked(_year);

  bool get _dateInYear => _date.year.toString() == _year;

  bool get _canEdit => _yearOpen && _dateInYear && _students.isNotEmpty && !_saving;

  String? get _reason {
    if (_config == null) return null;
    if (!_config!.exists) {
      return 'The academic year is not set yet. Ask the admin to set it.';
    }
    if (_config!.isLocked(_year)) {
      return '$_year is locked. Attendance can no longer be changed.';
    }
    if (!_dateInYear) return 'Pick a date in $_year.';
    return null;
  }

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final cfg = AcademicConfig.fromMap((await AcademicConfig.docRef.get()).data());
      final year = int.tryParse(cfg.year) ?? DateTime.now().year;
      final today = _dayOnly(DateTime.now());
      if (!mounted) return;
      setState(() {
        _config = cfg;
        _date = today.year == year ? today : DateTime(year, 1, 1);
      });
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load: $e';
        _loading = false;
      });
    }
  }

  Future<void> _load() async {
    final cfg = _config;
    if (cfg == null) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final studentSnap = await _db
          .collection('users')
          .where('role', isEqualTo: 'student')
          .where('classId', isEqualTo: widget.cls.id)
          .get();

      final students = studentSnap.docs
          .map((d) => {...d.data(), 'uid': d.id})
          .toList()
        ..sort((a, b) => _nameOf(a).toLowerCase().compareTo(_nameOf(b).toLowerCase()));

      final daySnap = await _db
          .collection('attendance')
          .where('classId', isEqualTo: widget.cls.id)
          .where('date', isEqualTo: _dateFmt.format(_date))
          .where('year', isEqualTo: cfg.year)
          .get();

      final saved = <String, _Saved>{};
      for (final d in daySnap.docs) {
        final data = d.data();
        saved[(data['studentId'] ?? '').toString()] = _Saved(
          d.reference,
          (data['status'] ?? 'Present').toString(),
          data['approved'] == true,
        );
      }

      if (!mounted) return;
      setState(() {
        _students = students;
        _saved
          ..clear()
          ..addAll(saved);
        _status
          ..clear()
          ..addAll({
            for (final s in students)
              s['uid'] as String: saved[s['uid']]?.status ?? 'Present',
          });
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

  Future<void> _pickDate() async {
    final year = int.tryParse(_year) ?? DateTime.now().year;
    final today = _dayOnly(DateTime.now());

    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(year, 1, 1),
      lastDate: year == today.year ? today : DateTime(year, 12, 31),
    );
    if (picked == null || !mounted) return;

    setState(() => _date = _dayOnly(picked));
    await _load();
  }

  void _markAllPresent() {
    setState(() {
      for (final s in _students) {
        final uid = s['uid'] as String;
        if (_saved[uid]?.approved != true) _status[uid] = 'Present';
      }
    });
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _save() async {
    final cfg = _config;
    if (cfg == null) return;
    final dateStr = _dateFmt.format(_date);

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Save attendance?'),
        content: Text(
          'Save the register for ${widget.cls.name} on $dateStr? '
              'It stays a draft until the admin approves it.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _saving = true);
    try {
      var batch = _db.batch();
      var pending = 0;
      var changed = 0;

      for (final s in _students) {
        final uid = s['uid'] as String;
        final status = _status[uid] ?? 'Present';
        final saved = _saved[uid];

        if (saved != null) {
          // Approved records are locked, and unchanged ones need no write.
          if (saved.approved || saved.status == status) continue;
          batch.update(saved.ref, {
            'status': status,
            'teacherId': _uid,
            'timestamp': FieldValue.serverTimestamp(),
          });
        } else {
          batch.set(_db.collection('attendance').doc(), {
            'studentId': uid,
            'studentName': _nameOf(s),
            'classId': widget.cls.id,
            'className': widget.cls.name,
            'date': dateStr,
            'year': cfg.year,
            'term': cfg.term,
            'status': status,
            'teacherId': _uid,
            'approved': false,
            'timestamp': FieldValue.serverTimestamp(),
          });
        }

        changed++;
        pending++;
        if (pending == 400) {
          await batch.commit();
          batch = _db.batch();
          pending = 0;
        }
      }
      if (pending > 0) await batch.commit();

      await _load();
      if (!mounted) return;
      _snack(changed == 0
          ? 'Nothing new to save.'
          : 'Saved $changed record${changed == 1 ? '' : 's'}.');
    } on FirebaseException catch (e) {
      if (!mounted) return;
      _snack('Could not save (${e.code}). Check the academic year is open.');
    } catch (e) {
      if (!mounted) return;
      _snack('Could not save: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _summary() {
    final present = _status.values.where((s) => s == 'Present').length;
    final absent = _status.values.where((s) => s == 'Absent').length;
    final late = _status.values.where((s) => s == 'Late').length;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _stat('Present', present, Colors.green),
          _stat('Absent', absent, Colors.red),
          _stat('Late', late, Colors.orange),
        ],
      ),
    );
  }

  Widget _stat(String label, int n, Color c) => Column(
    children: [
      Text('$n', style: TextStyle(color: c, fontWeight: FontWeight.bold, fontSize: 18)),
      Text(label, style: const TextStyle(fontSize: 12)),
    ],
  );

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

    final reason = _reason;

    return Column(
      children: [
        if (reason != null)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.orange.shade50,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(reason, style: TextStyle(color: Colors.orange.shade900)),
          ),
        ListTile(
          title: Text(
            DateFormat('EEE, d MMM yyyy').format(_date),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(_config == null ? '' : 'Year $_year  •  ${_config!.term}'),
          trailing: IconButton(
            icon: const Icon(Icons.calendar_today),
            tooltip: 'Pick a date',
            onPressed: _saving ? null : _pickDate,
          ),
        ),
        if (_students.isNotEmpty) _summary(),
        Row(
          children: [
            const SizedBox(width: 12),
            TextButton.icon(
              onPressed: _canEdit ? _markAllPresent : null,
              icon: const Icon(Icons.done_all),
              label: const Text('Mark all present'),
            ),
          ],
        ),
        const Divider(height: 1),
        Expanded(
          child: _students.isEmpty
              ? const Center(child: Text('No students in this class yet.'))
              : ListView.builder(
            itemCount: _students.length,
            itemBuilder: (context, i) {
              final s = _students[i];
              final uid = s['uid'] as String;
              final approved = _saved[uid]?.approved == true;
              final locked = approved || !_canEdit;

              return ListTile(
                title: Text(_nameOf(s).isEmpty ? 'Unnamed student' : _nameOf(s)),
                subtitle: Text(
                  approved
                      ? '${s['customId'] ?? ''}  •  Approved'
                      : (s['customId'] ?? '').toString(),
                ),
                trailing: DropdownButton<String>(
                  value: _status[uid] ?? 'Present',
                  items: [
                    for (final st in _statuses)
                      DropdownMenuItem(value: st, child: Text(st)),
                  ],
                  onChanged: locked
                      ? null
                      : (v) => setState(() => _status[uid] = v ?? 'Present'),
                ),
              );
            },
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                onPressed: _canEdit ? _save : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.teal,
                  foregroundColor: Colors.white,
                ),
                icon: _saving
                    ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
                    : const Icon(Icons.check_circle),
                label: Text(_saving ? 'Saving...' : 'Save register'),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Students: the class roster, read-only.
// ---------------------------------------------------------------------------

class _ClassStudentsTab extends StatefulWidget {
  final ClassRef cls;

  const _ClassStudentsTab({super.key, required this.cls});

  @override
  State<_ClassStudentsTab> createState() => _ClassStudentsTabState();
}

class _ClassStudentsTabState extends State<_ClassStudentsTab> {
  // Created once so rebuilds don't re-subscribe to Firestore.
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _students = FirebaseFirestore.instance
      .collection('users')
      .where('role', isEqualTo: 'student')
      .where('classId', isEqualTo: widget.cls.id)
      .snapshots();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _students,
      builder: (context, snap) {
        if (snap.hasError) {
          return const Center(child: Text('Could not load students.'));
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final docs = snap.data!.docs.toList()
          ..sort((a, b) => _nameOf(a.data())
              .toLowerCase()
              .compareTo(_nameOf(b.data()).toLowerCase()));

        if (docs.isEmpty) {
          return const Center(child: Text('No students in this class yet.'));
        }

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                '${docs.length} student${docs.length == 1 ? '' : 's'} in ${widget.cls.name}',
                style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.teal),
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: docs.length,
                itemBuilder: (context, i) {
                  final d = docs[i].data();
                  final name = _nameOf(d);
                  final subjects = ((d['subjects'] as List?) ?? const [])
                      .map((e) => e.toString())
                      .join(', ');

                  return ListTile(
                    leading: CircleAvatar(
                      backgroundColor: Colors.teal.shade50,
                      child: Text(name.isEmpty ? '?' : name[0].toUpperCase()),
                    ),
                    title: Text(name.isEmpty ? 'Unnamed student' : name),
                    subtitle: Text(
                      '${d['customId'] ?? ''}  •  Parent ${d['parentId'] ?? 'not linked'}'
                          '${subjects.isEmpty ? '' : '\n$subjects'}',
                    ),
                    isThreeLine: subjects.isNotEmpty,
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Timetable: placeholder until the timetable phase.
// ---------------------------------------------------------------------------

class _ClassTimetableTab extends StatelessWidget {
  final ClassRef cls;

  const _ClassTimetableTab({required this.cls});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          'The timetable for ${cls.name} will appear here once the admin builds it.',
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}