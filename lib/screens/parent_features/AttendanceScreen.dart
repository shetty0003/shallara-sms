import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:percent_indicator/percent_indicator.dart';

class _ChildRef {
  final String id;
  final String name;
  final String customId;

  const _ChildRef({required this.id, required this.name, required this.customId});
}

class _AttendanceRecord {
  final String date;
  final String status;

  const _AttendanceRecord({required this.date, required this.status});
}

class _ChildAttendance {
  final _ChildRef child;
  final List<_AttendanceRecord> records;
  final int present;
  final int absent;
  final int late;
  final double percent;

  const _ChildAttendance({
    required this.child,
    required this.records,
    required this.present,
    required this.absent,
    required this.late,
    required this.percent,
  });
}

class ParentAttendanceScreen extends StatefulWidget {
  const ParentAttendanceScreen({super.key});

  @override
  State<ParentAttendanceScreen> createState() => _ParentAttendanceScreenState();
}

class _ParentAttendanceScreenState extends State<ParentAttendanceScreen> {
  final _db = FirebaseFirestore.instance;

  static const _terms = ['1st Term', '2nd Term', '3rd Term'];
  static const _years = ['2023', '2024', '2025'];

  String? _selectedTerm;
  String? _selectedYear;

  List<_ChildRef> _children = [];
  List<_ChildAttendance> _data = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  // Loads the parent's children once, then attendance for each.
  Future<void> _loadAll() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) throw StateError('Not signed in.');

      if (_children.isEmpty) {
        final parentDoc = await _db.collection('users').doc(uid).get();
        final childIds = List<String>.from(parentDoc.data()?['childrenUids'] ?? const []);

        // Single-document reads are checked against the rules one at a time.
        final childDocs = await Future.wait(
          childIds.map((id) => _db.collection('users').doc(id).get()),
        );

        _children = childDocs
            .where((d) => d.exists && d.data() != null)
            .map((d) {
          final data = d.data()!;
          final name = '${data['firstName'] ?? ''} ${data['lastName'] ?? ''}'.trim();
          return _ChildRef(
            id: d.id,
            name: name.isEmpty ? 'Unnamed student' : name,
            customId: (data['customId'] ?? 'N/A').toString(),
          );
        })
            .toList();
      }

      final results = await Future.wait(_children.map(_loadAttendance));

      if (!mounted) return;
      setState(() {
        _data = results;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load attendance. Check your connection and try again.';
        _isLoading = false;
      });
    }
  }

  // Reloads only attendance when a filter changes.
  Future<void> _refreshAttendance() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final results = await Future.wait(_children.map(_loadAttendance));
      if (!mounted) return;
      setState(() {
        _data = results;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load attendance. Check your connection and try again.';
        _isLoading = false;
      });
    }
  }

  Future<_ChildAttendance> _loadAttendance(_ChildRef child) async {
    Query<Map<String, dynamic>> query = _db
        .collection('attendance')
        .where('studentId', isEqualTo: child.id)
        .where('approved', isEqualTo: true);

    if (_selectedTerm != null) {
      query = query.where('term', isEqualTo: _selectedTerm);
    }
    if (_selectedYear != null) {
      query = query.where('year', isEqualTo: _selectedYear);
    }

    query = query.orderBy('date', descending: true);

    final snap = await query.get();

    final records = snap.docs.map((d) {
      final data = d.data();
      return _AttendanceRecord(
        date: _dateText(data['date']),
        status: (data['status'] ?? '').toString(),
      );
    }).toList();

    final present = records.where((r) => r.status == 'Present').length;
    final absent = records.where((r) => r.status == 'Absent').length;
    final late = records.where((r) => r.status == 'Late').length;
    final total = records.length;

    return _ChildAttendance(
      child: child,
      records: records,
      present: present,
      absent: absent,
      late: late,
      percent: total == 0 ? 0 : (present / total).clamp(0.0, 1.0),
    );
  }

  static String _dateText(dynamic v) {
    if (v is Timestamp) {
      final d = v.toDate();
      return '${d.day}/${d.month}/${d.year}';
    }
    return v?.toString() ?? '';
  }

  static Color _statusColor(String status) {
    switch (status) {
      case 'Present':
        return Colors.green;
      case 'Absent':
        return Colors.red;
      case 'Late':
        return Colors.orange;
      default:
        return Colors.grey;
    }
  }

  static Icon _statusIcon(String status) {
    switch (status) {
      case 'Present':
        return const Icon(Icons.check_circle, color: Colors.green);
      case 'Absent':
        return const Icon(Icons.cancel, color: Colors.red);
      case 'Late':
        return const Icon(Icons.access_time, color: Colors.orange);
      default:
        return const Icon(Icons.help_outline);
    }
  }

  Widget _statBox(String label, int count, Color color) {
    return Column(
      children: [
        CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.1),
          child: Icon(Icons.circle, color: color, size: 16),
        ),
        const SizedBox(height: 6),
        Text('$count', style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
        Text(label, style: GoogleFonts.poppins(fontSize: 12)),
      ],
    );
  }

  Widget _buildFilters() {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Expanded(
            child: DropdownButtonFormField<String>(
              initialValue: _selectedTerm,
              hint: const Text('Filter by Term'),
              items: _terms
                  .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                  .toList(),
              onChanged: (val) {
                setState(() => _selectedTerm = val);
                _refreshAttendance();
              },
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(horizontal: 12),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: DropdownButtonFormField<String>(
              initialValue: _selectedYear,
              hint: const Text('Filter by Year'),
              items: _years
                  .map((y) => DropdownMenuItem(value: y, child: Text(y)))
                  .toList(),
              onChanged: (val) {
                setState(() => _selectedYear = val);
                _refreshAttendance();
              },
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(horizontal: 12),
              ),
            ),
          ),
        ],
      ),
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
                onPressed: _loadAll,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (_data.isEmpty) {
      return const Center(child: Text('No children linked yet.'));
    }

    return RefreshIndicator(
      onRefresh: _loadAll,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: _data.length,
        itemBuilder: (context, index) => _buildChildCard(_data[index]),
      ),
    );
  }

  Widget _buildChildCard(_ChildAttendance item) {
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: ExpansionTile(
        title: Text(
          '${item.child.name} (${item.child.customId})',
          style: GoogleFonts.poppins(fontWeight: FontWeight.bold),
        ),
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                CircularPercentIndicator(
                  radius: 70,
                  lineWidth: 10,
                  percent: item.percent,
                  animation: true,
                  center: Text(
                    '${(item.percent * 100).round()}%',
                    style: GoogleFonts.poppins(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  progressColor: Colors.teal,
                  backgroundColor: Colors.teal.shade100,
                  circularStrokeCap: CircularStrokeCap.round,
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _statBox('Present', item.present, Colors.green),
                    _statBox('Absent', item.absent, Colors.red),
                    _statBox('Late', item.late, Colors.orange),
                  ],
                ),
                const SizedBox(height: 20),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Attendance History',
                    style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(height: 10),
                if (item.records.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text('No records for this period.', style: GoogleFonts.poppins()),
                  )
                else
                  ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: item.records.length,
                    itemBuilder: (context, i) {
                      final record = item.records[i];
                      return Card(
                        margin: const EdgeInsets.symmetric(vertical: 6),
                        child: ListTile(
                          leading: _statusIcon(record.status),
                          title: Text(record.date, style: GoogleFonts.poppins()),
                          trailing: Text(
                            record.status,
                            style: GoogleFonts.poppins(
                              color: _statusColor(record.status),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Children Attendance'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
      ),
      body: Column(
        children: [
          _buildFilters(),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }
}