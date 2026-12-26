import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shallara/shared/notice_audience.dart';
import 'package:shallara/shared/school_events.dart';
import 'package:shallara/shared/push_service.dart';

class AdminEventsScreen extends StatefulWidget {
  const AdminEventsScreen({super.key});

  @override
  State<AdminEventsScreen> createState() => _AdminEventsScreenState();
}

class _AdminEventsScreenState extends State<AdminEventsScreen> {
  // Created once so rebuilds don't re-subscribe to Firestore.
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _events = FirebaseFirestore.instance
      .collection('events')
      .orderBy('date', descending: true)
      .snapshots();

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _open(SchoolEvent? existing) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => EventFormScreen(existing: existing)),
    );
  }

  Future<void> _delete(SchoolEvent e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete event?'),
        content: Text('"${e.title}" will be removed for everyone.'),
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
      await FirebaseFirestore.instance.collection('events').doc(e.id).delete();
      if (!mounted) return;
      _snack('Event deleted.');
    } catch (err) {
      if (!mounted) return;
      _snack('Could not delete: $err');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Manage Events'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _open(null),
        backgroundColor: Colors.teal,
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text('Add event', style: TextStyle(color: Colors.white)),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _events,
        builder: (context, snap) {
          if (snap.hasError) {
            return const Center(child: Text('Could not load events.'));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final events = snap.data!.docs
              .map(SchoolEvent.fromDoc)
              .whereType<SchoolEvent>()
              .toList();

          if (events.isEmpty) {
            return const Center(child: Text('No events yet. Tap Add event.'));
          }

          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
            itemCount: events.length,
            itemBuilder: (context, i) {
              final e = events[i];
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  onTap: () => _open(e),
                  leading: const Icon(Icons.event, color: Colors.teal),
                  title: Text(
                    e.title,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    [
                      e.whenText,
                      if (e.location.isNotEmpty) e.location,
                      Audience.label(e.audience),
                    ].join('\n'),
                  ),
                  isThreeLine: true,
                  trailing: IconButton(
                    tooltip: 'Delete',
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    onPressed: () => _delete(e),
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

class EventFormScreen extends StatefulWidget {
  final SchoolEvent? existing;

  const EventFormScreen({super.key, this.existing});

  @override
  State<EventFormScreen> createState() => _EventFormScreenState();
}

class _EventFormScreenState extends State<EventFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.existing?.title ?? '');
  late final _description = TextEditingController(text: widget.existing?.description ?? '');
  late final _location = TextEditingController(text: widget.existing?.location ?? '');

  late DateTime _start = widget.existing?.start ?? _defaultStart();
  DateTime? _end;
  late String _audience = widget.existing?.audience ?? Audience.all;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _end = widget.existing?.end;
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _location.dispose();
    super.dispose();
  }

  static DateTime _defaultStart() {
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    return DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 9);
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  // Date first, then time. Returns null if the admin cancels either.
  Future<DateTime?> _pickDateTime(DateTime initial) async {
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2040),
    );
    if (date == null || !mounted) return null;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null) return null;

    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_end != null && _end!.isBefore(_start)) {
      _snack('The end must be after the start.');
      return;
    }

    setState(() => _saving = true);
    try {
      final db = FirebaseFirestore.instance;
      final existing = widget.existing;

      final fields = <String, dynamic>{
        'title': _title.text.trim(),
        'description': _description.text.trim(),
        'location': _location.text.trim(),
        'audience': _audience,
        'date': Timestamp.fromDate(_start),
      };

      if (existing == null) {
        final uid = FirebaseAuth.instance.currentUser?.uid;
        if (uid == null) throw StateError('You are not signed in.');

        final me = await db.collection('users').doc(uid).get();
        final name =
        '${me.data()?['firstName'] ?? ''} ${me.data()?['lastName'] ?? ''}'.trim();

        final ref = await db.collection('events').add({
          ...fields,
          if (_end != null) 'endDate': Timestamp.fromDate(_end!),
          'createdBy': uid,
          'createdByName': name.isEmpty ? 'School Admin' : name,
          'createdAt': FieldValue.serverTimestamp(),
        });

        final pushErr = await PushService.notify('event', ref.id);
        if (pushErr != null) _snack('Event saved, but $pushErr');
      } else {
        await db.collection('events').doc(existing.id).update({
          ...fields,
          // update() can remove a field; add() cannot.
          'endDate': _end == null ? FieldValue.delete() : Timestamp.fromDate(_end!),
        });
      }

      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      _snack('Could not save: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.existing != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(editing ? 'Edit event' : 'New event'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _title,
              decoration: const InputDecoration(
                labelText: 'Title',
                border: OutlineInputBorder(),
              ),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter a title' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _description,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Description (optional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _location,
              decoration: const InputDecoration(
                labelText: 'Location (optional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.schedule, color: Colors.teal),
              title: const Text('Starts'),
              subtitle: Text(
                '${SchoolEvent.dateText(_start)}  ${SchoolEvent.timeText(_start)}',
              ),
              trailing: TextButton(
                onPressed: _saving
                    ? null
                    : () async {
                  final picked = await _pickDateTime(_start);
                  if (picked != null) setState(() => _start = picked);
                },
                child: const Text('Change'),
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.schedule_outlined, color: Colors.teal),
              title: const Text('Ends (optional)'),
              subtitle: Text(
                _end == null
                    ? 'Single event'
                    : '${SchoolEvent.dateText(_end!)}  ${SchoolEvent.timeText(_end!)}',
              ),
              trailing: Wrap(
                children: [
                  TextButton(
                    onPressed: _saving
                        ? null
                        : () async {
                      final picked = await _pickDateTime(_end ?? _start);
                      if (picked != null) setState(() => _end = picked);
                    },
                    child: Text(_end == null ? 'Add' : 'Change'),
                  ),
                  if (_end != null)
                    IconButton(
                      tooltip: 'Remove end',
                      icon: const Icon(Icons.clear),
                      onPressed: _saving ? null : () => setState(() => _end = null),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Who should see this?',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final a in Audience.options)
                  ChoiceChip(
                    label: Text(Audience.label(a)),
                    selected: _audience == a,
                    onSelected: _saving ? null : (_) => setState(() => _audience = a),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            SizedBox(
              height: 48,
              child: ElevatedButton(
                onPressed: _saving ? null : _save,
                style: ElevatedButton.styleFrom(backgroundColor: Colors.teal),
                child: _saving
                    ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
                    : Text(
                  editing ? 'Save changes' : 'Create event',
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}