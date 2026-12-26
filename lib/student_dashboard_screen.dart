import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shallara/login_screen.dart';
import 'package:shallara/event_screen.dart';
import 'package:shallara/profile_screen.dart';
import 'package:shallara/screens/parent_features/GradeScreen.dart';
import 'package:shallara/screens/parent_features/NoticesScreen.dart';
import 'package:shallara/shared/banner_carousel.dart';
import 'package:shallara/shared/my_complaints_screen.dart';
import 'package:shallara/shared/timetable_view.dart';
import 'package:shallara/shared/my_reports_screen.dart';
import 'package:shallara/shared/messaging.dart';
import 'package:shallara/shared/push_service.dart';
import 'package:shallara/screens/student_features/message_screen.dart';

enum _Action { attendance, grades, notices, events, myDetails, timetable, complaints, reports, messages }

class _Item {
  final String title;
  final IconData icon;
  final Color color;
  final _Action action;

  const _Item(this.title, this.icon, this.color, this.action);
}

const _items = <_Item>[
  _Item('Attendance', Icons.check_circle, Colors.teal, _Action.attendance),
  _Item('Grades', Icons.grade, Colors.blue, _Action.grades),
  _Item('Notices', Icons.campaign, Colors.red, _Action.notices),
  _Item('Events', Icons.event_available, Colors.deepPurple, _Action.events),
  _Item('My Details', Icons.person, Colors.purple, _Action.myDetails),
  _Item('Timetable', Icons.grid_on, Colors.teal, _Action.timetable),
  _Item('Complaints', Icons.report_problem, Colors.red, _Action.complaints),
  _Item('Report Cards', Icons.assignment, Colors.indigo, _Action.reports),
  _Item('Messages', Icons.forum, Colors.orange, _Action.messages),
];

Widget _timetablePage() => Scaffold(
  appBar: AppBar(
    title: const Text('My Timetable'),
    backgroundColor: Colors.teal,
    foregroundColor: Colors.white,
  ),
  body: const TimetableView(),
);

Widget _pageFor(_Action action, String uid) => switch (action) {
  _Action.attendance => _MyAttendanceScreen(uid: uid),
  _Action.grades => const GradeScreen(),
  _Action.notices => const NoticesScreen(),
  _Action.events => const EventScreen(),
  _Action.myDetails => const DigitalIDScreen(),
  _Action.timetable => _timetablePage(),
  _Action.complaints => const MyComplaintsScreen(),
  _Action.reports => const MyReportsScreen(),
  _Action.messages => const StudentMessageScreen(),
};

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final _uid = FirebaseAuth.instance.currentUser?.uid ?? '';

  String _name = '';
  String _customId = '';
  int? _highlighted;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    if (_uid.isEmpty) return;
    try {
      final doc = await FirebaseFirestore.instance.collection('users').doc(_uid).get();
      if (!mounted) return;
      final d = doc.data();
      setState(() {
        _name = '${d?['firstName'] ?? ''} ${d?['lastName'] ?? ''}'.trim();
        _customId = (d?['customId'] ?? '').toString();
      });
    } catch (_) {
      // The header keeps its placeholder text if the profile can't load.
    }
  }

  void _open(int index) {
    setState(() => _highlighted = index);
    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted) setState(() => _highlighted = null);
    });

    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => _pageFor(_items[index].action, _uid)),
    );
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: Colors.grey.shade100,
      drawer: _buildDrawer(),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(),
              const SizedBox(height: 16),
              const BannerCarousel(role: 'student'),
              const SizedBox(height: 4),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'Dashboard',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _items.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: 0.85,
                  ),
                  itemBuilder: (context, index) {
                    final item = _items[index];
                    if (item.action == _Action.messages) {
                      return StreamBuilder<List<Msg>>(
                        stream: Messaging.mine(),
                        builder: (context, snap) {
                          final count = Messaging.conversations(snap.data ?? []).fold(0, (sum, c) => sum + c.unreadCount);
                          return _DashboardTile(
                            item: item,
                            highlighted: _highlighted == index,
                            unreadCount: count,
                            onTap: () => _open(index),
                          );
                        },
                      );
                    }
                    return _DashboardTile(
                      item: item,
                      highlighted: _highlighted == index,
                      onTap: () => _open(index),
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

  Widget _buildHeader() {
    final initial = _name.isEmpty ? '?' : _name[0].toUpperCase();

    return Container(
      color: Colors.grey.shade200,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.menu, color: Colors.red, size: 28),
                onPressed: () => _scaffoldKey.currentState?.openDrawer(),
              ),
              const SizedBox(width: 8),
              const Text(
                'Shallara !',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          CircleAvatar(
            radius: 16,
            backgroundColor: Colors.teal.shade100,
            child: Text(initial, style: const TextStyle(color: Colors.teal)),
          ),
        ],
      ),
    );
  }

  Widget _buildDrawer() {
    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          UserAccountsDrawerHeader(
            decoration: const BoxDecoration(color: Colors.red),
            accountName: Text(_name.isEmpty ? 'Student' : _name),
            accountEmail: Text(_customId),
            currentAccountPicture: CircleAvatar(
              backgroundColor: Colors.white,
              child: Text(
                _name.isEmpty ? '?' : _name[0].toUpperCase(),
                style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.home),
            title: const Text('Home'),
            onTap: () => Navigator.pop(context),
          ),
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('Logout'),
            onTap: () {
              Navigator.pop(context);
              _logout();
            },
          ),
        ],
      ),
    );
  }
}

class _DashboardTile extends StatelessWidget {
  final _Item item;
  final bool highlighted;
  final int unreadCount;
  final VoidCallback onTap;

  const _DashboardTile({
    required this.item,
    required this.highlighted,
    this.unreadCount = 0,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        splashColor: item.color,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 100),
          curve: Curves.easeInOut,
          transform: Matrix4.diagonal3Values(
            highlighted ? 0.95 : 1.0,
            highlighted ? 0.95 : 1.0,
            1.0,
          ),
          decoration: BoxDecoration(
            color: highlighted ? item.color.withOpacity(0.15) : Colors.white,
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                color: highlighted ? item.color.withOpacity(0.3) : Colors.grey.shade300,
                blurRadius: highlighted ? 8 : 4,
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
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        CircleAvatar(
                          backgroundColor: item.color.withOpacity(0.1),
                          child: Icon(item.icon, color: item.color),
                        ),
                        if (unreadCount > 0)
                          Positioned(
                            right: -4,
                            top: -4,
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: const BoxDecoration(
                                color: Colors.red,
                                shape: BoxShape.circle,
                              ),
                              constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                              child: Text(
                                '$unreadCount',
                                style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                      ],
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
              if (highlighted)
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
  }
}

// The student's own approved attendance.
class _MyAttendanceScreen extends StatefulWidget {
  final String uid;

  const _MyAttendanceScreen({required this.uid});

  @override
  State<_MyAttendanceScreen> createState() => _MyAttendanceScreenState();
}

class _MyAttendanceScreenState extends State<_MyAttendanceScreen> {
  // Created once so rebuilds don't re-subscribe to Firestore.
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _records = FirebaseFirestore.instance
      .collection('attendance')
      .where('studentId', isEqualTo: widget.uid)
      .where('approved', isEqualTo: true)
      .orderBy('date', descending: true)
      .snapshots();

  static String _dateText(dynamic v) {
    if (v is Timestamp) {
      final d = v.toDate();
      return '${d.day}/${d.month}/${d.year}';
    }
    return v?.toString() ?? '';
  }

  static Color _statusColor(String s) => switch (s) {
    'Present' => Colors.green,
    'Absent' => Colors.red,
    'Late' => Colors.orange,
    _ => Colors.grey,
  };

  static Icon _statusIcon(String s) => switch (s) {
    'Present' => const Icon(Icons.check_circle, color: Colors.green),
    'Absent' => const Icon(Icons.cancel, color: Colors.red),
    'Late' => const Icon(Icons.access_time, color: Colors.orange),
    _ => const Icon(Icons.help_outline),
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Attendance'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _records,
        builder: (context, snap) {
          if (snap.hasError) {
            return const Center(child: Text('Could not load attendance.'));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final rows = snap.data!.docs.map((d) => d.data()).toList();
          if (rows.isEmpty) {
            return const Center(child: Text('No approved attendance yet.'));
          }

          final present = rows.where((r) => r['status'] == 'Present').length;
          final absent = rows.where((r) => r['status'] == 'Absent').length;
          final late = rows.where((r) => r['status'] == 'Late').length;
          final percent = (present / rows.length * 100).round();

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Text(
                        '$percent% present',
                        style: GoogleFonts.poppins(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _stat('Present', present, Colors.green),
                          _stat('Absent', absent, Colors.red),
                          _stat('Late', late, Colors.orange),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              for (final r in rows)
                Card(
                  margin: const EdgeInsets.only(bottom: 6),
                  child: ListTile(
                    leading: _statusIcon((r['status'] ?? '').toString()),
                    title: Text(_dateText(r['date'])),
                    trailing: Text(
                      (r['status'] ?? '').toString(),
                      style: TextStyle(
                        color: _statusColor((r['status'] ?? '').toString()),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _stat(String label, int count, Color color) => Column(
    children: [
      Text(
        '$count',
        style: TextStyle(fontWeight: FontWeight.bold, color: color, fontSize: 18),
      ),
      Text(label, style: const TextStyle(fontSize: 12)),
    ],
  );
}

class BottomTabLayout extends StatefulWidget {
  const BottomTabLayout({super.key});

  @override
  State<BottomTabLayout> createState() => _BottomTabLayoutState();
}

class _BottomTabLayoutState extends State<BottomTabLayout> {
  int _selectedIndex = 0;

  final List<Widget> _tabs = [
    const DashboardScreen(),
    const NoticesScreen(),
    const EventScreen(),
    const DigitalIDScreen(),
  ];

  static const _bottomItems = [
    BottomNavigationBarItem(icon: Icon(Icons.dashboard), label: 'Dashboard'),
    BottomNavigationBarItem(icon: Icon(Icons.campaign), label: 'Notices'),
    BottomNavigationBarItem(icon: Icon(Icons.event), label: 'Events'),
    BottomNavigationBarItem(icon: Icon(Icons.fingerprint), label: 'Digital ID'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: IndexedStack(index: _selectedIndex, children: _tabs),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(color: Colors.black12, blurRadius: 8, offset: Offset(0, -2)),
          ],
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          child: BottomNavigationBar(
            currentIndex: _selectedIndex,
            onTap: (i) => setState(() => _selectedIndex = i),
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
