import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shallara/login_screen.dart';
import 'package:shallara/event_screen.dart';
import 'package:shallara/screens/staff_features/StudentListScreen.dart';
import 'package:shallara/screens/staff_features/upload_grades_screen.dart';
import 'package:shallara/screens/staff_features/message_screen.dart';
import 'package:shallara/screens/staff_features/my_class_screen.dart';
import 'package:shallara/shared/banner_carousel.dart';
import 'package:shallara/shared/my_complaints_screen.dart';
import 'package:shallara/shared/timetable_view.dart';
import 'package:shallara/shared/push_service.dart';
import 'package:shallara/screens/staff_features/result_entry_screen.dart';

enum _StaffAction {
  myClass,
  students,
  uploadGrades,
  messages,
  timetable,
  complaints,
  events,
}

class _StaffFeature {
  final String title;
  final IconData icon;
  final Color color;
  final _StaffAction action;

  const _StaffFeature(this.title, this.icon, this.color, this.action);
}

// Shown only to staff who are the class teacher of at least one class.
const _myClassFeature = _StaffFeature(
  'My Class',
  Icons.class_outlined,
  Colors.teal,
  _StaffAction.myClass,
);

const _features = <_StaffFeature>[
  _StaffFeature('Student List', Icons.people, Colors.blue, _StaffAction.students),
  _StaffFeature('Enter Results', Icons.edit_note, Colors.deepPurple, _StaffAction.uploadGrades),
  _StaffFeature('Messages', Icons.chat, Colors.orange, _StaffAction.messages),
  _StaffFeature('Timetable', Icons.schedule, Colors.teal, _StaffAction.timetable),
  _StaffFeature('Complaints', Icons.report_problem, Colors.red, _StaffAction.complaints),
  _StaffFeature('Events', Icons.event_available, Colors.deepPurple, _StaffAction.events),
];

Widget _pageFor(_StaffAction action, List<ClassRef> myClasses) => switch (action) {
  _StaffAction.myClass => MyClassScreen(classes: myClasses),
  _StaffAction.students => const StudentListScreen(),
  _StaffAction.uploadGrades => const ResultEntryScreen(),
  _StaffAction.messages => const TeacherMessageScreen(),
  _StaffAction.timetable => Scaffold(
    appBar: AppBar(
      title: const Text('My Timetable'),
      backgroundColor: Colors.teal,
      foregroundColor: Colors.white,
    ),
    body: const TimetableView(),
  ),
  _StaffAction.complaints => const MyComplaintsScreen(),
  _StaffAction.events => const EventScreen(),
};

class StaffDashboardScreen extends StatefulWidget {
  const StaffDashboardScreen({super.key});

  @override
  State<StaffDashboardScreen> createState() => _StaffDashboardScreenState();
}

class _StaffDashboardScreenState extends State<StaffDashboardScreen> {
  List<ClassRef> _myClasses = [];

  @override
  void initState() {
    super.initState();
    _loadMyClasses();
  }

  Future<void> _loadMyClasses() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      final list = await loadClassesTaughtBy(uid);
      if (!mounted) return;
      setState(() => _myClasses = list);
    } catch (_) {
      // If the lookup fails, the My Class card stays hidden.
    }
  }

  Future<void> _logout() async {
    await PushService.clearToken();
    await FirebaseAuth.instance.signOut();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
          (route) => false,
    );
  }

  void _open(_StaffAction action) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => _pageFor(action, _myClasses)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cards = [
      if (_myClasses.isNotEmpty) _myClassFeature,
      ..._features,
    ];

    return Scaffold(
      backgroundColor: const Color(0xFFFFFAE5),
      appBar: AppBar(
        title: const Text('Staff Dashboard'),
        backgroundColor: Colors.deepPurple,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Logout',
            onPressed: _logout,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          const BannerCarousel(role: 'staff'),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (final f in cards)
                Card(
                  color: Colors.white,
                  elevation: 4,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => _open(f.action),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CircleAvatar(
                          backgroundColor: f.color.withOpacity(0.15),
                          radius: 30,
                          child: Icon(f.icon, color: f.color, size: 28),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          f.title,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
