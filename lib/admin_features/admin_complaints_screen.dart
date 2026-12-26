import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shallara/shared/complaint_model.dart';

class AdminComplaintsScreen extends StatefulWidget {
  const AdminComplaintsScreen({super.key});

  @override
  State<AdminComplaintsScreen> createState() => _AdminComplaintsScreenState();
}

class _AdminComplaintsScreenState extends State<AdminComplaintsScreen> {
  // Created once so rebuilds don't re-subscribe to Firestore.
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _all = FirebaseFirestore.instance
      .collection('complaints')
      .orderBy('timestamp', descending: true)
      .snapshots();

  String _filter = 'open'; // open, resolved, all

  bool _matches(Complaint c) => switch (_filter) {
    'open' => !c.isResolved,
    'resolved' => c.isResolved,
    _ => true,
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Complaints'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'open', label: Text('Open')),
                ButtonSegment(value: 'resolved', label: Text('Resolved')),
                ButtonSegment(value: 'all', label: Text('All')),
              ],
              selected: {_filter},
              onSelectionChanged: (s) => setState(() => _filter = s.first),
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _all,
              builder: (context, snap) {
                if (snap.hasError) {
                  return const Center(child: Text('Could not load complaints.'));
                }
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final items = snap.data!.docs
                    .map(Complaint.fromDoc)
                    .where(_matches)
                    .toList();

                if (items.isEmpty) {
                  return const Center(child: Text('Nothing here.'));
                }

                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: items.length,
                  itemBuilder: (context, i) {
                    final c = items[i];
                    final open = !c.isResolved;

                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => _AdminComplaintDetail(initial: c),
                          ),
                        ),
                        leading: CircleAvatar(
                          backgroundColor:
                          (open ? Colors.orange : Colors.green).withOpacity(0.12),
                          child: Icon(
                            open ? Icons.report_problem_outlined : Icons.task_alt,
                            color: open ? Colors.orange : Colors.green,
                          ),
                        ),
                        title: Text(
                          c.subject,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          '${roleLabel(c.senderRole)} • ${c.senderName}\n'
                              '${dateLabel(c.sentAt)}',
                        ),
                        isThreeLine: true,
                        trailing: const Icon(Icons.chevron_right),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _AdminComplaintDetail extends StatefulWidget {
  final Complaint initial;

  const _AdminComplaintDetail({required this.initial});

  @override
  State<_AdminComplaintDetail> createState() => _AdminComplaintDetailState();
}

class _AdminComplaintDetailState extends State<_AdminComplaintDetail> {
  final _responseController = TextEditingController();
  final _uid = FirebaseAuth.instance.currentUser?.uid ?? '';

  // Streams the live document so status changes show without going back.
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _doc = FirebaseFirestore.instance
      .collection('complaints')
      .doc(widget.initial.id)
      .snapshots();

  bool _busy = false;
  bool _loadedResponse = false;

  @override
  void dispose() {
    _responseController.dispose();
    super.dispose();
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _update(Map<String, dynamic> data, String done) async {
    setState(() => _busy = true);
    try {
      await FirebaseFirestore.instance
          .collection('complaints')
          .doc(widget.initial.id)
          .update(data);
      if (!mounted) return;
      _snack(done);
    } catch (e) {
      if (!mounted) return;
      _snack('Could not save: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveResponse() => _update({
    'response': _responseController.text.trim(),
    'respondedBy': _uid,
    'respondedAt': FieldValue.serverTimestamp(),
  }, 'Response saved.');

  Future<void> _markResolved() => _update({
    'response': _responseController.text.trim(),
    'status': complaintResolved,
    'resolvedBy': _uid,
    'resolvedAt': FieldValue.serverTimestamp(),
  }, 'Marked resolved.');

  Future<void> _reopen() => _update({
    'status': complaintOpen,
    'resolvedBy': FieldValue.delete(),
    'resolvedAt': FieldValue.delete(),
  }, 'Complaint reopened.');

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete complaint?'),
        content: const Text('This removes it for the sender too.'),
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
    if (ok != true || !mounted) return;

    try {
      await FirebaseFirestore.instance
          .collection('complaints')
          .doc(widget.initial.id)
          .delete();
      if (!mounted) return;
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      _snack('Could not delete: $e');
    }
  }

  Widget _section(String title, String body) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(color: Colors.teal, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        Text(body, style: const TextStyle(fontSize: 15, height: 1.4)),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Complaint'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Delete',
            icon: const Icon(Icons.delete_outline),
            onPressed: _busy ? null : _delete,
          ),
        ],
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _doc,
        builder: (context, snap) {
          if (snap.hasError) {
            return const Center(child: Text('Could not load this complaint.'));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (!snap.data!.exists) {
            return const Center(child: Text('This complaint was deleted.'));
          }

          final c = Complaint.fromDoc(snap.data!);

          // Fill the response box once, so live updates don't wipe typing.
          if (!_loadedResponse) {
            _responseController.text = c.response;
            _loadedResponse = true;
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                c.subject,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                '${roleLabel(c.senderRole)} • ${c.senderName}  •  ${dateLabel(c.sentAt)}',
                style: const TextStyle(color: Colors.black54),
              ),
              const SizedBox(height: 4),
              Text(
                c.isResolved
                    ? 'Resolved ${dateLabel(c.resolvedAt)}'
                    : 'Open',
                style: TextStyle(
                  color: c.isResolved ? Colors.green : Colors.orange,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 18),
              _section('Message', c.message),
              const Text(
                'Your response',
                style: TextStyle(color: Colors.teal, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _responseController,
                maxLines: 5,
                maxLength: 2000,
                decoration: const InputDecoration(
                  hintText: 'Write a reply the sender will see',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: _busy ? null : _saveResponse,
                child: const Text('Save response'),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: _busy
                      ? null
                      : (c.isResolved ? _reopen : _markResolved),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: c.isResolved ? Colors.orange : Colors.teal,
                    foregroundColor: Colors.white,
                  ),
                  icon: Icon(c.isResolved ? Icons.replay : Icons.task_alt),
                  label: Text(c.isResolved ? 'Reopen' : 'Mark resolved'),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}