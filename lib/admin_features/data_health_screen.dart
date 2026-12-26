import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shallara/admin_features/academic_settings_screen.dart';
import 'package:shallara/shared/curriculum_model.dart';

class _Issue {
  final String area;
  final String what;
  final String fix;
  final bool serious;

  const _Issue(this.area, this.what, this.fix, {this.serious = true});
}

const _areas = [
  'Academic year',
  'Accounts',
  'Students',
  'Staff',
  'Parents',
  'Classes',
  'Curriculum',
];

String _name(Map<String, dynamic>? d, String fallback) {
  final n = '${d?['firstName'] ?? ''} ${d?['lastName'] ?? ''}'.trim();
  return n.isEmpty ? fallback : n;
}

List<String> _list(dynamic v) => ((v as List?) ?? const []).map((e) => e.toString()).toList();

class DataHealthScreen extends StatefulWidget {
  const DataHealthScreen({super.key});

  @override
  State<DataHealthScreen> createState() => _DataHealthScreenState();
}

class _DataHealthScreenState extends State<DataHealthScreen> {
  final _db = FirebaseFirestore.instance;

  bool _loading = true;
  String? _error;
  int _checked = 0;
  List<_Issue> _issues = [];

  @override
  void initState() {
    super.initState();
    _scan();
  }

  Future<void> _scan() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final cfg = AcademicConfig.fromMap((await AcademicConfig.docRef.get()).data());
      final usersSnap = await _db.collection('users').get();
      final classSnap = await _db.collection('classes').get();
      final curSnap = await _db.collection('curriculum').get();

      final users = {for (final d in usersSnap.docs) d.id: d.data()};
      final classes = {for (final d in classSnap.docs) d.id: d.data()};
      final curriculum = curSnap.docs.map(CurriculumRow.fromDoc).toList();

      // login_ids can't be listed, only read one at a time, so check each ID.
      final withIds = users.entries
          .where((e) => (e.value['customId'] ?? '').toString().isNotEmpty)
          .toList();
      final loginSnaps = await Future.wait(
        withIds.map((e) => _db
            .collection('login_ids')
            .doc((e.value['customId'] ?? '').toString())
            .get()),
      );
      final loginFound = <String>{};
      for (var i = 0; i < withIds.length; i++) {
        if (loginSnaps[i].exists) {
          loginFound.add((withIds[i].value['customId'] ?? '').toString());
        }
      }

      // Subjects each grade offers as choices.
      final offered = <String, Set<String>>{};
      for (final r in curriculum) {
        if (!r.compulsory) {
          offered.putIfAbsent(r.grade, () => <String>{}).add(r.subject);
        }
      }

      final issues = <_Issue>[];

      if (!cfg.exists) {
        issues.add(const _Issue(
          'Academic year',
          'The current year and term are not set',
          'Open Academic Year and save them.',
        ));
      }

      for (final e in users.entries) {
        final uid = e.key;
        final d = e.value;
        final role = (d['role'] ?? '').toString();
        final id = (d['customId'] ?? '').toString();
        final who = _name(d, id.isEmpty ? uid : id);

        if (!const ['student', 'parent', 'staff', 'admin'].contains(role)) {
          issues.add(_Issue(
            'Accounts',
            '$who has no valid role ("$role")',
            'Open Manage Users and set the role.',
          ));
          continue;
        }

        if (id.isEmpty) {
          issues.add(_Issue('Accounts', '$who has no login ID', 'Set a customId in Manage Users.'));
        } else if (!loginFound.contains(id)) {
          issues.add(_Issue(
            'Accounts',
            '$who ($id) cannot sign in with their ID',
            'Run Sync Login IDs on the admin dashboard.',
          ));
        }

        if (role == 'student') {
          final grade = (d['grade'] ?? '').toString();

          if (!allGrades.contains(grade)) {
            issues.add(_Issue('Students', '$who has no valid grade', 'Set the grade in Manage Users.'));
          } else {
            final classId = (d['classId'] ?? '').toString();
            if (classId.isEmpty) {
              issues.add(_Issue('Students', '$who is not in a class', 'Assign a class in Manage Users.'));
            } else if (!classes.containsKey(classId)) {
              issues.add(_Issue(
                'Students',
                '$who is in a class that no longer exists',
                'Assign a class again in Manage Users.',
              ));
            }
          }

          final parentUid = (d['parentUid'] ?? '').toString();
          if (parentUid.isEmpty) {
            issues.add(_Issue(
              'Students',
              '$who has no parent linked',
              'Link a parent in Manage Users.',
              serious: false,
            ));
          } else if (!users.containsKey(parentUid)) {
            issues.add(_Issue(
              'Students',
              '$who points to a parent record that is missing',
              'Remove the link and link again in Manage Users.',
            ));
          }

          final offeredHere = offered[grade] ?? <String>{};
          for (final s in _list(d['subjects'])) {
            if (!offeredHere.contains(s)) {
              issues.add(_Issue(
                'Students',
                '$who takes "$s", which is not a choice subject for $grade',
                'Untick it in Manage Users.',
                serious: false,
              ));
            }
          }
        }

        if (role == 'staff') {
          if ((d['subject'] ?? '').toString().isEmpty) {
            issues.add(_Issue('Staff', '$who has no subject', 'Set Subject taught in Manage Users.'));
          }
          if (_list(d['grades']).isEmpty) {
            issues.add(_Issue('Staff', '$who has no grades taught', 'Tick the grades in Manage Users.'));
          }
        }

        if (role == 'parent') {
          final kids = _list(d['childrenUids']);
          if (kids.isEmpty) {
            issues.add(_Issue(
              'Parents',
              '$who has no children linked',
              'Link a student in Manage Users.',
              serious: false,
            ));
          }
          for (final k in kids) {
            final child = users[k];
            if (child == null) {
              issues.add(_Issue(
                'Parents',
                '$who is linked to a student record that is missing',
                'Unlink it in Manage Users.',
              ));
            } else if (child['parentUid'] != uid) {
              issues.add(_Issue(
                'Parents',
                '$who lists ${_name(child, k)}, but that student points to someone else',
                'Open Repair Links on the admin dashboard.',
              ));
            }
          }
        }
      }

      for (final c in classes.entries) {
        final cd = c.value;
        final cname = (cd['name'] ?? c.key).toString();

        if (!allGrades.contains((cd['grade'] ?? '').toString())) {
          issues.add(_Issue('Classes', '$cname has no valid grade', 'Recreate it on the Classes screen.'));
        }

        final teacher = (cd['classTeacherUid'] ?? '').toString();
        if (teacher.isEmpty) {
          issues.add(_Issue(
            'Classes',
            '$cname has no class teacher',
            'Assign one in Classes.',
            serious: false,
          ));
        } else if (users[teacher]?['role'] != 'staff') {
          issues.add(_Issue(
            'Classes',
            "$cname's class teacher is missing or is not a staff account",
            'Assign a teacher in Classes.',
          ));
        }
      }

      final blankByGrade = <String, int>{};
      for (final r in curriculum) {
        if (r.teacherUid.isEmpty) {
          blankByGrade[r.grade] = (blankByGrade[r.grade] ?? 0) + 1;
          continue;
        }

        final t = users[r.teacherUid];
        if (t == null) {
          issues.add(_Issue(
            'Curriculum',
            '${r.subject} (${r.grade}) is taught by an account that is missing',
            'Reassign it in Curriculum.',
          ));
        } else if (!_list(t['grades']).contains(r.grade)) {
          issues.add(_Issue(
            'Curriculum',
            '${r.subject} (${r.grade}): ${_name(t, r.teacherName)} is not set to teach ${r.grade}',
            'Tick the grade on their record, or reassign.',
            serious: false,
          ));
        }
      }
      for (final g in blankByGrade.entries) {
        final n = g.value;
        issues.add(_Issue(
          'Curriculum',
          '${g.key}: $n subject${n == 1 ? '' : 's'} with no teacher',
          'Open Curriculum and assign teachers.',
        ));
      }

      if (!mounted) return;
      setState(() {
        _checked = users.length + classes.length + curriculum.length;
        _issues = issues;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not run the check: $e';
        _loading = false;
      });
    }
  }

  Widget _summary() {
    final serious = _issues.where((i) => i.serious).length;
    final review = _issues.length - serious;

    final text = _issues.isEmpty
        ? 'Everything is ready. Checked $_checked records.'
        : '$serious to fix  •  $review to review  •  checked $_checked records';

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: (_issues.isEmpty ? Colors.green : Colors.orange).withOpacity(0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontWeight: FontWeight.w600,
          color: _issues.isEmpty ? Colors.green.shade800 : Colors.orange.shade900,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final byArea = <String, List<_Issue>>{};
    for (final i in _issues) {
      byArea.putIfAbsent(i.area, () => []).add(i);
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Data Health Check'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Check again',
            icon: const Icon(Icons.refresh),
            onPressed: _loading ? null : _scan,
          ),
        ],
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
        padding: const EdgeInsets.all(12),
        children: [
          _summary(),
          for (final area in _areas)
            if (byArea[area] != null)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ExpansionTile(
                  initiallyExpanded: byArea[area]!.any((i) => i.serious),
                  title: Text(
                    area,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    '${byArea[area]!.length} item${byArea[area]!.length == 1 ? '' : 's'}',
                  ),
                  children: [
                    for (final i in byArea[area]!)
                      ListTile(
                        dense: true,
                        leading: Icon(
                          i.serious ? Icons.error_outline : Icons.info_outline,
                          color: i.serious ? Colors.red : Colors.orange,
                        ),
                        title: Text(i.what),
                        subtitle: Text(i.fix),
                      ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}