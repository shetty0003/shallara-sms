import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class ComplaintsScreen extends StatefulWidget {
  const ComplaintsScreen({super.key});

  @override
  State<ComplaintsScreen> createState() => _ComplaintsScreenState();
}

class _ComplaintsScreenState extends State<ComplaintsScreen> {
  final TextEditingController _complaintController = TextEditingController();
  final currentUser = FirebaseAuth.instance.currentUser;
  String? role;

  @override
  void initState() {
    super.initState();
    fetchUserRole();
  }

  Future<void> fetchUserRole() async {
    final doc = await FirebaseFirestore.instance.collection('users').doc(currentUser!.uid).get();
    setState(() {
      role = doc['role'];
    });
  }

  Future<void> submitComplaint() async {
    if (_complaintController.text.trim().isEmpty) return;

    await FirebaseFirestore.instance.collection('complaints').add({
      'userId': currentUser!.uid,
      'content': _complaintController.text.trim(),
      'timestamp': FieldValue.serverTimestamp(),
      'status': 'pending',
      'reply': '',
    });

    _complaintController.clear();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("Complaint submitted")),
    );
  }

  Future<void> submitReply(String complaintId) async {
    TextEditingController replyController = TextEditingController();
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("Reply to Complaint"),
        content: TextField(
          controller: replyController,
          decoration: const InputDecoration(labelText: "Type your reply"),
          maxLines: 3,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("Cancel")),
          ElevatedButton(
            onPressed: () async {
              if (replyController.text.trim().isNotEmpty) {
                await FirebaseFirestore.instance.collection('complaints').doc(complaintId).update({
                  'reply': replyController.text.trim(),
                  'status': 'replied',
                });
              }
              Navigator.pop(context);
            },
            child: const Text("Send Reply"),
          ),
        ],
      ),
    );
  }

  Stream<QuerySnapshot> getComplaintsStream() {
    final ref = FirebaseFirestore.instance.collection('complaints');
    if (role == 'staff') {
      return ref.orderBy('timestamp', descending: true).snapshots();
    }
    return ref.where('userId', isEqualTo: currentUser!.uid).orderBy('timestamp', descending: true).snapshots();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Complaints"), backgroundColor: Colors.redAccent),
      body: role == null
          ? const Center(child: CircularProgressIndicator())
          : Column(
        children: [
          if (role != 'staff') ...[
            Padding(
              padding: const EdgeInsets.all(12.0),
              child: TextField(
                controller: _complaintController,
                decoration: const InputDecoration(
                  labelText: "Enter your complaint",
                  border: OutlineInputBorder(),
                ),
                maxLines: 3,
              ),
            ),
            ElevatedButton.icon(
              onPressed: submitComplaint,
              icon: const Icon(Icons.send),
              label: const Text("Submit Complaint"),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            ),
            const Divider(),
          ],
          const SizedBox(height: 10),
          const Text("Submitted Complaints", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 10),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: getComplaintsStream(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
                final complaints = snapshot.data!.docs;
                if (complaints.isEmpty) return const Center(child: Text("No complaints found."));

                return ListView.builder(
                  itemCount: complaints.length,
                  itemBuilder: (context, index) {
                    final data = complaints[index];
                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      child: Padding(
                        padding: const EdgeInsets.all(12.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(data['content'], style: const TextStyle(fontSize: 16)),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text("Status: ${data['status']}",
                                    style: const TextStyle(fontStyle: FontStyle.italic)),
                                Text(
                                  (data['timestamp'] as Timestamp)
                                      .toDate()
                                      .toLocal()
                                      .toString()
                                      .split(' ')[0],
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ],
                            ),
                            if (data['reply'] != null && data['reply'].toString().isNotEmpty) ...[
                              const Divider(height: 20),
                              const Text("Reply:", style: TextStyle(fontWeight: FontWeight.bold)),
                              Text(data['reply']),
                            ],
                            if (role == 'staff') ...[
                              const SizedBox(height: 10),
                              Align(
                                alignment: Alignment.centerRight,
                                child: ElevatedButton.icon(
                                  icon: const Icon(Icons.reply),
                                  label: const Text("Reply"),
                                  onPressed: () => submitReply(data.id),
                                  style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
                                ),
                              ),
                            ]
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _complaintController.dispose();
    super.dispose();
  }
}
