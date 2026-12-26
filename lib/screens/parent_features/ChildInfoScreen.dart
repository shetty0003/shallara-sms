import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class ChildInfoScreen extends StatefulWidget {
  const ChildInfoScreen({super.key});

  @override
  State<ChildInfoScreen> createState() => _ChildInfoScreenState();
}

class _ChildInfoScreenState extends State<ChildInfoScreen> {
  List<Map<String, dynamic>> _children = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchChildren();
  }

  Future<void> _fetchChildren() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) throw StateError('Not signed in.');

      final db = FirebaseFirestore.instance;
      final parentDoc = await db.collection('users').doc(uid).get();
      final childIds = List<String>.from(parentDoc.data()?['childrenUids'] ?? const []);

      // Read each child by ID so the per-document rule (isParentOf) applies.
      final docs = await Future.wait(
        childIds.map((id) => db.collection('users').doc(id).get()),
      );

      final children = docs
          .where((d) => d.exists && d.data() != null)
          .map((d) => {'id': d.id, ...d.data()!})
          .toList()
        ..sort((a, b) => _nameOf(a).toLowerCase().compareTo(_nameOf(b).toLowerCase()));

      if (!mounted) return;
      setState(() {
        _children = children;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load children. Check your connection and try again.';
        _isLoading = false;
      });
    }
  }

  void _openDetail(Map<String, dynamic> child) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ChildDetailScreen(child: child)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Children'),
        backgroundColor: Colors.teal,
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, size: 48, color: Colors.grey),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _fetchChildren,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (_children.isEmpty) {
      return RefreshIndicator(
        onRefresh: _fetchChildren,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(height: 200),
            Center(child: Text('No children linked yet.')),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _fetchChildren,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: _children.length,
        itemBuilder: (context, index) {
          final child = _children[index];
          final name = _nameOf(child);

          return Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: Colors.teal.shade50,
                child: Text(
                  _initialsOf(child),
                  style: const TextStyle(color: Colors.teal, fontWeight: FontWeight.bold),
                ),
              ),
              title: Text(name.isEmpty ? 'Unnamed student' : name),
              subtitle: Text(
                'ID: ${child['customId'] ?? 'N/A'}  •  Grade: ${child['grade'] ?? 'N/A'}',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _openDetail(child),
            ),
          );
        },
      ),
    );
  }

  static String _nameOf(Map<String, dynamic> child) =>
      '${child['firstName'] ?? ''} ${child['lastName'] ?? ''}'.trim();

  static String _initialsOf(Map<String, dynamic> child) {
    final first = (child['firstName'] ?? '').toString();
    final last = (child['lastName'] ?? '').toString();
    final a = first.isNotEmpty ? first[0] : '';
    final b = last.isNotEmpty ? last[0] : '';
    final result = (a + b).toUpperCase();
    return result.isEmpty ? '?' : result;
  }
}

class ChildDetailScreen extends StatelessWidget {
  final Map<String, dynamic> child;

  const ChildDetailScreen({super.key, required this.child});

  // Grouped sections. Each entry is (Firestore key, label).
  // Edit these to match the fields in your student documents.
  static const _sections = <(String, List<(String, String)>)>[
    ('School', [
      ('customId', 'Student ID'),
      ('grade', 'Grade'),
      ('className', 'Class'),
    ]),
    ('Personal', [
      ('dateOfBirth', 'Date of birth'),
      ('gender', 'Gender'),
      ('bloodGroup', 'Blood group'),
    ]),
    ('Contact', [
      ('email', 'Email'),
      ('phone', 'Phone'),
      ('address', 'Address'),
      ('emergencyContact', 'Emergency contact'),
    ]),
  ];

  static String _valueOf(dynamic v) {
    if (v is Timestamp) {
      final d = v.toDate();
      return '${d.day}/${d.month}/${d.year}';
    }
    return v.toString();
  }

  @override
  Widget build(BuildContext context) {
    final name = _ChildInfoScreenState._nameOf(child);

    final visibleSections = <(String, List<(String, String)>)>[];
    for (final (title, fields) in _sections) {
      final rows = fields
          .where((f) => child[f.$1] != null && child[f.$1].toString().isNotEmpty)
          .toList();
      if (rows.isNotEmpty) visibleSections.add((title, rows));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Child Details'),
        backgroundColor: Colors.teal,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: Column(
              children: [
                CircleAvatar(
                  radius: 44,
                  backgroundColor: Colors.teal.shade50,
                  child: Text(
                    _ChildInfoScreenState._initialsOf(child),
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      color: Colors.teal,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  name.isEmpty ? 'Unnamed student' : name,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          if (visibleSections.isEmpty)
            const Center(child: Text('No details available.'))
          else
            for (final (title, rows) in visibleSections) ...[
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 8),
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Colors.teal,
                  ),
                ),
              ),
              Card(
                child: Column(
                  children: [
                    for (int i = 0; i < rows.length; i++) ...[
                      ListTile(
                        title: Text(
                          rows[i].$2,
                          style: const TextStyle(color: Colors.black54, fontSize: 13),
                        ),
                        subtitle: Text(
                          _valueOf(child[rows[i].$1]),
                          style: const TextStyle(fontSize: 16, color: Colors.black87),
                        ),
                      ),
                      if (i < rows.length - 1) const Divider(height: 1),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],
        ],
      ),
    );
  }
}