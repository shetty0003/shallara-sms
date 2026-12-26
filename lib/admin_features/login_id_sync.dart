import 'package:cloud_firestore/cloud_firestore.dart';

class LoginIdSync {
  static final _db = FirebaseFirestore.instance;
  static final _idPattern = RegExp(r'^(adm|par|stu|sss)-\d+$');

  // Copies customId, email and UID from every user document into login_ids.
  // Admin only. Safe to run again after adding users.
  // Returns the number of IDs written.
  static Future<int> run() async {
    final users = await _db.collection('users').get();

    var batch = _db.batch();
    var pending = 0;
    var written = 0;

    for (final doc in users.docs) {
      final data = doc.data();
      final id = (data['customId'] ?? '').toString().trim().toLowerCase();
      final email = (data['email'] ?? '').toString().trim();

      if (!_idPattern.hasMatch(id) || !email.contains('@')) continue;

      batch.set(_db.collection('login_ids').doc(id), {
        'email': email,
        'uid': doc.id,
      });
      pending++;
      written++;

      // Firestore allows up to 500 writes per batch.
      if (pending == 400) {
        await batch.commit();
        batch = _db.batch();
        pending = 0;
      }
    }

    if (pending > 0) await batch.commit();
    return written;
  }
}