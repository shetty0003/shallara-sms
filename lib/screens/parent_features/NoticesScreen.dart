import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shallara/shared/notice_audience.dart';

class NoticesScreen extends StatefulWidget {
  const NoticesScreen({super.key});

  @override
  State<NoticesScreen> createState() => _NoticesScreenState();
}

class _NoticesScreenState extends State<NoticesScreen> {
  final _db = FirebaseFirestore.instance;

  // Created once so rebuilds don't re-subscribe to Firestore.
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _notices = _db
      .collection('notices')
      .orderBy('timestamp', descending: true)
      .limit(100)
      .snapshots();

  String? _role;

  @override
  void initState() {
    super.initState();
    _loadRole();
  }

  Future<void> _loadRole() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      if (mounted) setState(() => _role = '');
      return;
    }
    try {
      final doc = await _db.collection('users').doc(uid).get();
      if (!mounted) return;
      setState(() => _role = (doc.data()?['role'] ?? '').toString());
    } catch (_) {
      // Unknown role: only Everyone notices will show.
      if (mounted) setState(() => _role = '');
    }
  }

  static String _formatTime(dynamic v) {
    if (v is! Timestamp) return '';
    final d = v.toDate().toLocal();
    return '${d.day}/${d.month}/${d.year}  '
        '${d.hour}:${d.minute.toString().padLeft(2, '0')}';
  }

  Widget _card(Map<String, dynamic> d) {
    final subject = (d['subject'] ?? 'Notice').toString();
    final message = (d['message'] ?? '').toString();
    final image = (d['imageUrl'] ?? '').toString();
    final sender = (d['senderName'] ?? 'School Admin').toString();
    final time = _formatTime(d['timestamp']);
    final audience = Audience.label((d['audience'] ?? 'all').toString());

    return Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (image.isNotEmpty)
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Image.network(
                image,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                  color: Colors.grey.shade200,
                  child: const Icon(Icons.broken_image, color: Colors.grey, size: 40),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  subject,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
                ),
                if (message.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(message, style: const TextStyle(fontSize: 15, height: 1.4)),
                ],
                const SizedBox(height: 12),
                const Divider(height: 1),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Icon(Icons.campaign_outlined, size: 16, color: Colors.teal),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Sent by $sender  •  $audience',
                        style: const TextStyle(fontSize: 12),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (time.isNotEmpty)
                      Text(time, style: const TextStyle(fontSize: 12, color: Colors.black54)),
                  ],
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
        title: const Text('School Notices'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _notices,
        builder: (context, snap) {
          if (snap.hasError) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Could not load notices. Check your connection and try again.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          if (!snap.hasData || _role == null) {
            return const Center(child: CircularProgressIndicator());
          }

          final role = _role!;
          final visible = snap.data!.docs
              .map((d) => d.data())
              .where((d) => noticeVisibleTo(d, role))
              .toList();

          if (visible.isEmpty) {
            return const Center(child: Text('No notices for you yet.'));
          }

          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: visible.length,
            itemBuilder: (context, i) => _card(visible[i]),
          );
        },
      ),
    );
  }
}