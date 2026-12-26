import 'package:cloud_firestore/cloud_firestore.dart';

const allGrades = [
  'Grade 1', 'Grade 2', 'Grade 3', 'Grade 4', 'Grade 5', 'Grade 6',
  'Grade 7', 'Grade 8', 'Grade 9', 'Grade 10', 'Grade 11', 'Grade 12',
];

const subjectCategories = [
  'Languages',
  'Math & Science',
  'Digital',
  'Vocational',
  'Society & Values',
  'Health & Arts',
  'Religious',
  'Trade',
  'Elective',
  'Optional',
];

String slugOf(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
    .replaceAll(RegExp(r'^-+|-+$'), '');

int gradeNo(String grade) {
  final m = RegExp(r'\d+').firstMatch(grade);
  return m == null ? 0 : int.parse(m.group(0)!);
}

String levelLabel(String grade) {
  final n = gradeNo(grade);
  if (n <= 3) return 'Primary 1–3';
  if (n <= 6) return 'Primary 4–6';
  if (n <= 9) return 'JSS 1–3';
  return 'SS 1–3';
}

// One curriculum row per grade and subject, e.g. "grade-1__mathematics".
String curriculumDocId(String grade, String subjectId) =>
    '${slugOf(grade)}__$subjectId';

class CurriculumRow {
  final String id;
  final String grade;
  final String subjectId;
  final String subject;
  final String category;
  final bool compulsory;
  final String teacherUid;
  final String teacherName;

  const CurriculumRow({
    required this.id,
    required this.grade,
    required this.subjectId,
    required this.subject,
    required this.category,
    required this.compulsory,
    required this.teacherUid,
    required this.teacherName,
  });

  factory CurriculumRow.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return CurriculumRow(
      id: doc.id,
      grade: (d['grade'] ?? '').toString(),
      subjectId: (d['subjectId'] ?? '').toString(),
      subject: (d['subject'] ?? '').toString(),
      category: (d['category'] ?? '').toString(),
      compulsory: d['compulsory'] == true,
      teacherUid: (d['teacherUid'] ?? '').toString(),
      teacherName: (d['teacherName'] ?? '').toString(),
    );
  }
}

// Compulsory subjects first, then by category, then by name.
int compareRows(CurriculumRow a, CurriculumRow b) {
  if (a.compulsory != b.compulsory) return a.compulsory ? -1 : 1;
  final c = a.category.compareTo(b.category);
  return c != 0 ? c : a.subject.toLowerCase().compareTo(b.subject.toLowerCase());
}