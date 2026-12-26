import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shallara/shared/complaint_model.dart';

class MyComplaintsScreen extends StatefulWidget {
  const MyComplaintsScreen({super.key});

  @override
  State<MyComplaintsScreen> createState() => _MyComplaintsScreenState();
}

class _MyComplaintsScreenState extends State<MyComplaintsScreen> {
  final _uid = FirebaseAuth.instance.currentUser?.uid ?? '';

  // Created once so rebuilds don't re-subscribe to Firestore.
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _mine = FirebaseFirestore.instance
      .collection('complaints')
      .where('senderId', isEqualTo: _uid)
      .snapshots();

  Future<void> _newComplaint() async {
    final sent = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const _NewComplaintScreen()),
    );
    if (sent == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Complaint sent. You'll see the school's response here."),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Complaints'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _newComplaint,
        backgroundColor: Colors.teal,
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text('New complaint', style: TextStyle(color: Colors.white)),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _mine,
        builder: (context, snap) {
          if (snap.hasError) {
            return const Center(child: Text('Could not load your complaints.'));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final items = snap.data!.docs.map(Complaint.fromDoc).toList()..sort(byNewest);

          if (items.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No complaints yet. Tap New complaint to tell the school about a problem.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
            itemCount: items.length,
            itemBuilder: (context, i) => _ComplaintTile(complaint: items[i]),
          );
        },
      ),
    );
  }
}

class _ComplaintTile extends StatelessWidget {
  final Complaint complaint;

  const _ComplaintTile({required this.complaint});

  @override
  Widget build(BuildContext context) {
    final c = complaint;
    final String label;
    final Color color;

    if (c.isResolved) {
      label = 'Resolved';
      color = Colors.green;
    } else if (c.response.isNotEmpty) {
      label = 'Answered';
      color = Colors.blue;
    } else {
      label = 'Open';
      color = Colors.orange;
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => _ComplaintDetail(complaint: c)),
        ),
        title: Text(c.subject, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(
          '${c.message}\n${dateLabel(c.sentAt)}',
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
        ),
        isThreeLine: true,
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: color.withOpacity(0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            label,
            style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ),
      ),
    );
  }
}

class _ComplaintDetail extends StatelessWidget {
  final Complaint complaint;

  const _ComplaintDetail({required this.complaint});

  Widget _section(String title, String body) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(color: Colors.teal, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 6),
        Text(body, style: const TextStyle(fontSize: 15, height: 1.4)),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = complaint;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Complaint'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(c.subject, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(
            'Sent ${dateLabel(c.sentAt)}'
                '${c.isResolved && c.resolvedAt != null ? '  •  Resolved ${dateLabel(c.resolvedAt)}' : ''}',
            style: const TextStyle(color: Colors.black54),
          ),
          const SizedBox(height: 20),
          _section('Your message', c.message),
          _section(
            "School's response",
            c.response.isEmpty ? 'No response yet.' : c.response,
          ),
        ],
      ),
    );
  }
}

class _NewComplaintScreen extends StatefulWidget {
  const _NewComplaintScreen();

  @override
  State<_NewComplaintScreen> createState() => _NewComplaintScreenState();
}

class _NewComplaintScreenState extends State<_NewComplaintScreen> {
  final _formKey = GlobalKey<FormState>();
  final _subject = TextEditingController();
  final _message = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _subject.dispose();
    _message.dispose();
    super.dispose();
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _send() async {
    if (!_formKey.currentState!.validate()) return;

    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      _snack('You are not signed in.');
      return;
    }

    setState(() => _sending = true);
    try {
      final db = FirebaseFirestore.instance;
      final me = await db.collection('users').doc(uid).get();
      final d = me.data() ?? {};
      final role = (d['role'] ?? '').toString();

      if (!['student', 'parent', 'staff'].contains(role)) {
        throw StateError('Your account cannot send complaints.');
      }

      final name = '${d['firstName'] ?? ''} ${d['lastName'] ?? ''}'.trim();

      await db.collection('complaints').add({
        'senderId': uid,
        'senderName': name.isEmpty ? 'Unknown' : name,
        'senderRole': role,
        'subject': _subject.text.trim(),
        'message': _message.text.trim(),
        'status': complaintOpen,
        'response': '',
        'timestamp': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      _snack(e is StateError ? e.message.toString() : 'Could not send: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('New complaint'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _subject,
              maxLength: 100,
              decoration: const InputDecoration(
                labelText: 'Subject',
                border: OutlineInputBorder(),
              ),
              validator: (v) =>
              (v == null || v.trim().isEmpty) ? 'Enter a subject' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _message,
              maxLines: 6,
              maxLength: 2000,
              decoration: const InputDecoration(
                labelText: 'Describe the problem',
                alignLabelWithHint: true,
                border: OutlineInputBorder(),
              ),
              validator: (v) {
                final t = v?.trim() ?? '';
                if (t.length < 10) return 'Write at least 10 characters';
                return null;
              },
            ),
            const SizedBox(height: 8),
            const Text(
              'The school will reply here. Your name is shared with the admin.',
              style: TextStyle(fontSize: 12, color: Colors.black54),
            ),
            const SizedBox(height: 20),
            SizedBox(
              height: 48,
              child: ElevatedButton(
                onPressed: _sending ? null : _send,
                style: ElevatedButton.styleFrom(backgroundColor: Colors.teal),
                child: _sending
                    ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
                    : const Text('Send complaint', style: TextStyle(color: Colors.white)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}