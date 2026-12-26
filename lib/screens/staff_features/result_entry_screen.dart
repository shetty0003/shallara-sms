import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shallara/admin_features/academic_settings_screen.dart';
import 'package:shallara/shared/curriculum_model.dart';
import 'package:shallara/shared/report_model.dart';

// Maximum mark for each part. Totals are out of 100.
const _parts = {
  'classwork': 10,
  'homework': 10,
  'test1': 10,
  'test2': 10,
  'exam': 60,
};

const _labels = {
  'classwork': 'CW',
  'homework': 'HW',
  'test1': 'Test 1',
  'test2': 'Test 2',
  'exam': 'Exam',
};

String _nameOf(Map<String, dynamic>? d) =>
    '${d?['firstName'] ?? ''} ${d?['lastName'] ?? ''}'.trim();

String _gradeDocId(String year, String term, String subjectId, String studentUid) =>
    '${year}__${term.replaceAll(' ', '').toLowerCase()}__${subjectId}__$studentUid';

class _Assignment {
  final String grade;
  final String subject;
  final String subjectId;

  const _Assignment(this.grade, this.subject, this.subjectId);
}

class _Row {
  final String uid;
  final String name;
  final String customId;
  final String classId;
  final Map<String, TextEditingController> marks = {
    for (final f in _parts.keys) f: TextEditingController(),
  };
  final TextEditingController comment = TextEditingController();
  bool approved = false;
  bool hasDraft = false;

  _Row(this.uid, this.name, this.customId, this.classId);

  void disposeControllers() {
    for (final c in marks.values) {
      c.dispose();
    }
    comment.dispose();
  }

  bool get anyFilled => marks.values.any((c) => c.text.trim().isNotEmpty);

  // The total once all five marks are whole numbers, otherwise null.
  int? get total {
    var sum = 0;
    for (final f in _parts.keys) {
      final v = int.tryParse(marks[f]!.text.trim());
      if (v == null) return null;
      sum += v;
    }
    return sum;
  }
}

class ResultEntryScreen extends StatefulWidget {
  const ResultEntryScreen({super.key});

  @override
  State<ResultEntryScreen> createState() => _ResultEntryScreenState();
}

class _ResultEntryScreenState extends State<ResultEntryScreen> {
  final _db = FirebaseFirestore.instance;
  final _uid = FirebaseAuth.instance.currentUser?.uid ?? '';

  AcademicConfig? _cfg;
  List<_Assignment> _assignments = [];
  _Assignment? _current;
  List<_Row> _rows = [];
  bool _loading = true;
  bool _saving = false;
  String? _error;

  bool get _writable => _cfg != null && _cfg!.exists && !_cfg!.isLocked(_cfg!.year);

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    for (final r in _rows) {
      r.disposeControllers();
    }
    super.dispose();
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _init() async {
    try {
      final cfg = AcademicConfig.fromMap((await AcademicConfig.docRef.get()).data());
      final mine = await _db
          .collection('curriculum')
          .where('teacherUid', isEqualTo: _uid)
          .get();

      final rows = mine.docs.map(CurriculumRow.fromDoc).toList()
        ..sort((a, b) {
          final g = gradeNo(a.grade).compareTo(gradeNo(b.grade));
          return g != 0 ? g : a.subject.compareTo(b.subject);
        });

      final assignments = [
        for (final r in rows) _Assignment(r.grade, r.subject, r.subjectId),
      ];

      if (!mounted) return;
      setState(() {
        _cfg = cfg;
        _assignments = assignments;
      });

      if (assignments.isNotEmpty) {
        await _select(assignments.first);
      } else if (mounted) {
        setState(() => _loading = false);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load: $e';
        _loading = false;
      });
    }
  }

  Future<void> _select(_Assignment a) async {
    final cfg = _cfg;
    if (cfg == null) return;

    setState(() {
      _loading = true;
      _current = a;
    });

    try {
      final studentsSnap = await _db
          .collection('users')
          .where('role', isEqualTo: 'student')
          .where('grade', isEqualTo: a.grade)
          .get();
      final students = studentsSnap.docs.toList()
        ..sort((x, y) =>
            _nameOf(x.data()).toLowerCase().compareTo(_nameOf(y.data()).toLowerCase()));

      final existingSnap = await _db
          .collection('grades')
          .where('year', isEqualTo: cfg.year)
          .where('term', isEqualTo: cfg.term)
          .where('subject', isEqualTo: a.subject)
          .get();
      final existing = {
        for (final g in existingSnap.docs)
          (g.data()['studentId'] ?? '').toString(): g.data(),
      };

      for (final r in _rows) {
        r.disposeControllers();
      }

      final rows = <_Row>[];
      for (final s in students) {
        final d = s.data();
        final name = _nameOf(d);
        final row = _Row(
          s.id,
          name.isEmpty ? 'Unnamed student' : name,
          (d['customId'] ?? '').toString(),
          (d['classId'] ?? '').toString(),
        );

        final prev = existing[s.id];
        for (final f in _parts.keys) {
          final v = prev?[f];
          row.marks[f]!.text = v == null ? '' : v.toString();
        }
        row.comment.text = (prev?['comment'] ?? '').toString();
        row.approved = prev?['approved'] == true;
        row.hasDraft = prev != null && !row.approved;
        rows.add(row);
      }

      if (!mounted) return;
      setState(() {
        _rows = rows;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load students: $e';
        _loading = false;
      });
    }
  }

  Future<void> _save() async {
    final cfg = _cfg;
    final a = _current;
    if (cfg == null || a == null) return;

    if (!_writable) {
      _snack('This year is locked. Results cannot be changed.');
      return;
    }

    final ready = <_Row>[];
    var partial = 0;
    for (final r in _rows) {
      if (r.approved || !r.anyFilled) continue;
      if (r.total == null) {
        partial++;
        continue;
      }
      ready.add(r);
    }

    for (final r in ready) {
      for (final f in _parts.keys) {
        final v = int.parse(r.marks[f]!.text.trim());
        if (v > _parts[f]!) {
          _snack('${r.name}: ${_labels[f]} cannot be more than ${_parts[f]}.');
          return;
        }
      }
    }

    if (ready.isEmpty) {
      _snack(partial > 0
          ? 'Fill all five marks for each student before saving.'
          : 'Nothing new to save.');
      return;
    }

    setState(() => _saving = true);
    try {
      var batch = _db.batch();
      var pending = 0;

      for (final r in ready) {
        final total = r.total!;
        final data = <String, dynamic>{
          'studentId': r.uid,
          'studentName': r.name,
          'customId': r.customId,
          'subject': a.subject,
          'subjectId': a.subjectId,
          'gradeLevel': a.grade,
          'classId': r.classId,
          'term': cfg.term,
          'year': cfg.year,
          for (final f in _parts.keys) f: int.parse(r.marks[f]!.text.trim()),
          'total': total,
          'grade': letterFor(total),
          'comment': r.comment.text.trim(),
          'teacherId': _uid,
          'approved': false,
          'timestamp': FieldValue.serverTimestamp(),
        };

        batch.set(
          _db.collection('grades').doc(_gradeDocId(cfg.year, cfg.term, a.subjectId, r.uid)),
          data,
          SetOptions(merge: true),
        );

        pending++;
        if (pending == 400) {
          await batch.commit();
          batch = _db.batch();
          pending = 0;
        }
      }
      if (pending > 0) await batch.commit();

      await _select(a);
      _snack('Saved ${ready.length} result${ready.length == 1 ? '' : 's'}.'
          '${partial > 0 ? ' $partial incomplete, not saved.' : ''}');
    } on FirebaseException catch (e) {
      _snack('Could not save (${e.code}). Check the year is open and the results are not approved.');
    } catch (e) {
      _snack('Could not save: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _banner(AcademicConfig cfg) {
    final ok = _writable;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: ok ? Colors.teal.shade50 : Colors.orange.shade50,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        ok
            ? '${cfg.year}  |  ${cfg.term}. Fill all five marks for a student to save them. '
            'Approved results are locked.'
            : cfg.exists
            ? '${cfg.year} is locked. Results can no longer be changed.'
            : 'The academic year is not set yet. Ask the admin to set it.',
        style: TextStyle(
          color: ok ? Colors.teal.shade900 : Colors.orange.shade900,
        ),
      ),
    );
  }

  Widget _statusChip(_Row r) {
    final String label;
    final Color color;
    if (r.approved) {
      label = 'Approved';
      color = Colors.green;
    } else if (r.hasDraft) {
      label = 'Draft';
      color = Colors.orange;
    } else {
      label = 'New';
      color = Colors.grey;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _rowCard(_Row r) {
    final locked = r.approved || !_writable || _saving;
    final total = r.total;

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
                _statusChip(r),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final f in _parts.keys)
                  SizedBox(
                    width: 100,
                    child: TextField(
                      controller: r.marks[f],
                      enabled: !locked,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: '${_labels[f]} /${_parts[f]}',
                        isDense: true,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  total == null ? 'Total: -' : 'Total: $total / 100',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const Spacer(),
                if (total != null)
                  Text(
                    'Grade ${letterFor(total)}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: r.comment,
              enabled: !locked,
              maxLength: 200,
              decoration: const InputDecoration(
                labelText: "Teacher's comment",
                isDense: true,
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cfg = _cfg;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Enter Results'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
      ),
      body: _error != null
          ? Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(_error!, textAlign: TextAlign.center),
        ),
      )
          : _loading && _cfg == null
          ? const Center(child: CircularProgressIndicator())
          : _assignments.isEmpty
          ? const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'No subjects are assigned to you yet. Ask the admin to set '
                'them in Curriculum.',
            textAlign: TextAlign.center,
          ),
        ),
      )
          : Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: DropdownButtonFormField<_Assignment>(
              key: ValueKey('${_current?.grade}|${_current?.subjectId}'),
              initialValue: _current,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Subject',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final a in _assignments)
                  DropdownMenuItem(
                    value: a,
                    child: Text(
                      '${a.grade}  •  ${a.subject}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: _saving
                  ? null
                  : (a) {
                if (a != null) _select(a);
              },
            ),
          ),
          if (cfg != null) _banner(cfg),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _rows.isEmpty
                ? const Center(
              child: Text('No students in this grade yet.'),
            )
                : ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: _rows.length,
              itemBuilder: (context, i) => _rowCard(_rows[i]),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: (_saving || !_writable || _rows.isEmpty)
                      ? null
                      : _save,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.teal,
                    foregroundColor: Colors.white,
                  ),
                  icon: _saving
                      ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                      : const Icon(Icons.save),
                  label: Text(_saving ? 'Saving...' : 'Save results'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}