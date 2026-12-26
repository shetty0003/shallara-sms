import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shallara/firebase_options.dart';

// Screens
import 'package:shallara/login_screen.dart';
import 'package:shallara/parents_dashboard_screen.dart';
import 'package:shallara/staff_dashboard_screen.dart';
import 'package:shallara/student_dashboard_screen.dart';
import 'package:shallara/profile_screen.dart';
import 'package:shallara/event_screen.dart';
import 'package:shallara/notification_screen.dart';

// Student Features
import 'package:shallara/screens/student_features/attendance_screen.dart';
import 'package:shallara/screens/student_features/email_screen.dart';
import 'package:shallara/screens/student_features/library_screen.dart';
import 'package:shallara/screens/student_features/student_services_screen.dart';
import 'package:shallara/screens/student_features/task_screen.dart';
import 'package:shallara/admin_dashboard_screen.dart';
import 'package:shallara/shared/push_service.dart';
import 'package:shallara/shared/notification_setup.dart';
import 'package:shallara/shared/push_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      await NotificationSetup.init();
      await PushService.init();
    }
  } catch (e) {
    debugPrint("❌ Firebase initialization error: $e");
  }

  runApp(const ShallaraApp());
}

class ShallaraApp extends StatelessWidget {
  const ShallaraApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Shallara App',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primarySwatch: Colors.teal,
        fontFamily: GoogleFonts.poppins().fontFamily,
      ),
      home: const LoginScreen(),
      routes: {
        '/login': (context) => const LoginScreen(),
        '/admin':(context) => const AdminDashboardScreen(),
        '/student': (context) => BottomTabLayout(),
        '/parent': (context) => const ParentsDashboardScreen(),
        '/staff': (context) => const StaffDashboardScreen(),
        '/attendance': (context) => const AttendanceScreen(),
        '/task': (context) => const TaskScreen(),
        '/email': (context) => EmailScreen(),
        '/library': (context) => const LibraryScreen(),
        '/student_service': (context) => const StudentServicesScreen(),
        '/events': (context) => EventScreen(),
        '/notifications': (context) => const NotificationsScreen(),
        '/profile': (context) => const DigitalIDScreen(),
      },
      onUnknownRoute: (_) => MaterialPageRoute(
        builder: (context) => const LoginScreen(),
      ),
    );
  }
}
