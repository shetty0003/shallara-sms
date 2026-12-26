import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shallara/admin_features/academic_settings_screen.dart';
import 'package:shallara/shared/curriculum_model.dart';

const _cols = ['test1', 'test2', 'homework', 'classwork', 'exam', 'total', 'grade', 'comment'];
const _labels = ['TEST 1', 'TEST 2', 'HW', 'CW', 'EXAM', 'TOTAL', 'GRADE', 'COMMENT'];

String _nameOf(Map<String, dynamic>? d) =>
    '${d?['firstName'] ?? ''} ${d?['lastName'] ?? ''}'.trim();

Color _letterColor(String g) => switch (g) {
  'A' => Colors.green,
  'B' => Colors.blue,
  'C' => Colors.orange,
  'D' => Colors.deepOrange,
  'F' => Colors.red,
  _ => Colors.black87,
};

class _Child {
  final String uid;
  final String name;
  final String customId;
  final String grade;
  final List<String> subjects;

  const _Child({
    required this.uid,
    required this.name,
    required this.customId,
    required this.grade,
    required this.subjects,
  });
}

class _ChildData {
  final List<CurriculumRow> curriculum;
  final Map<String, Map<String, dynamic>> records; // subject name -> approved record

  const _ChildData(this.curriculum, this.records);
}

class _Line {
  final String subject;
  final String teacher;
  final Map<String, dynamic>? record;

  const _Line(this.subject, this.teacher, this.record);
}

class GradeScreen extends StatefulWidget {
  const GradeScreen({super.key});

  @override
  State<GradeScreen> createState() => _GradeScreenState();
}

class _GradeScreenState extends State<GradeScreen> {
  final _db = FirebaseFirestore.instance;
  final _uid = FirebaseAuth.instance.currentUser?.uid ?? '';

  AcademicConfig? _cfg;
  String _term = AcademicConfig.terms.first;
  String _year = DateTime.now().year.toString();
  List<_Child> _children = [];
  Map<String, _ChildData> _data = {};
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _init();
  }

  static _Child _childFrom(String id, Map<String, dynamic> d) => _Child(
    uid: id,
    name: _nameOf(d),
    customId: (d['customId'] ?? '').toString(),
    grade: (d['grade'] ?? '').toString(),
    subjects: List<String>.from(d['subjects'] ?? const []),
  );

  Future<void> _init() async {
    try {
      final cfg = AcademicConfig.fromMap((await AcademicConfig.docRef.get()).data());
      final me = await _db.collection('users').doc(_uid).get();
      final d = me.data() ?? {};
      final role = (d['role'] ?? '').toString();

      final children = <_Child>[];
      if (role == 'student') {
        children.add(_childFrom(_uid, d));
      } else if (role == 'parent') {
        final ids = List<String>.from(d['childrenUids'] ?? const []);
        final docs = await Future.wait(
          ids.map((id) => _db.collection('users').doc(id).get()),
        );
        for (final s in docs) {
          if (s.exists && s.data() != null) children.add(_childFrom(s.id, s.data()!));
        }
      }

      if (!mounted) return;
      setState(() {
        _cfg = cfg;
        _term = cfg.term;
        _year = cfg.year;
        _children = children;
      });
      await _loadResults();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load results: $e';
        _loading = false;
      });
    }
  }

  Future<void> _loadResults() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final term = _term;
      final year = _year;

      final entries = await Future.wait(_children.map((c) async {
        final curriculum = await _db
            .collection('curriculum')
            .where('grade', isEqualTo: c.grade)
            .get();

        final recs = await _db
            .collection('grades')
            .where('studentId', isEqualTo: c.uid)
            .where('approved', isEqualTo: true)
            .where('term', isEqualTo: term)
            .where('year', isEqualTo: year)
            .get();

        final records = <String, Map<String, dynamic>>{};
        for (final r in recs.docs) {
          records.putIfAbsent((r.data()['subject'] ?? '').toString(), () => r.data());
        }

        final rows = curriculum.docs.map(CurriculumRow.fromDoc).toList()
          ..sort(compareRows);

        return MapEntry(c.uid, _ChildData(rows, records));
      }));

      if (!mounted) return;
      setState(() {
        _data = Map.fromEntries(entries);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load results: $e';
        _loading = false;
      });
    }
  }

  // Compulsory subjects, plus any choice subject the child takes,
  // plus any result recorded for a subject missing from the curriculum.
  List<_Line> _linesFor(_Child c, _ChildData d) {
    final out = <_Line>[];
    final seen = <String>{};

    for (final r in d.curriculum) {
      if (!(r.compulsory || c.subjects.contains(r.subject))) continue;
      seen.add(r.subject);
      out.add(_Line(r.subject, r.teacherName, d.records[r.subject]));
    }
    for (final e in d.records.entries) {
      if (!seen.contains(e.key)) out.add(_Line(e.key, '', e.value));
    }
    return out;
  }

  String? _average(List<_Line> lines) {
    final totals = <double>[];
    for (final l in lines) {
      final t = l.record?['total'];
      if (t is num) totals.add(t.toDouble());
    }
    if (totals.isEmpty) return null;
    return (totals.reduce((a, b) => a + b) / totals.length).toStringAsFixed(1);
  }

  static Widget _cell(String text, {bool bold = false, Color? color}) => Padding(
    padding: const EdgeInsets.all(8),
    child: Text(
      text,
      style: TextStyle(
        fontWeight: bold ? FontWeight.bold : FontWeight.normal,
        color: color,
      ),
    ),
  );

  static Widget _valueCell(Map<String, dynamic>? rec, String col) {
    final v = rec?[col];
    final text = (v == null || v.toString().isEmpty) ? '—' : v.toString();

    Color? color;
    if (v != null && col == 'total' && v is num) {
      color = v >= 70 ? Colors.green : (v >= 50 ? Colors.orange : Colors.red);
    }
    if (v != null && col == 'grade') {
      color = _letterColor(v.toString());
    }

    return _cell(text, bold: col == 'total' || col == 'grade', color: color);
  }

  Widget _table(List<_Line> lines) => Table(
    border: TableBorder.all(color: Colors.grey.shade300),
    defaultColumnWidth: const FixedColumnWidth(84),
    columnWidths: const <int, TableColumnWidth>{
      0: FixedColumnWidth(150),
      1: FixedColumnWidth(130),
    },
    children: [
      TableRow(
        decoration: BoxDecoration(color: Colors.teal.shade50),
        children: [
          _cell('SUBJECT', bold: true),
          _cell('TEACHER', bold: true),
          for (final l in _labels) _cell(l, bold: true),
        ],
      ),
      for (final line in lines)
        TableRow(
          children: [
            _cell(line.subject, bold: true),
            _cell(line.teacher.isEmpty ? '—' : line.teacher),
            for (final col in _cols) _valueCell(line.record, col),
          ],
        ),
    ],
  );

  Widget _childCard(_Child c) {
    final d = _data[c.uid];
    final lines = d == null ? <_Line>[] : _linesFor(c, d);
    final avg = _average(lines);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ExpansionTile(
        initiallyExpanded: _children.length == 1,
        title: Text(c.name.isEmpty ? c.customId : '${c.name}  (${c.customId})'),
        subtitle: Text(c.grade.isEmpty ? 'No grade set' : c.grade),
        children: [
          if (d == null)
            const Padding(
              padding: EdgeInsets.all(16),
              child: LinearProgressIndicator(),
            )
          else if (lines.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text('No approved results for $_term, $_year yet.'),
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.all(12),
                  child: _table(lines),
                ),
                if (avg != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Text(
                      'Average total: $avg',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _body(AcademicConfig? cfg) {
    if (_loading && _cfg == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(_error!, textAlign: TextAlign.center),
        ),
      );
    }
    if (_children.isEmpty) {
      return const Center(child: Text('No students are linked to this account yet.'));
    }

    return RefreshIndicator(
      onRefresh: _loadResults,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _term,
                  decoration: const InputDecoration(
                    labelText: 'Term',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final t in AcademicConfig.terms)
                      DropdownMenuItem(value: t, child: Text(t)),
                  ],
                  onChanged: _loading
                      ? null
                      : (v) {
                    if (v == null) return;
                    setState(() => _term = v);
                    _loadResults();
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _year,
                  decoration: const InputDecoration(
                    labelText: 'Year',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final y in cfg?.yearOptions ?? [_year])
                      DropdownMenuItem(value: y, child: Text(y)),
                  ],
                  onChanged: _loading
                      ? null
                      : (v) {
                    if (v == null) return;
                    setState(() => _year = v);
                    _loadResults();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final c in _children) _childCard(c),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Results'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
      ),
      body: _body(_cfg),
    );
  }
}