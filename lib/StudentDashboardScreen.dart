import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shallara/profile_screen.dart';
import 'dart:ui';


import 'event_screen.dart';
import 'notification_screen.dart';
import 'screens/student_features/attendance_screen.dart';

class DashboardScreen extends StatefulWidget {
  DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  int? _highlightedIndex;

  final List<_DashboardItem> items = [
    _DashboardItem("Attendance", Icons.check_circle, Colors.teal, route: "/attendance"),
    _DashboardItem("My Details", Icons.person, Colors.purple),
    _DashboardItem("Tasks", Icons.checklist, Colors.red, badge: 3, route: "/task"),
    _DashboardItem("Email", Icons.email, Colors.orange, badge: 519, route:"/email"),
    _DashboardItem("Library", Icons.library_books, Colors.deepOrange, route: "/Library"),
    _DashboardItem("Print Credits", Icons.print, Colors.blue, badge: 15),
    _DashboardItem("Events", Icons.event_available, Colors.deepPurple, route: "/events"),
    _DashboardItem("Maps", Icons.map, Colors.blueAccent),
    _DashboardItem("Student Services", Icons.support_agent, Colors.indigo, route: "/student_service"),
    _DashboardItem("Umii", Icons.cloud, Colors.cyan),
  ];

  void _handleTap(int index, BuildContext context) {
    setState(() {
      _highlightedIndex = index;
    });

    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted) {
        setState(() {
          _highlightedIndex = null;
        });
      }
    });

    final item = items[index];
    if (item.route != null) {
      Navigator.pushNamed(context, item.route!);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${item.title} clicked')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: Colors.grey.shade100,
      drawer: _buildDrawer(context),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(context),
              const SizedBox(height: 16),
              const SlidingBanner(),
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                child: Text("Dashboard", style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12.0),
                child: GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: items.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: 0.85,
                  ),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    final isHighlighted = _highlightedIndex == index;
                    return Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        splashColor: item.color,
                        onTap: () => _handleTap(index, context),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 100),
                          transform: Matrix4.diagonal3Values(
                            isHighlighted ? 0.95 : 1.0,
                            isHighlighted ? 0.95 : 1.0,
                            1.0,
                          ),

                          curve: Curves.easeInOut,
                          decoration: BoxDecoration(
                            color: isHighlighted
                                ? item.color.withOpacity(0.15)
                                : Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: [
                              BoxShadow(
                                color: isHighlighted
                                    ? item.color.withOpacity(0.3)
                                    : Colors.grey.shade300,
                                blurRadius: isHighlighted ? 8 : 4,
                                offset: const Offset(2, 2),
                              ),
                            ],
                          ),
                          child: Stack(
                            children: [
                              Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    CircleAvatar(
                                      backgroundColor: item.color.withOpacity(0.1),
                                      child: Icon(item.icon, color: item.color),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      item.title,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ],
                                ),
                              ),
                              if (item.badge != null)
                                Positioned(
                                  top: 6,
                                  right: 10,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: Colors.red,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      '${item.badge}',
                                      style: const TextStyle(color: Colors.white, fontSize: 10),
                                    ),
                                  ),
                                ),
                              if (isHighlighted)
                                const Positioned(
                                  top: 6,
                                  left: 6,
                                  child: Icon(Icons.check_circle, color: Colors.green, size: 20),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );

                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Container(
      color: Colors.grey.shade200,
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.menu, color: Colors.red, size: 28),
                onPressed: () {
                  _scaffoldKey.currentState?.openDrawer();
                },
              ),
              const SizedBox(width: 8),
              const Text(
                "Shallara !",
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.search, color: Colors.black87),
                onPressed: () {},
              ),
              const SizedBox(width: 8),
              const CircleAvatar(
                radius: 16,
                backgroundImage: AssetImage("assets/profile.jpg"),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDrawer(BuildContext context) {
    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          UserAccountsDrawerHeader(
            decoration: const BoxDecoration(color: Colors.red),
            accountName: const Text("Ahmad Shettima"),
            accountEmail: const Text("ahmad@shallara.edu"),
            currentAccountPicture: const CircleAvatar(
              backgroundImage: AssetImage("assets/profile.jpg"),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.home),
            title: const Text('Home'),
            onTap: () => Navigator.pop(context),
          ),
          ListTile(
            leading: const Icon(Icons.settings),
            title: const Text('Settings'),
            onTap: () => Navigator.pop(context),
          ),
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('Logout'),
            onTap: () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }
}

// Data Models
class _DashboardItem {
  final String title;
  final IconData icon;
  final Color color;
  final int? badge;
  final String? route;

  _DashboardItem(this.title, this.icon, this.color, {this.badge, this.route});
}

class _BannerItem {
  final String title;
  final String subtitle;
  final String imagePath;

  _BannerItem({
    required this.title,
    required this.subtitle,
    required this.imagePath,
  });
}

// Sliding Banner
class SlidingBanner extends StatefulWidget {
  const SlidingBanner({super.key});
  @override
  _SlidingBannerState createState() => _SlidingBannerState();
}

class _SlidingBannerState extends State<SlidingBanner> {
  final PageController _controller = PageController(viewportFraction: 0.9);
  int _currentPage = 0;

  final List<_BannerItem> banners = [
    _BannerItem(
      title: "Welcome to Shallara",
      subtitle: "A thriving learning environment",
      imagePath: "assets/banner.jpg",
    ),
    _BannerItem(
      title: "Explore Student Life",
      subtitle: "Clubs, events, and real connections",
      imagePath: "assets/student_life.jpg",
    ),
    _BannerItem(
      title: "Stay Updated",
      subtitle: "Never miss school news or events",
      imagePath: "assets/explore.jpg",
    ),
  ];

  @override
  void initState() {
    super.initState();
    Future.delayed(Duration.zero, _startAutoSlide);
  }

  void _startAutoSlide() async {
    while (mounted) {
      await Future.delayed(const Duration(seconds: 4));
      final nextPage = (_currentPage + 1) % banners.length;
      if (!mounted) return;
      _controller.animateToPage(
        nextPage,
        duration: const Duration(milliseconds: 800),
        curve: Curves.easeInOut,
      );
      setState(() {
        _currentPage = nextPage;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 180,
      child: Column(
        children: [
          Expanded(
            child: PageView.builder(
              controller: _controller,
              itemCount: banners.length,
              onPageChanged: (index) => setState(() => _currentPage = index),
              itemBuilder: (context, index) {
                final banner = banners[index];
                final isActive = _currentPage == index;

                return AnimatedOpacity(
                  duration: const Duration(milliseconds: 300),
                  opacity: isActive ? 1.0 : 0.5,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4.0),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.asset(banner.imagePath, fit: BoxFit.cover),
                          Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [Colors.black, Colors.transparent],
                                begin: Alignment.bottomCenter,
                                end: Alignment.topCenter,
                              ),
                            ),
                          ),
                          Positioned(
                            bottom: 16,
                            left: 16,
                            right: 16,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  banner.title,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  banner.subtitle,
                                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              banners.length,
                  (index) => AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                margin: const EdgeInsets.symmetric(horizontal: 4),
                width: _currentPage == index ? 12 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: _currentPage == index ? Colors.red : Colors.grey,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}


class BottomTabLayout extends StatefulWidget {
  const BottomTabLayout({super.key});

  @override
  State<BottomTabLayout> createState() => _BottomTabLayoutState();
}

class _BottomTabLayoutState extends State<BottomTabLayout> {
  int _selectedIndex = 0;

  final List<Widget> _tabs = [
    DashboardScreen(),
    const NotificationsScreen(),
    EventScreen(),
    const DigitalIDScreen(),
  ];

  final List<BottomNavigationBarItem> _bottomItems = [
    const BottomNavigationBarItem(icon: Icon(Icons.dashboard), label: "Dashboard"),
    const BottomNavigationBarItem(icon: Icon(Icons.notifications), label: "Notifications"),
    const BottomNavigationBarItem(icon: Icon(Icons.event), label: "Events"),
    const BottomNavigationBarItem(icon: Icon(Icons.fingerprint), label: "Digital ID"),
  ];

  void _onTabTapped(int index) {
    setState(() => _selectedIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: IndexedStack(
        index: _selectedIndex,
        children: _tabs,
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black12,
              blurRadius: 8,
              offset: Offset(0, -2),
            ),
          ],
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          child: BottomNavigationBar(
            currentIndex: _selectedIndex,
            onTap: _onTabTapped,
            selectedItemColor: Colors.blueAccent,
            unselectedItemColor: Colors.grey,
            type: BottomNavigationBarType.fixed,
            selectedFontSize: 13,
            unselectedFontSize: 12,
            backgroundColor: Colors.white,
            elevation: 10,
            items: _bottomItems,
          ),
        ),
      ),
    );
  }
}

class PlaceholderTab extends StatelessWidget {
  final String title;
  const PlaceholderTab({required this.title});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: Text(
          '$title Screen',
          style: GoogleFonts.poppins(fontSize: 24, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

