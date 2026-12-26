import 'package:cloud_firestore/cloud_firestore.dart';

class RepairReport {
  final int fixed;
  final List<String> conflicts; // students linked to two parents
  final int orphans; // students whose parent no longer exists

  const RepairReport({
    required this.fixed,
    required this.conflicts,
    required this.orphans,
  });
}

class UserLinkService {
  static final _db = FirebaseFirestore.instance;

  // Finds one user by login ID (e.g. par-001) and role. Returns null if none.
  static Future<DocumentSnapshot<Map<String, dynamic>>?> findByCustomId(
      String customId,
      String role,
      ) async {
    final snap = await _db
        .collection('users')
        .where('customId', isEqualTo: customId.trim().toLowerCase())
        .where('role', isEqualTo: role)
        .limit(1)
        .get();
    return snap.docs.isEmpty ? null : snap.docs.first;
  }

  // Sets or clears a student's parent and keeps both sides in step.
  // Pass parentUid: null to unlink.
  static Future<void> setParent({
    required String studentUid,
    required String? parentUid,
    String parentCustomId = '',
  }) async {
    final studentRef = _db.collection('users').doc(studentUid);
    final studentSnap = await studentRef.get();
    final oldParentUid = studentSnap.data()?['parentUid'] as String?;

    final batch = _db.batch();

    if (oldParentUid != null && oldParentUid != parentUid) {
      batch.update(_db.collection('users').doc(oldParentUid), {
        'childrenUids': FieldValue.arrayRemove([studentUid]),
      });
    }

    if (parentUid != null) {
      batch.update(_db.collection('users').doc(parentUid), {
        'childrenUids': FieldValue.arrayUnion([studentUid]),
      });
    }

    batch.update(studentRef, {
      'parentUid': parentUid,
      'parentId': parentUid == null ? '' : parentCustomId,
    });

    await batch.commit();
  }

  // Makes every student's parentUid and every parent's childrenUids agree.
  // A student with exactly one claimed parent is linked to that parent.
  // A student claimed by two parents is reported and left as it is.
  static Future<RepairReport> repairLinks() async {
    final snap = await _db.collection('users').get();
    final users = {for (final d in snap.docs) d.id: d.data()};

    String nameOf(String uid) => fullName(users[uid]);
    bool hasRole(String uid, String role) => users[uid]?['role'] == role;

    // Which parents claim each student, from either side of the link.
    final claims = <String, Set<String>>{};
    for (final e in users.entries) {
      if (e.value['role'] == 'parent') {
        for (final s in _listOf(e.value['childrenUids'])) {
          if (hasRole(s, 'student')) claims.putIfAbsent(s, () => <String>{}).add(e.key);
        }
      }
      if (e.value['role'] == 'student') {
        final p = e.value['parentUid'];
        if (p is String && hasRole(p, 'parent')) {
          claims.putIfAbsent(e.key, () => <String>{}).add(p);
        }
      }
    }

    final writes = <String, Map<String, dynamic>>{}; // uid -> fields to update
    final desired = <String, Set<String>>{}; // parent uid -> students it should list
    final conflicts = <String>[];
    var orphans = 0;

    for (final e in users.entries) {
      if (e.value['role'] != 'student') continue;
      final sid = e.key;
      final parents = claims[sid] ?? <String>{};
      final current = e.value['parentUid'];

      if (parents.isEmpty) {
        if (current is String && current.isNotEmpty) {
          writes[sid] = {'parentUid': null, 'parentId': ''};
          orphans++;
        }
        continue;
      }

      if (parents.length > 1) {
        conflicts.add('${nameOf(sid)}: linked to ${parents.map(nameOf).join(' and ')}');
        for (final p in parents) {
          desired.putIfAbsent(p, () => <String>{}).add(sid);
        }
        continue;
      }

      final parent = parents.first;
      desired.putIfAbsent(parent, () => <String>{}).add(sid);

      final parentId = (users[parent]?['customId'] ?? '').toString();
      if (current != parent || (e.value['parentId'] ?? '') != parentId) {
        writes[sid] = {'parentUid': parent, 'parentId': parentId};
      }
    }

    for (final e in users.entries) {
      if (e.value['role'] != 'parent') continue;
      final want = (desired[e.key] ?? <String>{}).toList()..sort();
      final have = _listOf(e.value['childrenUids'])..sort();
      if (want.join(',') != have.join(',')) {
        writes[e.key] = {'childrenUids': want};
      }
    }

    var batch = _db.batch();
    var count = 0;
    for (final w in writes.entries) {
      batch.update(_db.collection('users').doc(w.key), w.value);
      count++;
      if (count == 400) {
        await batch.commit();
        batch = _db.batch();
        count = 0;
      }
    }
    if (count > 0) await batch.commit();

    return RepairReport(
      fixed: writes.length,
      conflicts: conflicts,
      orphans: orphans,
    );
  }

  static List<String> _listOf(dynamic v) =>
      ((v as List?) ?? const []).map((e) => e.toString()).toList();

  static String fullName(Map<String, dynamic>? d) =>
      '${d?['firstName'] ?? ''} ${d?['lastName'] ?? ''}'.trim();
}