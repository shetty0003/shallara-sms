import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shallara/admin_features/edit_user_screen.dart';
import 'package:shallara/admin_features/school_directory.dart';

class AdminUserDirectoryScreen extends StatefulWidget {
  const AdminUserDirectoryScreen({super.key});

  @override
  State<AdminUserDirectoryScreen> createState() => _AdminUserDirectoryScreenState();
}

class _AdminUserDirectoryScreenState extends State<AdminUserDirectoryScreen> {
  final _db = FirebaseFirestore.instance;

  // Created once so rebuilds don't re-subscribe to Firestore.
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _users =
  _db.collection('users').snapshots();
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _classes =
  _db.collection('classes').snapshots();

  static const _spinner = Center(child: CircularProgressIndicator());

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Manage Users'),
          backgroundColor: Colors.teal,
          foregroundColor: Colors.white,
          bottom: const TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Colors.white,
            tabs: [
              Tab(text: 'Students'),
              Tab(text: 'Parents'),
              Tab(text: 'Staff'),
            ],
          ),
        ),
        body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _classes,
          builder: (context, classSnap) {
            if (classSnap.hasError) {
              return const Center(child: Text('Could not load classes.'));
            }
            if (!classSnap.hasData) return _spinner;

            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _users,
              builder: (context, userSnap) {
                if (userSnap.hasError) {
                  return const Center(child: Text('Could not load users.'));
                }
                if (!userSnap.hasData) return _spinner;

                final users = userSnap.data!.docs;
                final directory = SchoolDirectory.fromSnapshots(
                  users: users,
                  classes: classSnap.data!.docs,
                );

                return TabBarView(
                  children: [
                    _UserTab(role: 'student', users: users, directory: directory),
                    _UserTab(role: 'parent', users: users, directory: directory),
                    _UserTab(role: 'staff', users: users, directory: directory),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _UserTab extends StatefulWidget {
  final String role;
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> users;
  final SchoolDirectory directory;

  const _UserTab({
    required this.role,
    required this.users,
    required this.directory,
  });

  @override
  State<_UserTab> createState() => _UserTabState();
}

class _UserTabState extends State<_UserTab> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  int _classIndex(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final cls = widget.directory.classById((doc.data()['classId'] ?? '').toString());
    return cls == null ? 1 << 20 : widget.directory.classes.indexOf(cls);
  }

  // Students sort by class (Grade 1A, 1B, 2A...), then by name.
  int _compare(
      QueryDocumentSnapshot<Map<String, dynamic>> a,
      QueryDocumentSnapshot<Map<String, dynamic>> b,
      ) {
    if (widget.role == 'student') {
      final byClass = _classIndex(a).compareTo(_classIndex(b));
      if (byClass != 0) return byClass;
    }
    return fullName(a.data()).toLowerCase().compareTo(fullName(b.data()).toLowerCase());
  }

  bool _matches(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    if (_query.isEmpty) return true;
    final d = doc.data();
    return fullName(d).toLowerCase().contains(_query) ||
        (d['customId'] ?? '').toString().toLowerCase().contains(_query);
  }

  // Two subtitle lines per role.
  List<String> _lines(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data();
    final id = (d['customId'] ?? '').toString();
    final dir = widget.directory;

    switch (widget.role) {
      case 'student':
        final grade = (d['grade'] ?? '').toString();
        final cls = dir.classById((d['classId'] ?? '').toString());
        return [
          '$id  •  ${grade.isEmpty ? 'No grade' : grade}',
          cls == null ? 'No class yet' : '${cls.name}  •  ${dir.teacherNameFor(cls)}',
        ];
      case 'staff':
        final subject = (d['subject'] ?? '').toString();
        final taught = dir.classesTaughtBy(doc.id).map((c) => c.name).toList();
        return [
          '$id  •  ${subject.isEmpty ? 'No subject' : subject}',
          taught.isEmpty ? 'Not a class teacher' : 'Class teacher of ${taught.join(', ')}',
        ];
      default:
        final kids = dir.childUidsOf(doc.id);
        final names = kids.map(dir.nameOf).where((n) => n.isNotEmpty).toList();
        return [
          '$id  •  ${kids.length} child${kids.length == 1 ? '' : 'ren'}',
          names.isEmpty ? 'No children linked' : names.join(', '),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = widget.users
        .where((u) => u.data()['role'] == widget.role && _matches(u))
        .toList()
      ..sort(_compare);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            controller: _searchController,
            onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            decoration: const InputDecoration(
              hintText: 'Search by name or ID',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
            ),
          ),
        ),
        Expanded(
          child: rows.isEmpty
              ? const Center(child: Text('No matching users.'))
              : ListView.builder(
            itemCount: rows.length,
            itemBuilder: (context, i) {
              final doc = rows[i];
              final name = fullName(doc.data());
              final lines = _lines(doc);

              return ListTile(
                leading: CircleAvatar(
                  backgroundColor: Colors.teal.shade50,
                  child: Text(name.isEmpty ? '?' : name[0].toUpperCase()),
                ),
                title: Text(name.isEmpty ? 'Unnamed' : name),
                subtitle: Text('${lines[0]}\n${lines[1]}'),
                isThreeLine: true,
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => EditUserScreen(uid: doc.id)),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}