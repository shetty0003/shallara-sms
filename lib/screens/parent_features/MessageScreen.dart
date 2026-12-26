import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class _Teacher {
  final String uid;
  final String name;
  final String subject;
  final bool isClassTeacher;

  const _Teacher({
    required this.uid,
    required this.name,
    required this.subject,
    this.isClassTeacher = false,
  });
}

class ParentMessageScreen extends StatefulWidget {
  const ParentMessageScreen({super.key});

  @override
  State<ParentMessageScreen> createState() => _ParentMessageScreenState();
}

class _ParentMessageScreenState extends State<ParentMessageScreen> {
  final _db = FirebaseFirestore.instance;
  final _messageController = TextEditingController();
  final String? _uid = FirebaseAuth.instance.currentUser?.uid;

  List<_Teacher> _teachers = [];
  String? _selectedTeacherId;
  bool _isLoading = true;
  bool _isSending = false;
  String? _error;

  // Created once so rebuilds don't re-subscribe to Firestore.
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _messages = _db
      .collection('messages')
      .where('participants', arrayContains: _uid ?? '')
      .orderBy('timestamp', descending: true)
      .snapshots();

  @override
  void initState() {
    super.initState();
    _loadTeachers();
  }

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  static String _nameOf(Map<String, dynamic>? data) =>
      '${data?['firstName'] ?? ''} ${data?['lastName'] ?? ''}'.trim();

  // Teachers shown to a parent:
  //  - subject teachers whose subject is one of a child's subjects AND
  //    who teach that child's grade
  //  - the class teacher of each child's class
  Future<void> _loadTeachers() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      if (_uid == null) throw StateError('Not signed in.');

      final parentDoc = await _db.collection('users').doc(_uid).get();
      final childIds = List<String>.from(parentDoc.data()?['childrenUids'] ?? const []);

      final childDocs = await Future.wait(
        childIds.map((id) => _db.collection('users').doc(id).get()),
      );
      final children = childDocs
          .where((d) => d.exists && d.data() != null)
          .map((d) => d.data()!)
          .toList();

      // subject -> grades of the children who take that subject
      final subjectGrades = <String, Set<String>>{};
      final classIds = <String>{};

      for (final c in children) {
        final grade = (c['grade'] ?? '').toString();
        final subjects = (c['subjects'] as List?) ?? const [];
        for (final s in subjects) {
          subjectGrades.putIfAbsent(s.toString(), () => <String>{}).add(grade);
        }
        final classId = (c['classId'] ?? '').toString();
        if (classId.isNotEmpty) classIds.add(classId);
      }

      // Class teachers of the children's classes.
      final classDocs = await Future.wait(
        classIds.map((id) => _db.collection('classes').doc(id).get()),
      );
      final classTeacherUids = <String>{};
      for (final d in classDocs) {
        final uid = d.data()?['classTeacherUid'];
        if (d.exists && uid is String && uid.isNotEmpty) classTeacherUids.add(uid);
      }

      final staffSnap = await _db
          .collection('users')
          .where('role', isEqualTo: 'staff')
          .get();

      final teachers = <_Teacher>[];
      for (final doc in staffSnap.docs) {
        final d = doc.data();
        final subject = (d['subject'] ?? '').toString();
        final grades =
        ((d['grades'] as List?) ?? const []).map((g) => g.toString()).toSet();

        final teachesChild = subjectGrades[subject]?.any(grades.contains) ?? false;
        final isClassTeacher = classTeacherUids.contains(doc.id);

        if (!teachesChild && !isClassTeacher) continue;

        final name = _nameOf(d);
        teachers.add(_Teacher(
          uid: doc.id,
          name: name.isEmpty ? 'Teacher' : name,
          subject: subject,
          isClassTeacher: isClassTeacher,
        ));
      }

      teachers.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

      if (!mounted) return;
      setState(() {
        _teachers = teachers;
        _selectedTeacherId = teachers.isEmpty ? null : teachers.first.uid;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load teachers. Check your connection and try again.';
        _isLoading = false;
      });
    }
  }

  Future<void> _send() async {
    final text = _messageController.text.trim();
    final teacherId = _selectedTeacherId;
    if (text.isEmpty || teacherId == null || _uid == null || _isSending) return;

    setState(() => _isSending = true);
    try {
      final parent = await _db.collection('users').doc(_uid).get();
      final teacher = _teachers.firstWhere((t) => t.uid == teacherId);

      await _db.collection('messages').add({
        'senderId': _uid,
        'senderName': _nameOf(parent.data()),
        'receiverId': teacherId,
        'receiverName': teacher.name,
        'senderRole': 'parent',
        'receiverRole': 'staff',
        'content': text,
        'timestamp': FieldValue.serverTimestamp(),
        'participants': [_uid, teacherId],
      });

      _messageController.clear();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Message not sent. Try again.')),
      );
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Widget _buildMessages(String teacherId) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _messages,
      builder: (context, snap) {
        if (snap.hasError) {
          return const Center(child: Text('Could not load messages.'));
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final messages = snap.data!.docs
            .map((d) => d.data())
            .where((m) =>
        (m['senderId'] == _uid && m['receiverId'] == teacherId) ||
            (m['senderId'] == teacherId && m['receiverId'] == _uid))
            .toList();

        if (messages.isEmpty) {
          return const Center(child: Text('No messages yet.'));
        }

        return ListView.builder(
          reverse: true,
          padding: const EdgeInsets.all(10),
          itemCount: messages.length,
          itemBuilder: (context, index) {
            final msg = messages[index];
            final isMe = msg['senderId'] == _uid;
            final time = (msg['timestamp'] as Timestamp?)?.toDate();

            return Align(
              alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                margin: const EdgeInsets.symmetric(vertical: 4),
                padding: const EdgeInsets.all(10),
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.of(context).size.width * 0.75,
                ),
                decoration: BoxDecoration(
                  color: isMe ? Colors.teal[100] : Colors.grey[300],
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment:
                  isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                  children: [
                    Text(
                      (msg['content'] ?? '').toString(),
                      style: const TextStyle(fontSize: 15),
                    ),
                    if (time != null)
                      Text(
                        '${time.hour}:${time.minute.toString().padLeft(2, '0')}'
                            '  •  ${time.day}/${time.month}/${time.year}',
                        style: const TextStyle(fontSize: 10, color: Colors.black54),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, size: 48, color: Colors.grey),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _loadTeachers,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (_teachers.isEmpty || _selectedTeacherId == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            "No teachers found for your children's subjects or classes yet.",
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    final teacherId = _selectedTeacherId!;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: DropdownButtonFormField<String>(
            initialValue: teacherId,
            decoration: const InputDecoration(
              labelText: 'Select teacher',
              border: OutlineInputBorder(),
            ),
            items: _teachers
                .map((t) => DropdownMenuItem<String>(
              value: t.uid,
              child: Text(
                t.isClassTeacher
                    ? '${t.name} – Class teacher'
                    : '${t.name} – ${t.subject}',
              ),
            ))
                .toList(),
            onChanged: (val) => setState(() => _selectedTeacherId = val),
          ),
        ),
        const Divider(height: 1),
        Expanded(child: _buildMessages(teacherId)),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _messageController,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  decoration: const InputDecoration(
                    hintText: 'Type your message',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              ElevatedButton(
                onPressed: _isSending ? null : _send,
                style: ElevatedButton.styleFrom(backgroundColor: Colors.teal),
                child: _isSending
                    ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
                    : const Icon(Icons.send, color: Colors.white),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Message Teachers'),
        backgroundColor: Colors.teal,
      ),
      body: _buildBody(),
    );
  }
}