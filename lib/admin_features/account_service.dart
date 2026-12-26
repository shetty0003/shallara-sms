import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

typedef CreatedAccount = ({String uid, String customId});

class AccountService {
  static final _db = FirebaseFirestore.instance;
  static const _appName = 'accounts';
  static const _prefixes = {'student': 'stu', 'staff': 'sss', 'parent': 'par'};

  // A second Firebase connection. Creating a user through it keeps the
  // admin signed in on the main connection.
  static Future<FirebaseAuth> _secondaryAuth() async {
    FirebaseApp app;
    try {
      app = Firebase.app(_appName);
    } catch (_) {
      app = await Firebase.initializeApp(
        name: _appName,
        options: Firebase.app().options,
      );
    }
    return FirebaseAuth.instanceFor(app: app);
  }

  // Same counter the sign-up screen uses, so IDs never clash.
  static Future<String> _nextCustomId(String role) async {
    final ref = _db.collection('counters').doc(role);
    final next = await _db.runTransaction<int>((tx) async {
      final snap = await tx.get(ref);
      final current = (snap.data()?['count'] as num?)?.toInt() ?? 0;
      final n = current + 1;
      tx.set(ref, {'count': n});
      return n;
    });
    return '${_prefixes[role]}-${next.toString().padLeft(3, '0')}';
  }

  static Future<CreatedAccount> createAccount({
    required String role,
    required String firstName,
    required String lastName,
    required String email,
    required String password,
    String grade = '',
    List<String> subjects = const [],
    String subject = '',
    List<String> grades = const [],
  }) async {
    final auth = await _secondaryAuth();
    final cred = await auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
    final uid = cred.user!.uid;
    await auth.signOut();

    final customId = await _nextCustomId(role);

    final profile = <String, dynamic>{
      'uid': uid,
      'email': email,
      'firstName': firstName,
      'lastName': lastName,
      'role': role,
      'customId': customId,
      'suspended': false,
      'createdAt': FieldValue.serverTimestamp(),
    };

    if (role == 'student') {
      profile['grade'] = grade;
      profile['subjects'] = subjects;
      profile['classId'] = '';
      profile['parentId'] = '';
      profile['parentUid'] = null;
    } else if (role == 'staff') {
      profile['subject'] = subject;
      profile['grades'] = grades;
    } else if (role == 'parent') {
      profile['childrenUids'] = <String>[];
    }

    final batch = _db.batch();
    batch.set(_db.collection('users').doc(uid), profile);
    batch.set(_db.collection('login_ids').doc(customId), {
      'email': email,
      'uid': uid,
    });
    await batch.commit();

    return (uid: uid, customId: customId);
  }

  static Future<void> sendPasswordReset(String email) =>
      FirebaseAuth.instance.sendPasswordResetEmail(email: email.trim());

  static Future<void> setSuspended(String uid, bool suspended) =>
      _db.collection('users').doc(uid).update({
        'suspended': suspended,
        'suspendedAt':
        suspended ? FieldValue.serverTimestamp() : FieldValue.delete(),
      });

  // Deletes the profile and everything that points at it. The login stays
  // in Authentication until it is deleted in the Firebase console.
  static Future<void> removeProfile(String uid) async {
    final userRef = _db.collection('users').doc(uid);
    final snap = await userRef.get();
    final d = snap.data();
    if (d == null) return;

    final role = (d['role'] ?? '').toString();
    final customId = (d['customId'] ?? '').toString();
    final batch = _db.batch();

    if (role == 'student') {
      final parents = await _db
          .collection('users')
          .where('childrenUids', arrayContains: uid)
          .get();
      for (final p in parents.docs) {
        batch.update(p.reference, {
          'childrenUids': FieldValue.arrayRemove([uid]),
        });
      }
    }

    if (role == 'parent') {
      final children = await _db
          .collection('users')
          .where('parentUid', isEqualTo: uid)
          .get();
      for (final c in children.docs) {
        batch.update(c.reference, {'parentUid': null, 'parentId': ''});
      }
    }

    if (role == 'staff') {
      final classes = await _db
          .collection('classes')
          .where('classTeacherUid', isEqualTo: uid)
          .get();
      for (final c in classes.docs) {
        batch.update(c.reference, {
          'classTeacherUid': null,
          'classTeacherName': '',
        });
      }
    }

    if (customId.isNotEmpty) {
      batch.delete(_db.collection('login_ids').doc(customId));
    }
    batch.delete(userRef);

    await batch.commit();
  }
}