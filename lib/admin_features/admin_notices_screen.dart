import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:shallara/shared/notice_audience.dart';
import 'package:shallara/shared/push_service.dart';

class AdminNoticesScreen extends StatefulWidget {
  const AdminNoticesScreen({super.key});

  @override
  State<AdminNoticesScreen> createState() => _AdminNoticesScreenState();
}

class _AdminNoticesScreenState extends State<AdminNoticesScreen> {
  final _db = FirebaseFirestore.instance;

  // Created once so rebuilds don't re-subscribe to Firestore.
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _notices = _db
      .collection('notices')
      .orderBy('timestamp', descending: true)
      .snapshots();

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  static String _time(dynamic v) {
    if (v is! Timestamp) return '';
    final d = v.toDate().toLocal();
    return '${d.day}/${d.month}/${d.year}  '
        '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _resend(String id) async {
    final err = await PushService.notify('notice', id);
    _snack(err ?? 'Push sent.');
  }

  Future<void> _delete(DocumentSnapshot<Map<String, dynamic>> doc) async {
    final d = doc.data() ?? {};
    final subject = (d['subject'] ?? 'Notice').toString();
    final slot = (d['billboardSlot'] as num?)?.toInt() ?? 0;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete notice?'),
        content: Text(
          '"$subject" will be removed for everyone.'
              '${slot > 0 ? '\n\nIf it is on billboard $slot, that billboard is taken down too.' : ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (ok != true) return;

    try {
      final batch = _db.batch();
      batch.delete(doc.reference);

      if (slot > 0) {
        final billboard = _db.collection('billboards').doc('$slot');
        final snap = await billboard.get();
        if (snap.exists && snap.data()?['noticeId'] == doc.id) {
          batch.delete(billboard);
        }
      }

      await batch.commit();
      _snack('Notice deleted.');
    } catch (e) {
      _snack('Could not delete: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Manage Notices'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _notices,
        builder: (context, snap) {
          if (snap.hasError) {
            return const Center(child: Text('Could not load notices.'));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snap.data!.docs;
          if (docs.isEmpty) {
            return const Center(child: Text('No notices yet.'));
          }

          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: docs.length,
            itemBuilder: (context, i) {
              final doc = docs[i];
              final d = doc.data();
              final subject = (d['subject'] ?? 'Notice').toString();
              final message = (d['message'] ?? '').toString();
              final audience = Audience.label((d['audience'] ?? 'all').toString());
              final slot = (d['billboardSlot'] as num?)?.toInt() ?? 0;
              final onCalendar = (d['eventId'] ?? '').toString().isNotEmpty;

              final badges = [
                if (slot > 0) 'Billboard $slot',
                if (onCalendar) 'On calendar',
              ];

              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  title: Text(
                    subject,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    [
                      if (message.isNotEmpty) message,
                      '$audience  •  ${_time(d['timestamp'])}',
                      if (badges.isNotEmpty) badges.join('  •  '),
                    ].join('\n'),
                  ),
                  isThreeLine: true,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Send push again',
                        icon: const Icon(Icons.notifications_active_outlined),
                        onPressed: () => _resend(doc.id),
                      ),
                      IconButton(
                        tooltip: 'Delete',
                        icon: const Icon(Icons.delete_outline, color: Colors.red),
                        onPressed: () => _delete(doc),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}