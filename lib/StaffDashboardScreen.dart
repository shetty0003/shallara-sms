import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

// Import your functional screens here

import 'package:shallara/screens/staff_features/StudentListScreen.dart';

import 'package:shallara/screens/staff_features/upload_grades_screen.dart';
import 'package:shallara/screens/staff_features/attendance_screen.dart';
import 'package:shallara/screens/staff_features/message_screen.dart';
import 'package:shallara/screens/staff_features/timetable_screen.dart';
import 'package:shallara/screens/staff_features/complaints_screen.dart';

class StaffDashboardScreen extends StatelessWidget {
  const StaffDashboardScreen({super.key});

  final List<_StaffFeature> features = const [
    _StaffFeature("Student List", Icons.people, Colors.blue),
    _StaffFeature("Upload Grades", Icons.upload_file, Colors.deepPurple),
    _StaffFeature("Attendance", Icons.checklist, Colors.green),
    _StaffFeature("Messages", Icons.chat, Colors.orange),
    _StaffFeature("Timetable", Icons.schedule, Colors.teal),
    _StaffFeature("Complaints", Icons.report_problem, Colors.red),
  ];

  void _logout(BuildContext context) async {
    await FirebaseAuth.instance.signOut();
    Navigator.pushReplacementNamed(context, '/login'); // Make sure '/login' route is defined
  }

  void _navigateToFeature(BuildContext context, String title) {
    Widget screen;
    switch (title) {
      case 'Student List':
        screen = const StudentListScreen();
        break;
      case 'Upload Grades':
        screen = const UploadGradesScreen();
        break;
      case 'Attendance':
        screen = const AttendanceScreen();
        break;
      case 'Messages':
        screen = const TeacherMessageScreen();
        break;
      case 'Timetable':
        screen = const TimetableScreen();
        break;
      case 'Complaints':
        screen = const ComplaintsScreen();
        break;
      default:
        return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFFFAE5),
      appBar: AppBar(
        title: const Text("Staff Dashboard"),
        backgroundColor: Colors.deepPurple,
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () => _logout(context),
            tooltip: 'Logout',
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(12.0),
        child: GridView.count(
          crossAxisCount: 2,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          children: features.map((feature) {
            return GestureDetector(
              onTap: () => _navigateToFeature(context, feature.title),
              child: Card(
                color: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                elevation: 4,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircleAvatar(
                      backgroundColor: feature.color.withOpacity(0.15),
                      radius: 30,
                      child: Icon(feature.icon, color: feature.color, size: 28),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      feature.title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}

class _StaffFeature {
  final String title;
  final IconData icon;
  final Color color;

  const _StaffFeature(this.title, this.icon, this.color);
}
