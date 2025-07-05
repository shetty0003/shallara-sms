// TEACHER MESSAGE SCREEN
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class TeacherMessageScreen extends StatefulWidget {
  const TeacherMessageScreen({super.key});

  @override
  State<TeacherMessageScreen> createState() => _TeacherMessageScreenState();
}

class _TeacherMessageScreenState extends State<TeacherMessageScreen> {
  final currentUser = FirebaseAuth.instance.currentUser;
  final TextEditingController messageController = TextEditingController();

  String? selectedStudentId;
  String? selectedRecipientId;
  String? selectedRecipientType;
  List<Map<String, dynamic>> students = [];

  @override
  void initState() {
    super.initState();
    fetchStudents();
  }

  Future<void> fetchStudents() async {
    final teacherDoc = await FirebaseFirestore.instance.collection('users').doc(currentUser!.uid).get();
    final teacherSubject = teacherDoc['subject'];

    final query = await FirebaseFirestore.instance
        .collection('users')
        .where('role', isEqualTo: 'student')
        .get();

    setState(() {
      students = query.docs.where((doc) {
        final subjects = List<String>.from(doc['subjects'] ?? []);
        return subjects.contains(teacherSubject);
      }).map((doc) {
        final data = doc.data();
        data['uid'] = doc.id;
        return data;
      }).toList();
    });
  }

  void setRecipient(String studentId, String type) async {
    final studentDoc = await FirebaseFirestore.instance.collection('users').doc(studentId).get();
    setState(() {
      selectedRecipientId = type == 'student' ? studentId : studentDoc['parentUid'];
      selectedRecipientType = type;
    });
  }

  Future<void> sendMessage() async {
    final content = messageController.text.trim();
    if (content.isEmpty || selectedRecipientId == null) return;

    final teacherDoc = await FirebaseFirestore.instance.collection('users').doc(currentUser!.uid).get();
    final teacherName = "${teacherDoc['firstName']} ${teacherDoc['lastName']}";

    await FirebaseFirestore.instance.collection('messages').add({
      'senderId': currentUser!.uid,
      'senderName': teacherName,
      'senderRole': 'staff',
      'receiverId': selectedRecipientId,
      'receiverType': selectedRecipientType,
      'content': content,
      'timestamp': FieldValue.serverTimestamp(),
      'participants': [currentUser!.uid, selectedRecipientId],
    });

    messageController.clear();
  }

  Stream<QuerySnapshot> getMessagesStream() {
    if (selectedRecipientId == null) return const Stream.empty();
    return FirebaseFirestore.instance
        .collection('messages')
        .where('participants', arrayContains: currentUser!.uid)
        .orderBy('timestamp')
        .snapshots();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Message Students & Parents"), backgroundColor: Colors.orange),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                DropdownButtonFormField<String>(
                  value: selectedStudentId,
                  decoration: const InputDecoration(labelText: "Select Student"),
                  items: students.map((student) {
                    return DropdownMenuItem<String>(
                      value: student['uid'],
                      child: Text("${student['firstName']} ${student['lastName']}"),
                    );
                  }).toList(),
                  onChanged: (val) => setState(() => selectedStudentId = val),
                ),
                if (selectedStudentId != null)
                  DropdownButtonFormField<String>(
                    decoration: const InputDecoration(labelText: "Send To"),
                    items: const [
                      DropdownMenuItem(value: 'student', child: Text("Student")),
                      DropdownMenuItem(value: 'parent', child: Text("Parent")),
                    ],
                    onChanged: (val) {
                      if (val != null) setRecipient(selectedStudentId!, val);
                    },
                  ),
              ],
            ),
          ),
          const Divider(),
          Expanded(
            child: selectedRecipientId == null
                ? const Center(child: Text("Select a recipient to chat"))
                : StreamBuilder<QuerySnapshot>(
              stream: getMessagesStream(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) return const CircularProgressIndicator();

                final messages = snapshot.data!.docs.where((doc) {
                  final data = doc.data() as Map<String, dynamic>;
                  return (data['senderId'] == currentUser!.uid && data['receiverId'] == selectedRecipientId) ||
                      (data['senderId'] == selectedRecipientId && data['receiverId'] == currentUser!.uid);
                }).toList();

                return ListView.builder(
                  padding: const EdgeInsets.all(10),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final msg = messages[index];
                    final isMe = msg['senderId'] == currentUser!.uid;
                    final timestamp = (msg['timestamp'] as Timestamp?)?.toDate();

                    return Align(
                      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: isMe ? Colors.orange[200] : Colors.grey[300],
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(msg['content'], style: const TextStyle(fontSize: 15)),
                            if (timestamp != null)
                              Text(
                                "${timestamp.hour}:${timestamp.minute.toString().padLeft(2, '0')}  ${timestamp.day}/${timestamp.month}/${timestamp.year}",
                                style: const TextStyle(fontSize: 10, color: Colors.black54),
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
          if (selectedRecipientId != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: messageController,
                      decoration: const InputDecoration(
                        hintText: "Type a message...",
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton(
                    onPressed: sendMessage,
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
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
    messageController.dispose();
    super.dispose();
  }
}
