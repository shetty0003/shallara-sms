import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shallara/shared/billboards.dart';
import 'package:shallara/shared/notice_audience.dart';
import 'package:shallara/shared/push_service.dart';

const _maxPhotoBytes = 700000;

class PostNoticeSheet extends StatefulWidget {
  // Set when posting from a billboard, so that billboard is preselected.
  final int? presetSlot;

  const PostNoticeSheet({super.key, this.presetSlot});

  @override
  State<PostNoticeSheet> createState() => _PostNoticeSheetState();
}

class _PostNoticeSheetState extends State<PostNoticeSheet> {
  final _db = FirebaseFirestore.instance;
  final _subject = TextEditingController();
  final _message = TextEditingController();

  int? _slot;
  String _audience = Audience.all;
  Uint8List? _photo;
  bool _push = true;
  bool _sending = false;
  String? _error;
  Map<int, Billboard> _boards = {};

  static const _quick = [
    'No School Today',
    'Early Dismissal',
    'Holiday Notice',
    'PTA Meeting',
  ];

  @override
  void initState() {
    super.initState();
    _slot = widget.presetSlot;
    _loadBoards();
  }

  @override
  void dispose() {
    _subject.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _loadBoards() async {
    try {
      final snap = await _db.collection('billboards').get();
      if (mounted) setState(() => _boards = billboardsBySlot(snap));
    } catch (_) {
      // The sheet still works. It just can't say what a billboard replaces.
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _pickPhoto() async {
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1000,
        maxHeight: 1000,
        imageQuality: 70,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      if (bytes.length > _maxPhotoBytes) {
        setState(() => _error = 'That photo is too large. Choose a smaller one.');
        return;
      }
      setState(() {
        _photo = bytes;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not open the photo: $e');
    }
  }

  // Asks whether to add this to the calendar.
  // Returns the date and time if yes, or null if no (or if the pickers are cancelled).
  Future<DateTime?> _askCalendar() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Put this on the calendar?'),
        content: const Text('If yes, it also becomes an event on the school calendar.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('No'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Yes'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return null;

    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 2),
    );
    if (date == null || !mounted) return null;

    final time = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 9, minute: 0),
    );
    if (time == null) return null;

    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  void _preview() {
    final subject = _subject.text.trim();
    final sample = Billboard(
      slot: _slot ?? 1,
      title: subject.isEmpty ? 'Your title here' : subject,
      message: _message.text.trim(),
      audience: _audience,
      image: _photo,
    );

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Billboard preview'),
        content: SizedBox(
          width: double.maxFinite,
          height: 170,
          child: BillboardSlide(slot: _slot ?? 1, board: sample),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _send() async {
    final subject = _subject.text.trim();
    final uid = FirebaseAuth.instance.currentUser?.uid;

    if (subject.isEmpty) {
      setState(() => _error = 'Enter a subject.');
      return;
    }
    if (uid == null) {
      setState(() => _error = 'You are not signed in.');
      return;
    }

    setState(() {
      _sending = true;
      _error = null;
    });

    try {
      // Ask about the calendar before writing anything.
      final calendarAt = await _askCalendar();
      if (!mounted) return;

      final me = await _db.collection('users').doc(uid).get();
      final name =
      '${me.data()?['firstName'] ?? ''} ${me.data()?['lastName'] ?? ''}'.trim();
      final senderName = name.isEmpty ? 'School Admin' : name;
      final message = _message.text.trim();

      final noticeRef = _db.collection('notices').doc();
      final eventRef = calendarAt == null ? null : _db.collection('events').doc();

      final batch = _db.batch();

      batch.set(noticeRef, {
        'subject': subject,
        'message': message,
        'audience': _audience,
        'carousels': <String>[],
        'billboardSlot': _slot ?? 0,
        if (eventRef != null) 'eventId': eventRef.id,
        'senderId': uid,
        'senderName': senderName,
        'timestamp': FieldValue.serverTimestamp(),
      });

      if (eventRef != null && calendarAt != null) {
        batch.set(eventRef, {
          'title': subject,
          'description': message,
          'location': '',
          'audience': _audience,
          'date': Timestamp.fromDate(calendarAt),
          'createdBy': uid,
          'createdByName': senderName,
          'createdAt': FieldValue.serverTimestamp(),
          'fromNoticeId': noticeRef.id,
        });
      }

      final slot = _slot;
      if (slot != null) {
        // Set replaces the whole billboard. Leaving out imageBase64 clears the old photo.
        batch.set(_db.collection('billboards').doc('$slot'), {
          'slot': slot,
          'title': subject,
          'message': message,
          'audience': _audience,
          'noticeId': noticeRef.id,
          'eventId': eventRef?.id ?? '',
          'postedAt': FieldValue.serverTimestamp(),
          'postedBy': uid,
          if (_photo != null) 'imageBase64': base64Encode(_photo!),
        });
      }

      await batch.commit();

      final messenger = ScaffoldMessenger.of(context);
      final sendPush = _push;
      Navigator.pop(context, true);

      messenger.showSnackBar(
        SnackBar(
          content: Text(
            slot == null ? 'Notice posted.' : 'Posted to billboard $slot.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );

      if (sendPush) {
        // Runs in the background so the admin isn't kept waiting.
        PushService.notify('notice', noticeRef.id).then((err) {
          messenger.showSnackBar(
            SnackBar(
              content: Text(err ?? 'Push sent.'),
              behavior: SnackBarBehavior.floating,
            ),
          );
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = 'Could not post: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final existing = _slot == null ? null : _boards[_slot];

    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Post a notice',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final q in _quick)
                  ActionChip(
                    label: Text(q),
                    onPressed: () => setState(() => _subject.text = q),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _subject,
              decoration: const InputDecoration(
                labelText: 'Subject',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _message,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Message (optional)',
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 16),
            const Text('Billboard', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('None'),
                  selected: _slot == null,
                  onSelected: (_) => setState(() => _slot = null),
                ),
                for (final s in billboardSlots)
                  ChoiceChip(
                    label: Text('Billboard $s'),
                    selected: _slot == s,
                    onSelected: (_) => setState(() => _slot = s),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              _slot == null
                  ? 'Only appears in the notices list. The carousel is not changed.'
                  : existing == null
                  ? 'Billboard $_slot is empty. This takes it.'
                  : 'Replaces "${existing.title}" on billboard $_slot.',
              style: const TextStyle(fontSize: 12, color: Colors.black54),
            ),

            const SizedBox(height: 12),
            Row(
              children: [
                if (_photo != null) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.memory(_photo!, width: 64, height: 40, fit: BoxFit.cover),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(
                    _photo == null
                        ? 'No photo: the billboard uses its default picture.'
                        : 'Background photo chosen.',
                    style: const TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                ),
                TextButton(
                  onPressed: _sending ? null : _pickPhoto,
                  child: Text(_photo == null ? 'Add photo' : 'Change'),
                ),
                if (_photo != null)
                  IconButton(
                    tooltip: 'Remove photo',
                    icon: const Icon(Icons.clear),
                    onPressed: () => setState(() => _photo = null),
                  ),
              ],
            ),

            const SizedBox(height: 12),
            const Text('Who sees it', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final a in Audience.options)
                  ChoiceChip(
                    label: Text(Audience.label(a)),
                    selected: _audience == a,
                    onSelected: (_) => setState(() => _audience = a),
                  ),
              ],
            ),

            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Send a push notification'),
              value: _push,
              onChanged: (v) => setState(() => _push = v),
            ),

            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: Colors.red)),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _preview,
                    icon: const Icon(Icons.visibility),
                    label: const Text('Preview'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _sending ? null : _send,
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.teal),
                    icon: _sending
                        ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                        : const Icon(Icons.send, color: Colors.white),
                    label: const Text('Post', style: TextStyle(color: Colors.white)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}