import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shallara/shared/report_card_view.dart';
import 'package:shallara/shared/report_model.dart';

class _Person {
  final String name;
  final List<ReportCard> reports;

  const _Person(this.name, this.reports);
}

int _newestFirst(ReportCard a, ReportCard b) {
  final y = b.year.compareTo(a.year);
  return y != 0 ? y : termRank(b.term).compareTo(termRank(a.term));
}

class MyReportsScreen extends StatefulWidget {
  const MyReportsScreen({super.key});

  @override
  State<MyReportsScreen> createState() => _MyReportsScreenState();
}

class _MyReportsScreenState extends State<MyReportsScreen> {
  final _db = FirebaseFirestore.instance;
  final _uid = FirebaseAuth.instance.currentUser?.uid ?? '';

  bool _loading = true;
  String? _error;
  List<_Person> _people = [];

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
      final me = await _db.collection('users').doc(_uid).get();
      final d = me.data() ?? {};
      final isParent = d['role'] == 'parent';

      final List<String> ids = isParent
          ? List<String>.from(d['childrenUids'] ?? const [])
          : [_uid];

      final people = <_Person>[];
      for (final id in ids) {
        final s = await _db.collection('users').doc(id).get();
        if (!s.exists) continue;

        // One query per student. Only published reports come back.
        final snap = await _db
            .collection('reports')
            .where('studentId', isEqualTo: id)
            .where('published', isEqualTo: true)
            .get();

        final reports = snap.docs.map(ReportCard.fromDoc).toList()
          ..sort(_newestFirst);

        final sd = s.data() ?? {};
        final name = '${sd['firstName'] ?? ''} ${sd['lastName'] ?? ''}'.trim();
        people.add(_Person(name.isEmpty ? 'Student' : name, reports));
      }

      if (!mounted) return;
      setState(() {
        _people = people;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load report cards. Check your connection.';
        _loading = false;
      });
    }
  }

  void _open(ReportCard r) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(
            title: Text('${r.term}, ${r.year}'),
            backgroundColor: Colors.teal,
            foregroundColor: Colors.white,
          ),
          body: ReportCardView(report: r),
        ),
      ),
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
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              ElevatedButton(onPressed: _load, child: const Text('Retry')),
            ],
          ),
        ),
      )
          : _people.isEmpty
          ? const Center(child: Text('No students are linked to this account yet.'))
          : RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            for (final p in _people)
              Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: ExpansionTile(
                  initiallyExpanded: _people.length == 1,
                  title: Text(p.name),
                  subtitle: Text(
                    p.reports.isEmpty
                        ? 'No published report cards yet'
                        : '${p.reports.length} report card${p.reports.length == 1 ? '' : 's'}',
                  ),
                  children: [
                    for (final r in p.reports)
                      ListTile(
                        leading: const Icon(Icons.assignment, color: Colors.indigo),
                        title: Text('${r.term}, ${r.year}'),
                        subtitle: Text(
                          'Attendance ${r.attendance.percent}%'
                              '${r.className.isEmpty ? '' : '  •  ${r.className}'}',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _open(r),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}