import 'package:cloud_firestore/cloud_firestore.dart';

List<String> _listOf(dynamic v) =>
    ((v as List?) ?? const []).map((e) => e.toString()).toList();

class SchoolClass {
  final String id;
  final String name;
  final String grade;
  final String? teacherUid;

  const SchoolClass({
    required this.id,
    required this.name,
    required this.grade,
    required this.teacherUid,
  });

  factory SchoolClass.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    final teacher = d['classTeacherUid'];
    return SchoolClass(
      id: doc.id,
      name: (d['name'] ?? doc.id).toString(),
      grade: (d['grade'] ?? '').toString(),
      teacherUid: teacher is String && teacher.isNotEmpty ? teacher : null,
    );
  }
}

String fullName(Map<String, dynamic>? d) =>
    '${d?['firstName'] ?? ''} ${d?['lastName'] ?? ''}'.trim();

int gradeNumber(String grade) {
  final m = RegExp(r'\d+').firstMatch(grade);
  return m == null ? 0 : int.parse(m.group(0)!);
}

class SchoolDirectory {
  final List<SchoolClass> classes; // sorted by grade, then name
  final Map<String, Map<String, dynamic>> usersByUid;

  const SchoolDirectory._(this.classes, this.usersByUid);

  factory SchoolDirectory.fromSnapshots({
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> users,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> classes,
  }) {
    final list = classes.map(SchoolClass.fromDoc).toList()
      ..sort((a, b) {
        final g = gradeNumber(a.grade).compareTo(gradeNumber(b.grade));
        return g != 0 ? g : a.name.compareTo(b.name);
      });
    return SchoolDirectory._(
      list,
      {for (final u in users) u.id: u.data()},
    );
  }

  SchoolClass? classById(String? id) {
    if (id == null || id.isEmpty) return null;
    for (final c in classes) {
      if (c.id == id) return c;
    }
    return null;
  }

  String nameOf(String uid) => fullName(usersByUid[uid]);

  String teacherNameFor(SchoolClass? c) {
    final uid = c?.teacherUid;
    if (uid == null) return 'No class teacher';
    final name = nameOf(uid);
    return name.isEmpty ? 'Unknown teacher' : name;
  }

  List<SchoolClass> classesTaughtBy(String uid) =>
      classes.where((c) => c.teacherUid == uid).toList();

  // The student's parent. Checks both sides of the link.
  String? parentUidOf(String studentUid) {
    final direct = usersByUid[studentUid]?['parentUid'];
    if (direct is String && usersByUid.containsKey(direct)) return direct;

    for (final e in usersByUid.entries) {
      if (e.value['role'] == 'parent' &&
          _listOf(e.value['childrenUids']).contains(studentUid)) {
        return e.key;
      }
    }
    return null;
  }

  // The parent's children. Checks both sides of the link.
  List<String> childUidsOf(String parentUid) {
    final kids = <String>{..._listOf(usersByUid[parentUid]?['childrenUids'])};
    for (final e in usersByUid.entries) {
      if (e.value['role'] == 'student' && e.value['parentUid'] == parentUid) {
        kids.add(e.key);
      }
    }
    return kids.where(usersByUid.containsKey).toList();
  }
}