import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

// Screens
import 'package:shallara/LoginScreen.dart';
import 'package:shallara/ParentsDashboardScreen.dart';
import 'package:shallara/StaffDashboardScreen.dart';
import 'package:shallara/StudentDashboardScreen.dart';
import 'package:shallara/profile_screen.dart';
import 'package:shallara/event_screen.dart';
import 'package:shallara/notification_screen.dart';

// Student Features
import 'package:shallara/screens/student_features/attendance_screen.dart';
import 'package:shallara/screens/student_features/email_screen.dart';
import 'package:shallara/screens/student_features/library_screen.dart';
import 'package:shallara/screens/student_features/student_services_screen.dart';
import 'package:shallara/screens/student_features/task_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await MobileAds.instance.initialize();

  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: const FirebaseOptions(
          apiKey: "YOUR_API_KEY",
          appId: "YOUR_APP_ID",
          messagingSenderId: "YOUR_SENDER_ID",
          projectId: "YOUR_PROJECT_ID",
        ),
      );
    }
  } catch (e) {
    print("❌ Firebase initialization error: $e");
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
        textTheme: GoogleFonts.poppinsTextTheme(
          Theme.of(context).textTheme,
        ),
      ),
      home: const LoginScreen(),
      routes: {
        '/login': (context) => const LoginScreen(),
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
