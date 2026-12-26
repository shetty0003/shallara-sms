import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shallara/login_screen.dart';
import 'package:shallara/admin_features/admin_events_screen.dart';
import 'package:shallara/admin_features/admin_notices_screen.dart';
import 'package:shallara/admin_features/academic_settings_screen.dart';
import 'package:shallara/admin_features/admin_user_directory_screen.dart';
import 'package:shallara/admin_features/class_management_screen.dart';
import 'package:shallara/admin_features/login_id_sync.dart';
import 'package:shallara/admin_features/post_notice_sheet.dart';
import 'package:shallara/admin_features/records_approval_screen.dart';
import 'package:shallara/admin_features/user_link_service.dart';
import 'package:shallara/shared/banner_carousel.dart';
import 'package:shallara/admin_features/admin_timetable_screen.dart';
import 'package:shallara/admin_features/admin_complaints_screen.dart';
import 'package:shallara/admin_features/account_management_screen.dart';
import 'package:shallara/admin_features/promotions_screen.dart';
import 'package:shallara/admin_features/curriculum_screen.dart';
import 'package:shallara/admin_features/report_cards_screen.dart';
import 'package:shallara/shared/push_service.dart';
import 'package:shallara/admin_features/carousel_preview_screen.dart';
import 'package:shallara/admin_features/admin_billboards_screen.dart';
import 'package:shallara/admin_features/data_health_screen.dart';
import 'package:shallara/admin_features/data_cleanup_screen.dart';



enum _AdminAction {
  postNotice,
  billboards,
  manageNotices,
  manageUsers,
  manageClasses,
  academicYear,
  approveRecords,
  repairLinks,
  events,
  timetable,
  complaints,
  accounts,
  promotions,
  curriculum,
  reportCards,
  carouselPreview,
  dataHealth,
  dataCleanup,
  syncIds,
}


class _AdminFeature {
  final String title;
  final IconData icon;
  final Color color;
  final _AdminAction action;

  const _AdminFeature(this.title, this.icon, this.color, this.action);
}

const _features = <_AdminFeature>[
  _AdminFeature('Post Notice', Icons.campaign, Colors.teal, _AdminAction.postNotice),
  _AdminFeature('Manage Notices', Icons.notifications, Colors.indigo, _AdminAction.manageNotices),
  _AdminFeature('Billboards', Icons.view_carousel, Colors.deepOrange, _AdminAction.billboards),
  _AdminFeature('Manage Users', Icons.people, Colors.blue, _AdminAction.manageUsers),
  _AdminFeature('Classes', Icons.school, Colors.green, _AdminAction.manageClasses),
  _AdminFeature('Academic Year', Icons.calendar_month, Colors.purple, _AdminAction.academicYear),
  _AdminFeature('Approve Records', Icons.fact_check, Colors.brown, _AdminAction.approveRecords),
  _AdminFeature('Repair Links', Icons.link, Colors.pink, _AdminAction.repairLinks),
  _AdminFeature('Events', Icons.event, Colors.deepPurple, _AdminAction.events),
  _AdminFeature('Timetable', Icons.schedule, Colors.teal, _AdminAction.timetable),
  _AdminFeature('Complaints', Icons.report_problem, Colors.red, _AdminAction.complaints),
 _AdminFeature('Accounts', Icons.person, Colors.orange, _AdminAction.accounts),
  _AdminFeature('Promotions', Icons.trending_up, Colors.amber, _AdminAction.promotions),
  _AdminFeature('Curriculum', Icons.book, Colors.brown, _AdminAction.curriculum),
  _AdminFeature('Report Cards', Icons.assignment, Colors.indigo, _AdminAction.reportCards),
  _AdminFeature('Carousel Preview', Icons.view_carousel, Colors.deepOrange, _AdminAction.carouselPreview),
  _AdminFeature('Data Health', Icons.health_and_safety, Colors.green, _AdminAction.dataHealth),
  _AdminFeature('Data Cleanup', Icons.cleaning_services, Colors.blueGrey, _AdminAction.dataCleanup),
  _AdminFeature('Sync Login IDs', Icons.sync, Colors.orange, _AdminAction.syncIds),
];

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  bool _checking = true;
  bool _syncing = false;
  String _name = 'Admin';

  @override
  void initState() {
    super.initState();
    _checkAdmin();
  }

  // Only accounts with role 'admin' may stay on this screen.
  Future<void> _checkAdmin() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _leave('Please sign in.');
      return;
    }

    try {
      final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      final data = doc.data();

      if (data?['role'] != 'admin') {
        _leave('This account does not have admin access.');
        return;
      }

      if (!mounted) return;
      setState(() {
        _name = '${data?['firstName'] ?? ''}'.trim();
        if (_name.isEmpty) _name = 'Admin';
        _checking = false;
      });
    } catch (_) {
      _leave('Could not verify admin access. Try again.');
    }
  }

  // Signs out and returns to login, showing why.
  Future<void> _leave(String message) async {
    await PushService.clearToken();
    await FirebaseAuth.instance.signOut();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
          (route) => false,
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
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

  Future<void> _postNotice() async {
    final sent = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => const PostNoticeSheet(),
    );

    if (sent == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Notice posted.')),
      );
    }
  }

  Future<void> _syncIds() async {
    setState(() => _syncing = true);
    try {
      final count = await LoginIdSync.run();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Synced $count login IDs.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Sync failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  Future<void> _repairLinks() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: const Text(
          'Make every parent and student link agree? '
              'Students with two parents will be listed, not changed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Repair'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    try {
      final r = await UserLinkService.repairLinks();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Fixed ${r.fixed} record${r.fixed == 1 ? '' : 's'}'),
          content: Text(
            r.conflicts.isEmpty
                ? 'All links agree.'
                : 'These students have two parents. Fix them in Manage Users:\n\n'
                '${r.conflicts.join('\n')}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Repair failed: $e')),
      );
    }
  }

  void _open(_AdminAction action) {
    switch (action) {
      case _AdminAction.dataHealth:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const DataHealthScreen()),
        );
      case _AdminAction.dataCleanup:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const DataCleanupScreen()),
        );
      case _AdminAction.billboards:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const AdminBillboardsScreen()),
        );
      case _AdminAction.carouselPreview:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const CarouselPreviewScreen()),
        );
      case _AdminAction.reportCards:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const ReportCardsScreen()),
        );
      case _AdminAction.curriculum:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const CurriculumScreen()),
        );
      case _AdminAction.promotions:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const PromotionsScreen()),
        );
      case _AdminAction.accounts:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const AccountManagementScreen()),
        );
      case _AdminAction.complaints:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const AdminComplaintsScreen()),
        );
      case _AdminAction.timetable:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const AdminTimetableScreen()),
        );
      case _AdminAction.postNotice:
        _postNotice();
      case _AdminAction.manageNotices:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const AdminNoticesScreen()),
        );
      case _AdminAction.manageUsers:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const AdminUserDirectoryScreen()),
        );
      case _AdminAction.manageClasses:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const ClassManagementScreen()),
        );
      case _AdminAction.academicYear:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const AcademicSettingsScreen()),
        );
      case _AdminAction.approveRecords:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const RecordsApprovalScreen()),
        );
      case _AdminAction.repairLinks:
        _repairLinks();
      case _AdminAction.events:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const AdminEventsScreen()),
        );
      case _AdminAction.syncIds:
        _syncIds();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_checking) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin Dashboard'),
        backgroundColor: Colors.teal,
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Logout',
            onPressed: _logout,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const BannerCarousel(role: 'admin'),
          Text(
            'Welcome, $_name',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          const Text(
            'Manage notices, users, classes and login IDs.',
            style: TextStyle(color: Colors.black54),
          ),
          const SizedBox(height: 20),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            children: [
              for (final f in _features)
                _FeatureCard(
                  feature: f,
                  busy: f.action == _AdminAction.syncIds && _syncing,
                  onTap: () => _open(f.action),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FeatureCard extends StatelessWidget {
  final _AdminFeature feature;
  final bool busy;
  final VoidCallback onTap;

  const _FeatureCard({required this.feature, required this.busy, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: busy ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircleAvatar(
                backgroundColor: feature.color.withOpacity(0.1),
                radius: 30,
                child: busy
                    ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
                    : Icon(feature.icon, color: feature.color, size: 28),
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
    );
  }
}