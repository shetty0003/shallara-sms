import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';

class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key});

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  DateTime selectedDate = DateTime.now();
  List<Map<String, dynamic>> students = [];
  Map<String, String> attendanceStatus = {};
  String? teacherSubject;
  List<String> teacherGrades = [];
  bool isLoading = true;
  bool isSubmitting = false;

  @override
  void initState() {
    super.initState();
    loadTeacherData();
  }

  Future<void> loadTeacherData() async {
    setState(() {
      isLoading = true;
    });

    try {
      final uid = FirebaseAuth.instance.currentUser!.uid;
      final doc = await FirebaseFirestore.instance.collection('users').doc(uid).get();
      final data = doc.data();

      if (data != null) {
        teacherSubject = data['subject'];
        teacherGrades = List<String>.from(data['grades'] ?? []);
      }

      await fetchStudents();
    } catch (e) {
      debugPrint('Error loading teacher data: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load teacher data. Please try again.')),
      );
    }

    setState(() {
      isLoading = false;
    });
  }

  Future<void> fetchStudents() async {
    try {
      final query = await FirebaseFirestore.instance
          .collection('users')
          .where('role', isEqualTo: 'student')
          .where('grade', whereIn: teacherGrades)
          .get();

      setState(() {
        students = query.docs.map((doc) {
          final data = doc.data();
          data['uid'] = doc.id;
          return data;
        }).toList();

        for (var student in students) {
          attendanceStatus[student['uid']] = 'present';
        }
      });
    } catch (e) {
      debugPrint('Error fetching students: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to fetch students. Please try again.')),
      );
    }
  }

  Future<bool> attendanceExists(String studentId, String dateStr) async {
    final snapshot = await FirebaseFirestore.instance
        .collection('attendance')
        .where('studentId', isEqualTo: studentId)
        .where('date', isEqualTo: dateStr)
        .limit(1)
        .get();

    return snapshot.docs.isNotEmpty;
  }

  Future<void> submitAttendance() async {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final dateStr = DateFormat('yyyy-MM-dd').format(selectedDate);

    // Confirmation dialog
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Submit Attendance?'),
        content: Text('Are you sure you want to submit attendance for $dateStr?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Submit')),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() {
      isSubmitting = true;
    });

    try {
      for (var student in students) {
        final studentId = student['uid'];
        final alreadyExists = await attendanceExists(studentId, dateStr);

        if (!alreadyExists) {
          await FirebaseFirestore.instance.collection('attendance').add({
            'studentId': studentId,
            'studentName': "${student['firstName']} ${student['lastName']}",
            'date': dateStr,
            'status': attendanceStatus[studentId],
            'subject': teacherSubject,
            'teacherId': uid,
            'timestamp': FieldValue.serverTimestamp(),
          });
        }
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Attendance submitted successfully.')),
      );
    } catch (e) {
      debugPrint('Error submitting attendance: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to submit attendance. Please try again.')),
      );
    } finally {
      setState(() {
        isSubmitting = false;
      });
    }
  }

  void showAttendanceHistory() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: selectedDate,
      firstDate: DateTime(2023),
      lastDate: DateTime.now(),
    );

    if (selected != null) {
      final dateStr = DateFormat('yyyy-MM-dd').format(selected);
      try {
        final snapshot = await FirebaseFirestore.instance
            .collection('attendance')
            .where('date', isEqualTo: dateStr)
            .where('subject', isEqualTo: teacherSubject)
            .get();

        if (snapshot.docs.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('No attendance data found for $dateStr')),
          );
          return;
        }

        showDialog(
          context: context,
          builder: (_) => AlertDialog(
            title: Text("Attendance on $dateStr"),
            content: SizedBox(
              width: double.maxFinite,
              child: ListView(
                shrinkWrap: true,
                children: snapshot.docs.map((doc) {
                  return ListTile(
                    title: Text(doc['studentName']),
                    subtitle: Text(doc['status']),
                  );
                }).toList(),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text("Close")),
            ],
          ),
        );
      } catch (e) {
        debugPrint('Error fetching attendance history: $e');
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to load attendance history.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Mark Attendance"),
        backgroundColor: Colors.teal,
        actions: [
          IconButton(
            icon: const Icon(Icons.history),
            tooltip: "View Attendance History",
            onPressed: showAttendanceHistory,
          )
        ],
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
        children: [
          ListTile(
            title: Text("Date: ${DateFormat('EEE, MMM d, yyyy').format(selectedDate)}"),
            trailing: IconButton(
              icon: const Icon(Icons.calendar_today),
              onPressed: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: selectedDate,
                  firstDate: DateTime(2023),
                  lastDate: DateTime.now(),
                );
                if (picked != null) {
                  setState(() => selectedDate = picked);
                }
              },
            ),
          ),
          const Divider(),
          Expanded(
            child: ListView.builder(
              itemCount: students.length,
              itemBuilder: (context, index) {
                final student = students[index];
                final uid = student['uid'];
                return ListTile(
                  title: Text("${student['firstName']} ${student['lastName']}"),
                  subtitle: Text(student['customId']),
                  trailing: DropdownButton<String>(
                    value: attendanceStatus[uid],
                    items: const [
                      DropdownMenuItem(value: 'present', child: Text("Present")),
                      DropdownMenuItem(value: 'absent', child: Text("Absent")),
                      DropdownMenuItem(value: 'late', child: Text("Late")),
                    ],
                    onChanged: (val) => setState(() => attendanceStatus[uid] = val!),
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: ElevatedButton.icon(
              onPressed: isSubmitting ? null : submitAttendance,
              icon: isSubmitting
                  ? const SizedBox(
                height: 20,
                width: 20,
                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
              )
                  : const Icon(Icons.check_circle),
              label: Text(isSubmitting ? "Submitting..." : "Submit Attendance"),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.teal,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
