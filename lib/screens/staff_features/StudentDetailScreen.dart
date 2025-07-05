import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class StudentDetailScreen extends StatefulWidget {
  final Map<String, dynamic> student;

  const StudentDetailScreen({super.key, required this.student});

  @override
  State<StudentDetailScreen> createState() => _StudentDetailScreenState();
}

class _StudentDetailScreenState extends State<StudentDetailScreen> {
  Map<String, dynamic>? parentData;

  @override
  void initState() {
    super.initState();
    fetchParentData();
  }

  Future<void> fetchParentData() async {
    final parentId = widget.student['parentId']; // ✅ Confirmed you use 'parentId'
    if (parentId != null && parentId.toString().isNotEmpty) {
      final doc = await FirebaseFirestore.instance.collection('users').doc(parentId).get();
      if (doc.exists) {
        setState(() {
          parentData = doc.data();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final student = widget.student;
    return Scaffold(
      appBar: AppBar(
        title: const Text("Student Info"),
        backgroundColor: Colors.deepPurple,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text("👤 Student Details", style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              Text("Name: ${student['firstName'] ?? ''} ${student['lastName'] ?? ''}"),
              Text("Grade: ${student['grade'] ?? 'N/A'}"),
              Text("Email: ${student['email'] ?? 'N/A'}"),
              Text("Phone: ${student['phone'] ?? 'N/A'}"),
              Text("Student ID: ${student['customId'] ?? '---'}"),
              const Divider(height: 30, thickness: 1.2),
              Text("👪 Parent Info", style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              if (parentData != null) ...[
                Text("Name: ${parentData!['firstName']} ${parentData!['lastName']}"),
                Text("Phone: ${parentData!['phone'] ?? 'N/A'}"),
                Text("Email: ${parentData!['email'] ?? 'N/A'}"),
                Text("Parent ID: ${parentData!['customId'] ?? '---'}"),
              ] else
                const Text("No parent linked or parent information not found."),
            ],
          ),
        ),
      ),
    );
  }
}

