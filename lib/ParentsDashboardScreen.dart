import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shallara/LoginScreen.dart';
import 'package:shallara/profile_screen.dart';
import 'package:shallara/screens/parent_features/AttendanceScreen.dart';
import 'package:shallara/screens/parent_features/GradeScreen.dart';
import 'package:shallara/screens/parent_features/MessageScreen.dart';
import 'package:shallara/screens/parent_features/PaymentScreen.dart';
import 'package:shallara/screens/parent_features/NoticesScreen.dart';
import 'package:shallara/screens/parent_features/ChildInfoScreen.dart';
import 'ads/banner_ad_widget.dart';  // Your BannerAdWidget here
import 'event_screen.dart';

class ParentsDashboardScreen extends StatelessWidget {
  const ParentsDashboardScreen({super.key});

  Future<void> _logout(BuildContext context) async {
    try {
      await FirebaseAuth.instance.signOut();
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (context) => const LoginScreen()),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Logout failed: ${e.toString()}')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<_ParentFeature> features = const [
      _ParentFeature("Child Info", Icons.child_care, Colors.teal),
      _ParentFeature("Attendance", Icons.check_circle, Colors.green),
      _ParentFeature("Grades", Icons.grade, Colors.blue),
      _ParentFeature("Messages", Icons.message, Colors.indigo),
      _ParentFeature("Payments", Icons.attach_money, Colors.orange),
      _ParentFeature("Notices", Icons.announcement, Colors.red),
      _ParentFeature("Events", Icons.event_note, Colors.black12),
      _ParentFeature("Profile", Icons.face, Colors.red),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text("Parent Dashboard"),
        backgroundColor: Colors.teal,
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () => _logout(context),
            tooltip: 'Logout',
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // --- Carousel with 3 ads per page ---
            const BannerAdCarousel(),

            const SizedBox(height: 20),

            // Horizontal scroll for first 3 cards
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: features.take(3).map((feature) {
                  return _AnimatedFeatureCard(feature: feature, width: 140);
                }).toList(),
              ),
            ),
            const SizedBox(height: 20),

            // Grid for remaining cards
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              children: features.skip(3).map((feature) {
                return _AnimatedFeatureCard(feature: feature);
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }
}

// The carousel widget showing 3 Banner Ads side by side per page
class BannerAdCarousel extends StatefulWidget {
  const BannerAdCarousel({super.key});

  @override
  State<BannerAdCarousel> createState() => _BannerAdCarouselState();
}

class _BannerAdCarouselState extends State<BannerAdCarousel> {
  final PageController _controller = PageController(viewportFraction: 0.95);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final int pageCount = 3; // Number of carousel pages

    return SizedBox(
      height: 110, // height for banner ads + padding
      child: PageView.builder(
        controller: _controller,
        itemCount: pageCount,
        itemBuilder: (context, index) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: const [
                Expanded(child: BannerAdWidget()),
                SizedBox(width: 8),
                Expanded(child: BannerAdWidget()),
                SizedBox(width: 8),
                Expanded(child: BannerAdWidget()),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _AnimatedFeatureCard extends StatefulWidget {
  final _ParentFeature feature;
  final double? width;

  const _AnimatedFeatureCard({required this.feature, this.width, super.key});

  @override
  State<_AnimatedFeatureCard> createState() => _AnimatedFeatureCardState();
}

class _AnimatedFeatureCardState extends State<_AnimatedFeatureCard> {
  double _scale = 1.0;

  void _onTapDown(_) => setState(() => _scale = 0.95);
  void _onTapUp(_) => setState(() => _scale = 1.0);
  void _onTapCancel() => setState(() => _scale = 1.0);

  void _navigate(BuildContext context) {
    switch (widget.feature.title) {
      case "Child Info":
        Navigator.push(context, MaterialPageRoute(builder: (_) => const ChildInfoScreen()));
        break;
      case "Attendance":
        Navigator.push(context, MaterialPageRoute(builder: (_) => const ParentAttendanceScreen()));
        break;
      case "Grades":
        Navigator.push(context, MaterialPageRoute(builder: (_) => const GradeScreen()));
        break;
      case "Messages":
        Navigator.push(context, MaterialPageRoute(builder: (_) => const ParentMessageScreen()));
        break;
      case "Payments":
        Navigator.push(context, MaterialPageRoute(builder: (_) => const PaymentScreen()));
        break;
      case "Notices":
        Navigator.push(context, MaterialPageRoute(builder: (_) => const NoticesScreen()));
        break;
      case "Events":
        Navigator.push(context, MaterialPageRoute(builder: (_) => const EventScreen()));
        break;
      case "Profile":
        Navigator.push(context, MaterialPageRoute(builder: (_) => const DigitalIDScreen()));
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder(
      tween: Tween<double>(begin: 1.0, end: _scale),
      duration: const Duration(milliseconds: 100),
      builder: (context, value, child) {
        return Transform.scale(
          scale: value,
          child: SizedBox(
            width: widget.width,
            child: GestureDetector(
              onTap: () => _navigate(context),
              onTapDown: _onTapDown,
              onTapUp: _onTapUp,
              onTapCancel: _onTapCancel,
              child: Card(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                elevation: 4,
                child: Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      CircleAvatar(
                        backgroundColor: widget.feature.color.withOpacity(0.1),
                        radius: 30,
                        child: Icon(widget.feature.icon, color: widget.feature.color, size: 28),
                      ),
                      const SizedBox(height: 10),
                      Text(widget.feature.title, textAlign: TextAlign.center),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ParentFeature {
  final String title;
  final IconData icon;
  final Color color;

  const _ParentFeature(this.title, this.icon, this.color);
}
