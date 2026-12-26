import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shallara/admin_features/academic_settings_screen.dart';
import 'package:shallara/admin_features/report_service.dart';
import 'package:shallara/shared/curriculum_model.dart';
import 'package:shallara/shared/report_card_view.dart';
import 'package:shallara/shared/report_model.dart';

String _nameOf(Map<String, dynamic>? d) =>
    '${d?['firstName'] ?? ''} ${d?['lastName'] ?? ''}'.trim();

void _snackOn(BuildContext context, String msg) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
  );
}

Future<bool> _confirmDialog(
    BuildContext context,
    String title,
    String body,
    String action,
    ) async {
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
          child: Text(action),
        ),
      ],
    ),
  );
  return ok == true;
}

class ReportCardsScreen extends StatefulWidget {
  const ReportCardsScreen({super.key});

  @override
  State<ReportCardsScreen> createState() => _ReportCardsScreenState();
}

class _ReportCardsScreenState extends State<ReportCardsScreen> {
  final _db = FirebaseFirestore.instance;
  final _uid = FirebaseAuth.instance.currentUser?.uid ?? '';

  bool _loading = true;
  bool _busy = false;
  String? _error;

  List<String> _years = [];
  String _year = '';
  String _term = termOrder.first;
  String? _grade;

  List<QueryDocumentSnapshot<Map<String, dynamic>>> _students = [];
  Stream<QuerySnapshot<Map<String, dynamic>>>? _reports;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final cfg = AcademicConfig.fromMap((await AcademicConfig.docRef.get()).data());
      if (!mounted) return;
      setState(() {
        _years = cfg.yearOptions;
        _year = cfg.year;
        _term = cfg.term;
        _reports = _streamFor(_year, _term);
      });
      await _loadStudents();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load: $e';
        _loading = false;
      });
    }
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> _streamFor(String year, String term) =>
      _db
          .collection('reports')
          .where('year', isEqualTo: year)
          .where('term', isEqualTo: term)
          .snapshots();

  Future<void> _loadStudents() async {
    setState(() => _loading = true);
    try {
      Query<Map<String, dynamic>> q =
      _db.collection('users').where('role', isEqualTo: 'student');
      if (_grade != null) q = q.where('grade', isEqualTo: _grade);

      final docs = (await q.get()).docs.toList()
        ..sort((a, b) => _nameOf(a.data())
            .toLowerCase()
            .compareTo(_nameOf(b.data()).toLowerCase()));

      if (!mounted) return;
      setState(() {
        _students = docs;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load students: $e';
        _loading = false;
      });
    }
  }

  void _snack(String msg) => _snackOn(context, msg);

  Future<void> _build() async {
    final ok = await _confirmDialog(
      context,
      'Build draft reports?',
      'Build draft report cards for $_term, $_year'
          '${_grade == null ? '' : ' ($_grade)'} from approved results and attendance. '
          'Published reports are not changed.',
      'Build',
    );
    if (!ok || !mounted) return;

    setState(() => _busy = true);
    try {
      final r = await ReportService.generate(
        year: _year,
        term: _term,
        grade: _grade,
        byUid: _uid,
      );
      if (!mounted) return;
      _snack(
        'Built ${r.built} draft${r.built == 1 ? '' : 's'}. '
            '${r.kept} published kept. ${r.empty} with no approved results yet.',
      );
    } catch (e) {
      if (mounted) _snack('Could not build: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _publishDrafts() async {
    final ok = await _confirmDialog(
      context,
      'Publish drafts?',
      'Publish every draft for $_term, $_year'
          '${_grade == null ? '' : ' in $_grade'}? Students and parents will see them.',
      'Publish',
    );
    if (!ok || !mounted) return;

    setState(() => _busy = true);
    try {
      final n = await ReportService.publishDrafts(
        year: _year,
        term: _term,
        grade: _grade,
        byUid: _uid,
      );
      if (!mounted) return;
      _snack(n == 0 ? 'No drafts to publish.' : 'Published $n report${n == 1 ? '' : 's'}.');
    } catch (e) {
      if (mounted) _snack('Could not publish: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _filters() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          SizedBox(
            width: 150,
            child: DropdownButtonFormField<String>(
              isExpanded: true,
              isDense: true,
              initialValue: _year.isEmpty ? null : _year,
              decoration: const InputDecoration(
                labelText: 'Year',
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12),
              ),
              items: [
                for (final y in _years) DropdownMenuItem(value: y, child: Text(y)),
              ],
              onChanged: _busy
                  ? null
                  : (v) {
                if (v == null) return;
                setState(() {
                  _year = v;
                  _reports = _streamFor(v, _term);
                });
              },
            ),
          ),
          SizedBox(
            width: 150,
            child: DropdownButtonFormField<String>(
              isExpanded: true,
              isDense: true,
              initialValue: _term,
              decoration: const InputDecoration(
                labelText: 'Term',
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12),
              ),
              items: [
                for (final t in termOrder) DropdownMenuItem(value: t, child: Text(t)),
              ],
              onChanged: _busy
                  ? null
                  : (v) {
                if (v == null) return;
                setState(() {
                  _term = v;
                  _reports = _streamFor(_year, v);
                });
              },
            ),
          ),
          SizedBox(
            width: 150,
            child: DropdownButtonFormField<String?>(
              isExpanded: true,
              isDense: true,
              initialValue: _grade,
              decoration: const InputDecoration(
                labelText: 'Grade',
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12),
              ),
              items: [
                const DropdownMenuItem<String?>(value: null, child: Text('All grades')),
                for (final g in allGrades)
                  DropdownMenuItem<String?>(value: g, child: Text(g)),
              ],
              onChanged: _busy
                  ? null
                  : (v) {
                setState(() => _grade = v);
                _loadStudents();
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _body() {
    final stream = _reports;
    if (_loading || stream == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: stream,
      builder: (context, snap) {
        if (snap.hasError) {
          return const Center(child: Text('Could not load report cards.'));
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final reports = <String, ReportCard>{};
        for (final d in snap.data!.docs) {
          final r = ReportCard.fromDoc(d);
          reports[r.studentId] = r;
        }

        final published = reports.values.where((r) => r.published).length;
        final drafts = reports.length - published;
        final notBuilt = _students.where((s) => !reports.containsKey(s.id)).length;

        if (_students.isEmpty) {
          return const Center(child: Text('No students in this view.'));
        }

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                '$published published  •  $drafts draft${drafts == 1 ? '' : 's'}  •  '
                    '$notBuilt not built yet',
                style: const TextStyle(color: Colors.black54),
              ),
            ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                itemCount: _students.length,
                itemBuilder: (context, i) {
                  final s = _students[i];
                  final d = s.data();
                  final r = reports[s.id];

                  final status = r == null
                      ? 'Not built'
                      : r.published
                      ? 'Published'
                      : 'Draft';
                  final color = r == null
                      ? Colors.grey
                      : r.published
                      ? Colors.green
                      : Colors.orange;

                  final name = _nameOf(d);

                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      onTap: r == null
                          ? () => _snack('Build drafts first to create this report.')
                          : () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ReportDetailScreen(reportId: r.id),
                        ),
                      ),
                      title: Text(name.isEmpty ? 'Unnamed student' : name),
                      subtitle: Text('${d['customId'] ?? ''}  •  ${d['grade'] ?? ''}'),
                      trailing: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: color.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          status,
                          style: TextStyle(
                            color: color,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Report Cards'),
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
          : Column(
        children: [
          _filters(),
          Expanded(child: _body()),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _busy || _loading ? null : _build,
                      child: const Text('Build drafts'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _busy || _loading ? null : _publishDrafts,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.teal,
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('Publish drafts'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ReportDetailScreen extends StatefulWidget {
  final String reportId;

  const ReportDetailScreen({super.key, required this.reportId});

  @override
  State<ReportDetailScreen> createState() => _ReportDetailScreenState();
}

class _ReportDetailScreenState extends State<ReportDetailScreen> {
  final _db = FirebaseFirestore.instance;
  final _uid = FirebaseAuth.instance.currentUser?.uid ?? '';

  // Created once so rebuilds don't re-subscribe to Firestore.
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _doc =
  _db.collection('reports').doc(widget.reportId).snapshots();

  bool _busy = false;

  void _snack(String msg) => _snackOn(context, msg);

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      _snack(done);
    } catch (e) {
      if (!mounted) return;
      _snack(e is StateError ? e.message.toString() : 'Could not save: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editRemark(ReportCard r) async {
    final controller = TextEditingController(text: r.remark);
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remark'),
        content: TextField(
          controller: controller,
          maxLines: 4,
          maxLength: 500,
          decoration: const InputDecoration(
            hintText: 'Write a remark for this report',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    Future.delayed(const Duration(milliseconds: 300), controller.dispose);

    if (text == null) return;
    await _run(() => ReportService.setRemark(r.id, text), 'Remark saved.');
  }

  Future<void> _rebuild(ReportCard r) async {
    if (r.published) {
      _snack('Unpublish this report before rebuilding it.');
      return;
    }
    await _run(() async {
      final res = await ReportService.generate(
        year: r.year,
        term: r.term,
        grade: r.grade,
        onlyStudentId: r.studentId,
        byUid: _uid,
      );
      if (res.built == 0) {
        throw StateError('No approved results or attendance for this student yet.');
      }
    }, 'Draft rebuilt from the latest approved records.');
  }

  Future<void> _togglePublish(ReportCard r) async {
    final publish = !r.published;
    final ok = await _confirmDialog(
      context,
      publish ? 'Publish this report?' : 'Unpublish this report?',
      publish
          ? 'The student and their parents will see it.'
          : 'The student and their parents will no longer see it.',
      publish ? 'Publish' : 'Unpublish',
    );
    if (!ok) return;

    await _run(
          () => ReportService.setPublished([r.id], publish, _uid),
      publish ? 'Published.' : 'Unpublished.',
    );
  }

  Widget _scaffold(String title, Widget body) => Scaffold(
    appBar: AppBar(
      title: Text(title),
      backgroundColor: Colors.teal,
      foregroundColor: Colors.white,
    ),
    body: body,
  );

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _doc,
      builder: (context, snap) {
        if (snap.hasError) {
          return _scaffold(
            'Report card',
            const Center(child: Text('Could not load this report.')),
          );
        }
        if (!snap.hasData) {
          return _scaffold(
            'Report card',
            const Center(child: CircularProgressIndicator()),
          );
        }
        if (!snap.data!.exists) {
          return _scaffold(
            'Report card',
            const Center(child: Text('This report no longer exists.')),
          );
        }

        final r = ReportCard.fromDoc(snap.data!);

        return Scaffold(
          appBar: AppBar(
            title: Text(r.studentName.isEmpty ? 'Report card' : r.studentName),
            backgroundColor: Colors.teal,
            foregroundColor: Colors.white,
          ),
          body: ReportCardView(report: r, showStatus: true),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _busy ? null : () => _editRemark(r),
                      child: const Text('Remark'),
                    ),
                  ),
                  if (!r.published) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _busy ? null : () => _rebuild(r),
                        child: const Text('Rebuild'),
                      ),
                    ),
                  ],
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _busy ? null : () => _togglePublish(r),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: r.published ? Colors.orange : Colors.teal,
                        foregroundColor: Colors.white,
                      ),
                      child: Text(r.published ? 'Unpublish' : 'Publish'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}