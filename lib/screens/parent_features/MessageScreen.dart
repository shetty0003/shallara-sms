import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class ParentMessageScreen extends StatefulWidget {
  const ParentMessageScreen({super.key});

  @override
  State<ParentMessageScreen> createState() => _ParentMessageScreenState();
}

class _ParentMessageScreenState extends State<ParentMessageScreen> {
  final _messageController = TextEditingController();
  String? _selectedStaffId;
  List<Map<String, dynamic>> _filteredStaffList = [];

  final user = FirebaseAuth.instance.currentUser;

  @override
  void initState() {
    super.initState();
    fetchRelevantTeachers();
  }

  Future<void> fetchRelevantTeachers() async {
    final studentQuery = await FirebaseFirestore.instance
        .collection('users')
        .where('role', isEqualTo: 'student')
        .where('parentUid', isEqualTo: user!.uid)
        .get();

    final Set<String> studentSubjects = {};
    for (var doc in studentQuery.docs) {
      final subjects = List<String>.from(doc['subjects'] ?? []);
      studentSubjects.addAll(subjects);
    }

    final staffQuery = await FirebaseFirestore.instance
        .collection('users')
        .where('role', isEqualTo: 'staff')
        .get();

    final List<Map<String, dynamic>> relevantStaff = staffQuery.docs
        .where((doc) => studentSubjects.contains(doc['subject']))
        .map((doc) => {
      'uid': doc.id,
      'name':
      "${doc['firstName']} ${doc['lastName']} – ${doc['subject']}",
      'subject': doc['subject'].toString(),
    })
        .toList();

    setState(() {
      _filteredStaffList = relevantStaff;
      if (_filteredStaffList.isNotEmpty) {
        _selectedStaffId = _filteredStaffList.first['uid'];
      }
    });
  }

  Future<void> sendMessage() async {
    if (_messageController.text.trim().isEmpty || _selectedStaffId == null)
      return;

    final parentDoc = await FirebaseFirestore.instance
        .collection('users')
        .doc(user!.uid)
        .get();

    final receiverDoc = await FirebaseFirestore.instance
        .collection('users')
        .doc(_selectedStaffId)
        .get();

    await FirebaseFirestore.instance.collection('messages').add({
      'senderId': user!.uid,
      'senderName': "${parentDoc['firstName']} ${parentDoc['lastName']}",
      'receiverId': _selectedStaffId,
      'receiverName':
      "${receiverDoc['firstName']} ${receiverDoc['lastName']}",
      'senderRole': 'parent',
      'receiverRole': 'staff',
      'content': _messageController.text.trim(),
      'timestamp': FieldValue.serverTimestamp(),
      'participants': [user!.uid, _selectedStaffId],
    });

    _messageController.clear();
  }

  Stream<QuerySnapshot> getMessagesStream() {
    return FirebaseFirestore.instance
        .collection('messages')
        .where('participants', arrayContains: user!.uid)
        .orderBy('timestamp')
        .snapshots();
  }

  @override
  Widget build(BuildContext context) {
    final uid = user!.uid;

    return Scaffold(
      appBar: AppBar(
        title: const Text("Message Teachers"),
        backgroundColor: Colors.teal,
      ),
      body: Column(
        children: [
          if (_filteredStaffList.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(12),
              child: DropdownButtonFormField<String>(
                value: _selectedStaffId,
                decoration: const InputDecoration(labelText: "Select Teacher"),
                items: _filteredStaffList
                    .map((s) => DropdownMenuItem<String>(
                  value: s['uid'],
                  child: Text(s['name'] ?? ''),
                ))
                    .toList(),
                onChanged: (val) => setState(() => _selectedStaffId = val),
              ),
            ),
          const Divider(),
          Expanded(
            child: _selectedStaffId == null
                ? const Center(child: Text("Select a teacher to chat"))
                : StreamBuilder<QuerySnapshot>(
              stream: getMessagesStream(),
              builder: (context, snapshot) {
                if (snapshot.connectionState ==
                    ConnectionState.waiting) {
                  return const Center(
                      child: CircularProgressIndicator());
                }

                final messages = snapshot.data!.docs.where((doc) {
                  final data = doc.data() as Map<String, dynamic>;
                  return (data['senderId'] == uid &&
                      data['receiverId'] == _selectedStaffId) ||
                      (data['senderId'] == _selectedStaffId &&
                          data['receiverId'] == uid);
                }).toList();

                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(10),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final msg = messages[index];
                    final isMe = msg['senderId'] == uid;
                    final timestamp =
                    (msg['timestamp'] as Timestamp?)?.toDate();

                    return Align(
                      alignment: isMe
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: isMe
                              ? Colors.teal[100]
                              : Colors.grey[300],
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Column(
                          crossAxisAlignment: isMe
                              ? CrossAxisAlignment.end
                              : CrossAxisAlignment.start,
                          children: [
                            Text(msg['content'],
                                style: const TextStyle(fontSize: 15)),
                            if (timestamp != null)
                              Text(
                                "${timestamp.hour}:${timestamp.minute.toString().padLeft(2, '0')} • ${timestamp.day}/${timestamp.month}/${timestamp.year}",
                                style: const TextStyle(
                                    fontSize: 10, color: Colors.black54),
                              )
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          if (_selectedStaffId != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _messageController,
                      decoration: const InputDecoration(
                        hintText: "Type your message",
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton(
                    onPressed: sendMessage,
                    style:
                    ElevatedButton.styleFrom(backgroundColor: Colors.teal),
                    child: const Icon(Icons.send),
                  )
                ],
              ),
            )
        ],
      ),
    );
  }

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }
}
