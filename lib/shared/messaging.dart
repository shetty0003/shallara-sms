import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

String fullNameOf(Map<String, dynamic>? d) =>
    '${d?['firstName'] ?? ''} ${d?['lastName'] ?? ''}'.trim();

class Msg {
  final String id;
  final String senderId;
  final String senderName;
  final String receiverId;
  final String receiverName;
  final String content;
  final DateTime? sentAt;
  final bool read;

  const Msg({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.receiverId,
    required this.receiverName,
    required this.content,
    required this.sentAt,
    this.read = false,
  });

  factory Msg.fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data();
    final ts = d['timestamp'];
    return Msg(
      id: doc.id,
      senderId: (d['senderId'] ?? '').toString(),
      senderName: (d['senderName'] ?? '').toString(),
      receiverId: (d['receiverId'] ?? '').toString(),
      receiverName: (d['receiverName'] ?? '').toString(),
      content: (d['content'] ?? '').toString(),
      sentAt: ts is Timestamp ? ts.toDate() : null,
      read: d['read'] == true,
    );
  }

  String otherId(String me) => senderId == me ? receiverId : senderId;
  String otherName(String me) => senderId == me ? receiverName : senderName;
}

class Conversation {
  final String otherId;
  final String otherName;
  final String lastText;
  final DateTime? lastAt;
  final int unreadCount;

  const Conversation(this.otherId, this.otherName, this.lastText, this.lastAt, {this.unreadCount = 0});
}

class Messaging {
  static final _db = FirebaseFirestore.instance;

  static String get me => FirebaseAuth.instance.currentUser?.uid ?? '';

  // Every message this user is part of, newest first.
  static Stream<List<Msg>> mine() => _db
      .collection('messages')
      .where('participants', arrayContains: me)
      .orderBy('timestamp', descending: true)
      .limit(300)
      .snapshots()
      .map((s) => s.docs.map(Msg.fromDoc).toList());

  // One row per person, newest message first.
  static List<Conversation> conversations(List<Msg> msgs) {
    final results = <String, Conversation>{};
    final unreads = <String, int>{};

    for (final m in msgs) {
      final other = m.otherId(me);
      if (!m.read && m.receiverId == me) {
        unreads[other] = (unreads[other] ?? 0) + 1;
      }

      results.putIfAbsent(
        other,
        () => Conversation(
          other,
          m.otherName(me),
          m.content,
          m.sentAt,
        ),
      );
    }

    // Attach unread counts
    return results.entries.map((e) {
      final c = e.value;
      return Conversation(
        c.otherId,
        c.otherName,
        c.lastText,
        c.lastAt,
        unreadCount: unreads[c.otherId] ?? 0,
      );
    }).toList();
  }

  // Messages with one person, newest first.
  static List<Msg> between(List<Msg> msgs, String otherId) =>
      msgs.where((m) => m.otherId(me) == otherId).toList();

  static Future<void> markAsRead(String otherId) async {
    final uid = me;
    if (uid.isEmpty) return;

    final batch = _db.batch();
    final snap = await _db
        .collection('messages')
        .where('senderId', isEqualTo: otherId)
        .where('receiverId', isEqualTo: uid)
        .where('read', isEqualTo: false)
        .get();

    for (final doc in snap.docs) {
      batch.update(doc.reference, {'read': true});
    }
    await batch.commit();
  }

  static Future<void> send({
    required String otherUid,
    required String otherName,
    required String otherRole,
    required String content,
  }) async {
    final uid = me;
    if (uid.isEmpty) throw StateError('You are not signed in.');

    final text = content.trim();
    if (text.isEmpty) throw StateError('Type a message first.');
    if (text.length > 1000) throw StateError('Keep messages under 1000 characters.');

    final meDoc = await _db.collection('users').doc(uid).get();
    final myRole = (meDoc.data()?['role'] ?? '').toString();
    final myName = fullNameOf(meDoc.data());

    await _db.collection('messages').add({
      'senderId': uid,
      'senderName': myName.isEmpty ? 'User' : myName,
      'senderRole': myRole,
      'receiverId': otherUid,
      'receiverName': otherName,
      'receiverRole': otherRole,
      'content': text,
      'participants': [uid, otherUid],
      'timestamp': FieldValue.serverTimestamp(),
      'read': false,
    });
  }
}