import 'package:cloud_firestore/cloud_firestore.dart';

const termOrder = ['1st Term', '2nd Term', '3rd Term'];

int termRank(String term) {
  final i = termOrder.indexOf(term);
  return i < 0 ? 0 : i;
}

// The fields on a result line, in sheet order.
const reportScoreFields = [
  'classwork',
  'homework',
  'test1',
  'test2',
  'exam',
  'total',
  'grade',
  'comment',
];

// One report per student, year and term.
String reportDocId(String year, String term, String studentUid) =>
    '${year}__${term.replaceAll(' ', '').toLowerCase()}__$studentUid';

// Letter grade for a total out of 100. Change the bands here.
String letterFor(num total) {
  if (total >= 70) return 'A';
  if (total >= 60) return 'B';
  if (total >= 50) return 'C';
  if (total >= 40) return 'D';
  return 'F';
}

String ordinal(int n) {
  final mod100 = n % 100;
  if (mod100 >= 11 && mod100 <= 13) return '${n}th';
  return switch (n % 10) {
    1 => '${n}st',
    2 => '${n}nd',
    3 => '${n}rd',
    _ => '${n}th',
  };
}

String fmtAvg(double? v) => v == null ? '-' : v.toStringAsFixed(1);

String posText(int? p, int size) => p == null ? '-' : '${ordinal(p)} of $size';

double? _numOf(dynamic v) => v is num ? v.toDouble() : null;

int? _intOf(dynamic v) => v is num ? v.toInt() : null;

class ReportSubject {
  final String subject;
  final String teacher;
  final Map<String, dynamic> scores;
  final double? classAverage;

  const ReportSubject({
    required this.subject,
    required this.teacher,
    required this.scores,
    this.classAverage,
  });

  factory ReportSubject.fromMap(Map<String, dynamic> m) => ReportSubject(
    subject: (m['subject'] ?? '').toString(),
    teacher: (m['teacher'] ?? '').toString(),
    scores: {for (final f in reportScoreFields) f: m[f]},
    classAverage: _numOf(m['classAverage']),
  );

  Map<String, dynamic> toMap() => {
    'subject': subject,
    'teacher': teacher,
    'classAverage': classAverage,
    for (final f in reportScoreFields) f: scores[f],
  };
}

class AttendanceSummary {
  final int present;
  final int absent;
  final int late;

  const AttendanceSummary({
    required this.present,
    required this.absent,
    required this.late,
  });

  int get total => present + absent + late;

  int get percent => total == 0 ? 0 : ((present / total) * 100).round();

  Map<String, dynamic> toMap() => {
    'present': present,
    'absent': absent,
    'late': late,
  };

  factory AttendanceSummary.fromMap(Map<String, dynamic>? m) => AttendanceSummary(
    present: (m?['present'] as num?)?.toInt() ?? 0,
    absent: (m?['absent'] as num?)?.toInt() ?? 0,
    late: (m?['late'] as num?)?.toInt() ?? 0,
  );
}

class ReportCard {
  final String id;
  final String studentId;
  final String studentName;
  final String customId;
  final String grade;
  final String className;
  final String year;
  final String term;
  final String remark;
  final bool published;
  final List<ReportSubject> subjects;
  final AttendanceSummary attendance;
  final DateTime? publishedAt;

  final double? average;
  final double? classAverage;
  final int? classPosition;
  final int classSize;
  final double? gradeAverage;
  final int? gradePosition;
  final int gradeSize;

  const ReportCard({
    required this.id,
    required this.studentId,
    required this.studentName,
    required this.customId,
    required this.grade,
    required this.className,
    required this.year,
    required this.term,
    required this.remark,
    required this.published,
    required this.subjects,
    required this.attendance,
    required this.publishedAt,
    this.average,
    this.classAverage,
    this.classPosition,
    this.classSize = 0,
    this.gradeAverage,
    this.gradePosition,
    this.gradeSize = 0,
  });

  factory ReportCard.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    final att = d['attendance'];
    final pubTs = d['publishedAt'];

    return ReportCard(
      id: doc.id,
      studentId: (d['studentId'] ?? '').toString(),
      studentName: (d['studentName'] ?? '').toString(),
      customId: (d['customId'] ?? '').toString(),
      grade: (d['grade'] ?? '').toString(),
      className: (d['className'] ?? '').toString(),
      year: (d['year'] ?? '').toString(),
      term: (d['term'] ?? '').toString(),
      remark: (d['remark'] ?? '').toString(),
      published: d['published'] == true,
      subjects: ((d['subjects'] as List?) ?? const [])
          .whereType<Map>()
          .map((m) => ReportSubject.fromMap(Map<String, dynamic>.from(m)))
          .toList(),
      attendance: AttendanceSummary.fromMap(
        att is Map ? Map<String, dynamic>.from(att) : null,
      ),
      publishedAt: pubTs is Timestamp ? pubTs.toDate() : null,
      average: _numOf(d['average']),
      classAverage: _numOf(d['classAverage']),
      classPosition: _intOf(d['classPosition']),
      classSize: _intOf(d['classSize']) ?? 0,
      gradeAverage: _numOf(d['gradeAverage']),
      gradePosition: _intOf(d['gradePosition']),
      gradeSize: _intOf(d['gradeSize']) ?? 0,
    );
  }
}