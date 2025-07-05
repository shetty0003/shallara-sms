import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class ViewGradesScreen extends StatefulWidget {
  const ViewGradesScreen({super.key});

  @override
  State<ViewGradesScreen> createState() => _ViewGradesScreenState();
}

class _ViewGradesScreenState extends State<ViewGradesScreen> {
  String? selectedStudentId;
  List<Map<String, dynamic>> students = [];

  @override
  void initState() {
    super.initState();
    fetchStudents();
  }

  Future<void> fetchStudents() async {
    final query = await FirebaseFirestore.instance
        .collection('users')
        .where('role', isEqualTo: 'student')
        .get();

    setState(() {
      students = query.docs.map((doc) {
        final data = doc.data();
        data['uid'] = doc.id;
        return data;
      }).toList();
    });
  }

  Stream<QuerySnapshot> getGradesStream() {
    if (selectedStudentId == null) {
      return const Stream.empty();
    }

    return FirebaseFirestore.instance
        .collection('grades')
        .where('studentId', isEqualTo: selectedStudentId)
        .orderBy('timestamp', descending: true)
        .snapshots();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("View Grades"), backgroundColor: Colors.deepPurple),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            DropdownButtonFormField<String>(
              value: selectedStudentId,
              decoration: const InputDecoration(labelText: "Select Student"),
              items: students.map<DropdownMenuItem<String>>((student) {
                return DropdownMenuItem<String>(
                  value: student['uid'],
                  child: Text("${student['firstName']} ${student['lastName']} (${student['customId']})"),
                );
              }).toList(),
              onChanged: (val) => setState(() => selectedStudentId = val),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: selectedStudentId == null
                  ? const Center(child: Text("Select a student to view grades"))
                  : StreamBuilder<QuerySnapshot>(
                stream: getGradesStream(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                    return const Center(child: Text("No grades found"));
                  }

                  final grades = snapshot.data!.docs;

                  return ListView.builder(
                    itemCount: grades.length,
                    itemBuilder: (context, index) {
                      final grade = grades[index];
                      return Card(
                        margin: const EdgeInsets.symmetric(vertical: 6),
                        child: ListTile(
                          title: Text(grade['subject']),
                          subtitle: Text("Grade: ${grade['grade']}"),
                          trailing: Text(
                            grade['timestamp'] != null
                                ? (grade['timestamp'] as Timestamp).toDate().toLocal().toString().split(' ')[0]
                                : '',
                            style: const TextStyle(fontSize: 12),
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
      ),
    );
  }
}
