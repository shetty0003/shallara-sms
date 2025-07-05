import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class ChildInfoScreen extends StatefulWidget {
  const ChildInfoScreen({super.key});

  @override
  State<ChildInfoScreen> createState() => _ChildInfoScreenState();
}

class _ChildInfoScreenState extends State<ChildInfoScreen> {
  List<Map<String, dynamic>> children = [];
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    fetchChildren();
  }

  Future<void> fetchChildren() async {
    try {
      final uid = FirebaseAuth.instance.currentUser!.uid;
      final parentDoc = await FirebaseFirestore.instance.collection('users').doc(uid).get();

      if (!parentDoc.exists || parentDoc.data() == null || !parentDoc.data()!.containsKey('childrenUids')) {
        setState(() {
          children = [];
          isLoading = false;
        });
        return;
      }

      final List<dynamic> childrenUids = parentDoc.data()!['childrenUids'];

      if (childrenUids.isEmpty) {
        setState(() {
          children = [];
          isLoading = false;
        });
        return;
      }

      final querySnapshot = await FirebaseFirestore.instance
          .collection('users')
          .where(FieldPath.documentId, whereIn: childrenUids)
          .get();

      setState(() {
        children = querySnapshot.docs.map((doc) => doc.data()).toList();
        isLoading = false;
      });
    } catch (e) {
      setState(() {
        isLoading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error fetching children: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("My Children"), backgroundColor: Colors.teal),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : children.isEmpty
          ? const Center(child: Text("No children linked yet."))
          : ListView.builder(
        itemCount: children.length,
        itemBuilder: (context, index) {
          final child = children[index];
          return Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.person)),
              title: Text("${child['firstName']} ${child['lastName']}"),
              subtitle: Text("ID: ${child['customId']} | Grade: ${child['grade'] ?? 'N/A'}"),
            ),
          );
        },
      ),
    );
  }
}
