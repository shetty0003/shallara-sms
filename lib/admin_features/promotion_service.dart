import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shallara/admin_features/school_directory.dart';

const _topGrade = 12;

class PromotionMove {
  final String uid;
  final String name;
  final String customId;
  final String fromGrade;
  final String toGrade; // empty when the student graduates
  final String fromClass;

  const PromotionMove({
    required this.uid,
    required this.name,
    required this.customId,
    required this.fromGrade,
    required this.toGrade,
    required this.fromClass,
  });

  bool get graduates => toGrade.isEmpty;
}

class PromotionPlan {
  final String year;
  final List<PromotionMove> moves;
  final List<String> skipped;
  final DateTime? ranAt; // set only once the run has finished

  const PromotionPlan({
    required this.year,
    required this.moves,
    required this.skipped,
    required this.ranAt,
  });

  bool get alreadyRan => ranAt != null;
}

class PromotionService {
  static final _db = FirebaseFirestore.instance;

  // Reads who would move. Changes nothing.
  static Future<PromotionPlan> preview(String year) async {
    final log = await _db.collection('promotions').doc(year).get();
    final logData = log.data();
    final done = logData?['status'] == 'done';
    final runAt = logData?['runAt'];

    final students = await _db
        .collection('users')
        .where('role', isEqualTo: 'student')
        .get();

    final moves = <PromotionMove>[];
    final skipped = <String>[];

    for (final doc in students.docs) {
      final d = doc.data();

      // Already graduated, or already moved by an earlier partial run.
      if (d['graduated'] == true) continue;
      if (d['promotedYear'] == year) continue;

      final name = fullName(d).isEmpty ? doc.id : fullName(d);
      final grade = (d['grade'] ?? '').toString();
      final n = gradeNumber(grade);

      if (n <= 0) {
        skipped.add('$name (grade: ${grade.isEmpty ? 'none' : grade})');
        continue;
      }

      moves.add(PromotionMove(
        uid: doc.id,
        name: name,
        customId: (d['customId'] ?? '').toString(),
        fromGrade: grade,
        toGrade: n >= _topGrade ? '' : 'Grade ${n + 1}',
        fromClass: (d['classId'] ?? '').toString(),
      ));
    }

    moves.sort((a, b) {
      final g = gradeNumber(a.fromGrade).compareTo(gradeNumber(b.fromGrade));
      return g != 0 ? g : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

    return PromotionPlan(
      year: year,
      moves: moves,
      skipped: skipped,
      ranAt: done && runAt is Timestamp ? runAt.toDate() : null,
    );
  }

  // Applies the promotions. Returns how many students were moved.
  static Future<int> run({required String year, required String byUid}) async {
    final logRef = _db.collection('promotions').doc(year);
    final log = await logRef.get();
    if (log.data()?['status'] == 'done') {
      throw StateError('Promotions for $year have already run.');
    }

    final plan = await preview(year);
    if (plan.moves.isEmpty) {
      throw StateError('No students need promoting.');
    }

    await logRef.set({
      'status': 'running',
      'startedBy': byUid,
      'startedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    var batch = _db.batch();
    var pending = 0;

    for (final m in plan.moves) {
      batch.update(_db.collection('users').doc(m.uid), {
        'grade': m.graduates ? m.fromGrade : m.toGrade,
        'classId': '',
        'promotedYear': year,
        if (m.graduates) 'graduated': true,
        if (m.graduates) 'graduatedYear': year,
      });

      pending++;
      if (pending == 400) {
        await batch.commit();
        batch = _db.batch();
        pending = 0;
      }
    }
    if (pending > 0) await batch.commit();

    await logRef.set({
      'status': 'done',
      'runBy': byUid,
      'runAt': FieldValue.serverTimestamp(),
      'promoted': plan.moves.where((m) => !m.graduates).length,
      'graduated': plan.moves.where((m) => m.graduates).length,
      'skipped': plan.skipped.length,
    }, SetOptions(merge: true));

    return plan.moves.length;
  }
}