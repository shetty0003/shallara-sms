import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shallara/shared/report_model.dart';

class GenerateResult {
  final int built;
  final int kept;
  final int empty;

  const GenerateResult(this.built, this.kept, this.empty);
}

class ReportService {
  static final _db = FirebaseFirestore.instance;

  static String _name(Map<String, dynamic>? d) =>
      '${d?['firstName'] ?? ''} ${d?['lastName'] ?? ''}'.trim();

  static double? _totalOf(Map<String, dynamic> r) {
    final t = r['total'];
    return t is num ? t.toDouble() : null;
  }

  static double _round2(double v) => double.parse(v.toStringAsFixed(2));

  static double _mean(Iterable<double> xs) {
    final list = xs.toList();
    return list.reduce((a, b) => a + b) / list.length;
  }

  // Equal scores share a position, e.g. 1, 2, 2, 4.
  static Map<String, int> _ranks(List<String> uids, Map<String, double> scores) => {
    for (final u in uids)
      u: 1 + uids.where((o) => scores[o]! > scores[u]!).length,
  };

  static double? _classAvg(Map<String, List<double>> m, String classId, String subject) {
    final list = m['$classId|$subject'];
    return list == null ? null : _round2(_mean(list));
  }

  // Builds draft reports from approved results and attendance.
  // Published reports are never touched. Drafts are rebuilt and keep their remark.
  static Future<GenerateResult> generate({
    required String year,
    required String term,
    String? grade,
    String? onlyStudentId,
    required String byUid,
  }) async {
    // Every student, so positions are ranked against the whole grade.
    final allStudents =
    await _db.collection('users').where('role', isEqualTo: 'student').get();
    final studentsById = {for (final s in allStudents.docs) s.id: s.data()};

    final gradeSnap = await _db
        .collection('grades')
        .where('year', isEqualTo: year)
        .where('term', isEqualTo: term)
        .where('approved', isEqualTo: true)
        .get();
    final attSnap = await _db
        .collection('attendance')
        .where('year', isEqualTo: year)
        .where('term', isEqualTo: term)
        .where('approved', isEqualTo: true)
        .get();
    final existingSnap = await _db
        .collection('reports')
        .where('year', isEqualTo: year)
        .where('term', isEqualTo: term)
        .get();
    final curSnap = await _db.collection('curriculum').get();
    final classSnap = await _db.collection('classes').get();

    final resultsBy = <String, List<Map<String, dynamic>>>{};
    for (final g in gradeSnap.docs) {
      final sid = (g.data()['studentId'] ?? '').toString();
      if (!studentsById.containsKey(sid)) continue;
      resultsBy.putIfAbsent(sid, () => []).add(g.data());
    }

    final statusesBy = <String, List<String>>{};
    for (final a in attSnap.docs) {
      statusesBy
          .putIfAbsent((a.data()['studentId'] ?? '').toString(), () => [])
          .add((a.data()['status'] ?? '').toString());
    }

    final existing = {for (final r in existingSnap.docs) r.id: r.data()};

    final teacherOf = <String, String>{};
    for (final c in curSnap.docs) {
      final d = c.data();
      final t = (d['teacherName'] ?? '').toString();
      if (t.isNotEmpty) teacherOf['${d['grade']}|${d['subject']}'] = t;
    }

    final classNames = {
      for (final c in classSnap.docs) c.id: (c.data()['name'] ?? '').toString(),
    };

    // Overall average per student: the mean of their subject totals.
    final overall = <String, double>{};
    for (final e in resultsBy.entries) {
      final totals = e.value.map(_totalOf).whereType<double>().toList();
      if (totals.isNotEmpty) overall[e.key] = _round2(_mean(totals));
    }

    final classMembers = <String, List<String>>{};
    final gradeMembers = <String, List<String>>{};
    for (final uid in overall.keys) {
      final d = studentsById[uid]!;
      final g = (d['grade'] ?? '').toString();
      final c = (d['classId'] ?? '').toString();
      gradeMembers.putIfAbsent(g, () => []).add(uid);
      if (c.isNotEmpty) classMembers.putIfAbsent(c, () => []).add(uid);
    }

    final classRank = <String, int>{};
    for (final m in classMembers.values) {
      classRank.addAll(_ranks(m, overall));
    }
    final gradeRank = <String, int>{};
    for (final m in gradeMembers.values) {
      gradeRank.addAll(_ranks(m, overall));
    }

    // Totals per class and subject, for each subject's class average.
    final classSubject = <String, List<double>>{};
    for (final e in resultsBy.entries) {
      if (!overall.containsKey(e.key)) continue;
      final c = (studentsById[e.key]?['classId'] ?? '').toString();
      if (c.isEmpty) continue;
      for (final r in e.value) {
        final t = _totalOf(r);
        final s = (r['subject'] ?? '').toString();
        if (t != null && s.isNotEmpty) {
          classSubject.putIfAbsent('$c|$s', () => []).add(t);
        }
      }
    }

    final students = allStudents.docs.where((d) {
      if (onlyStudentId != null && d.id != onlyStudentId) return false;
      if (grade != null && d.data()['grade'] != grade) return false;
      return true;
    }).toList()
      ..sort((a, b) =>
          _name(a.data()).toLowerCase().compareTo(_name(b.data()).toLowerCase()));

    var built = 0;
    var kept = 0;
    var empty = 0;
    var batch = _db.batch();
    var pending = 0;

    for (final s in students) {
      final id = reportDocId(year, term, s.id);
      final old = existing[id];

      if (old?['published'] == true) {
        kept++;
        continue;
      }

      final results = (resultsBy[s.id] ?? const <Map<String, dynamic>>[])
          .where((r) => (r['subject'] ?? '').toString().isNotEmpty)
          .toList();
      final statuses = statusesBy[s.id] ?? const <String>[];

      if (results.isEmpty && statuses.isEmpty) {
        empty++;
        continue;
      }

      final sd = s.data();
      final sGrade = (sd['grade'] ?? '').toString();
      final classId = (sd['classId'] ?? '').toString();

      final subjects = [
        for (final r in results)
          ReportSubject(
            subject: (r['subject'] ?? '').toString(),
            teacher: teacherOf['$sGrade|${r['subject']}'] ?? '',
            scores: {for (final f in reportScoreFields) f: r[f]},
            classAverage: classId.isEmpty
                ? null
                : _classAvg(classSubject, classId, (r['subject'] ?? '').toString()),
          ).toMap(),
      ]..sort((a, b) => (a['subject'] as String).compareTo(b['subject'] as String));

      final attendance = AttendanceSummary(
        present: statuses.where((x) => x == 'Present').length,
        absent: statuses.where((x) => x == 'Absent').length,
        late: statuses.where((x) => x == 'Late').length,
      );

      final cls = classMembers[classId];
      final grd = gradeMembers[sGrade];

      batch.set(_db.collection('reports').doc(id), {
        'studentId': s.id,
        'studentName': _name(sd),
        'customId': (sd['customId'] ?? '').toString(),
        'grade': sGrade,
        'classId': classId,
        'className': classNames[classId] ?? '',
        'year': year,
        'term': term,
        'subjects': subjects,
        'attendance': attendance.toMap(),
        'average': overall[s.id],
        'classAverage':
        cls == null ? null : _round2(_mean(cls.map((m) => overall[m]!))),
        'classPosition': classRank[s.id],
        'classSize': cls?.length ?? 0,
        'gradeAverage':
        grd == null ? null : _round2(_mean(grd.map((m) => overall[m]!))),
        'gradePosition': gradeRank[s.id],
        'gradeSize': grd?.length ?? 0,
        'remark': (old?['remark'] ?? '').toString(),
        'published': false,
        'generatedBy': byUid,
        'generatedAt': FieldValue.serverTimestamp(),
      });

      built++;
      pending++;
      if (pending == 400) {
        await batch.commit();
        batch = _db.batch();
        pending = 0;
      }
    }

    if (pending > 0) await batch.commit();
    return GenerateResult(built, kept, empty);
  }

  static Future<void> setPublished(
      List<String> ids,
      bool publish,
      String byUid,
      ) async {
    var batch = _db.batch();
    var pending = 0;

    for (final id in ids) {
      batch.update(_db.collection('reports').doc(id), {
        'published': publish,
        'publishedAt':
        publish ? FieldValue.serverTimestamp() : FieldValue.delete(),
        'publishedBy': publish ? byUid : FieldValue.delete(),
      });
      pending++;
      if (pending == 400) {
        await batch.commit();
        batch = _db.batch();
        pending = 0;
      }
    }

    if (pending > 0) await batch.commit();
  }

  // Publishes every draft for a term, optionally for one grade.
  static Future<int> publishDrafts({
    required String year,
    required String term,
    String? grade,
    required String byUid,
  }) async {
    Query<Map<String, dynamic>> q = _db
        .collection('reports')
        .where('year', isEqualTo: year)
        .where('term', isEqualTo: term)
        .where('published', isEqualTo: false);
    if (grade != null) q = q.where('grade', isEqualTo: grade);

    final ids = (await q.get()).docs.map((d) => d.id).toList();
    await setPublished(ids, true, byUid);
    return ids.length;
  }

  static Future<void> setRemark(String id, String remark) =>
      _db.collection('reports').doc(id).update({'remark': remark.trim()});
}