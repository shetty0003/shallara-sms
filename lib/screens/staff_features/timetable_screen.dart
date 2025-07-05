import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class TimetableScreen extends StatefulWidget {
  const TimetableScreen({super.key});

  @override
  State<TimetableScreen> createState() => _TimetableScreenState();
}

class _TimetableScreenState extends State<TimetableScreen> {
  List<Map<String, dynamic>> timetable = [];
  String? userGrade;
  String? userRole;
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    loadUserInfo();
  }

  Future<void> loadUserInfo() async {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final userDoc = await FirebaseFirestore.instance.collection('users').doc(uid).get();
    final data = userDoc.data();
    if (data == null) return;

    userGrade = data['grade'];
    userRole = data['role'];

    fetchTimetable();
  }

  Future<void> fetchTimetable() async {
    if (userGrade == null) return;

    final query = await FirebaseFirestore.instance
        .collection('timetable')
        .where('grade', isEqualTo: userGrade)
        .orderBy('day')
        .orderBy('time')
        .get();

    setState(() {
      timetable = query.docs.map((doc) => doc.data()).toList();
      isLoading = false;
    });
  }

  Widget buildTimetableCard(Map<String, dynamic> item) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
      child: ListTile(
        title: Text("${item['subject']}"),
        subtitle: Text("${item['day']} - ${item['time']}"),
        trailing: Text("Room: ${item['room'] ?? 'N/A'}"),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Class Timetable"),
        backgroundColor: Colors.teal,
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : timetable.isEmpty
          ? const Center(child: Text("No timetable found for your grade."))
          : ListView.builder(
        itemCount: timetable.length,
        itemBuilder: (context, index) {
          return buildTimetableCard(timetable[index]);
        },
      ),
    );
  }
}
