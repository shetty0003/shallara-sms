import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shallara/login_screen.dart';
import 'package:shallara/event_screen.dart';
import 'package:shallara/profile_screen.dart';
import 'package:shallara/screens/parent_features/AttendanceScreen.dart';
import 'package:shallara/screens/parent_features/ChildInfoScreen.dart';
import 'package:shallara/screens/parent_features/GradeScreen.dart';
import 'package:shallara/screens/parent_features/MessageScreen.dart';
import 'package:shallara/screens/parent_features/NoticesScreen.dart';
import 'package:shallara/shared/banner_carousel.dart';
import 'package:shallara/shared/push_service.dart';
import 'package:shallara/shared/my_reports_screen.dart';

enum _Destination { childInfo, attendance, grades, messages, notices, events, profile, reports}

class _Feature {
  final String title;
  final IconData icon;
  final Color color;
  final _Destination destination;

  const _Feature(this.title, this.icon, this.color, this.destination);
}

const _features = <_Feature>[
  _Feature('Child Info', Icons.child_care, Colors.teal, _Destination.childInfo),
  _Feature('Attendance', Icons.check_circle, Colors.green, _Destination.attendance),
  _Feature('Grades', Icons.grade, Colors.blue, _Destination.grades),
  _Feature('Messages', Icons.message, Colors.indigo, _Destination.messages),
  _Feature('Notices', Icons.announcement, Colors.red, _Destination.notices),
  _Feature('Events', Icons.event_note, Colors.purple, _Destination.events),
  _Feature('Profile', Icons.face, Colors.pink, _Destination.profile),
  _Feature('Report Cards', Icons.assignment, Colors.indigo, _Destination.reports),
];

Widget _pageFor(_Destination destination) => switch (destination) {
  _Destination.childInfo => const ChildInfoScreen(),
  _Destination.attendance => const ParentAttendanceScreen(),
  _Destination.grades => const GradeScreen(),
  _Destination.messages => const ParentMessageScreen(),
  _Destination.notices => const NoticesScreen(),
  _Destination.events => const EventScreen(),
  _Destination.profile => const DigitalIDScreen(),
  _Destination.reports => const MyReportsScreen(),
};

class ParentsDashboardScreen extends StatelessWidget {
  const ParentsDashboardScreen({super.key});

  Future<void> _logout(BuildContext context) async {
    await PushService.clearToken();
    await FirebaseAuth.instance.signOut();
    if (!context.mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
          (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final topRow = _features.take(3).toList();
    final gridItems = _features.skip(3).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Parent Dashboard'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Logout',
            onPressed: () => _logout(context),
          ),
        ],
      ),
      body: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.all(12),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const BannerCarousel(role: 'parent'),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final f in topRow)
                          Padding(
                            padding: const EdgeInsets.only(right: 12),
                            child: _FeatureCard(feature: f, width: 140),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
              ),
              delegate: SliverChildBuilderDelegate(
                    (context, index) => _FeatureCard(feature: gridItems[index]),
                childCount: gridItems.length,
              ),
            ),
          ),
          const SliverPadding(padding: EdgeInsets.only(bottom: 12)),
        ],
      ),
    );
  }
}

class _FeatureCard extends StatefulWidget {
  final _Feature feature;
  final double? width;

  const _FeatureCard({required this.feature, this.width});

  @override
  State<_FeatureCard> createState() => _FeatureCardState();
}

class _FeatureCardState extends State<_FeatureCard> {
  bool _pressed = false;

  void _open() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => _pageFor(widget.feature.destination)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final feature = widget.feature;

    return AnimatedScale(
      scale: _pressed ? 0.95 : 1.0,
      duration: const Duration(milliseconds: 100),
      child: SizedBox(
        width: widget.width,
        child: GestureDetector(
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: _open,
          child: Card(
            elevation: 4,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircleAvatar(
                    backgroundColor: feature.color.withOpacity(0.1),
                    radius: 30,
                    child: Icon(feature.icon, color: feature.color, size: 28),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    feature.title,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
