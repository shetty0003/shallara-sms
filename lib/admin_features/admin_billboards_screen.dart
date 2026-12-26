import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shallara/admin_features/post_notice_sheet.dart';
import 'package:shallara/shared/billboards.dart';
import 'package:shallara/shared/notice_audience.dart';

const _maxPhotoBytes = 700000;

class AdminBillboardsScreen extends StatefulWidget {
  const AdminBillboardsScreen({super.key});

  @override
  State<AdminBillboardsScreen> createState() => _AdminBillboardsScreenState();
}

class _AdminBillboardsScreenState extends State<AdminBillboardsScreen> {
  final _db = FirebaseFirestore.instance;

  // Created once so rebuilds don't re-subscribe to Firestore.
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _boards =
  _db.collection('billboards').snapshots();

  bool _busy = false;

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  DocumentReference<Map<String, dynamic>> _ref(int slot) =>
      _db.collection('billboards').doc('$slot');

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      _snack(done);
    } catch (e) {
      _snack('Could not save: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _post(int slot) async {
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => PostNoticeSheet(presetSlot: slot),
    );
  }

  Future<void> _takeDown(int slot) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Take down billboard $slot?'),
        content: const Text(
          'The slot shows its default picture until you post something new. '
              'The notice stays in the list.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Take down', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _run(() => _ref(slot).delete(), 'Billboard $slot taken down.');
  }

  Future<void> _setPhoto(int slot) async {
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1000,
        maxHeight: 1000,
        imageQuality: 70,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.length > _maxPhotoBytes) {
        _snack('That photo is too large. Choose a smaller one.');
        return;
      }
      await _run(
            () => _ref(slot).update({'imageBase64': base64Encode(bytes)}),
        'Photo set for billboard $slot.',
      );
    } catch (e) {
      _snack('Could not open the photo: $e');
    }
  }

  Future<void> _removePhoto(int slot) => _run(
        () => _ref(slot).update({'imageBase64': FieldValue.delete()}),
    'Photo removed. Billboard $slot uses its default picture.',
  );

  String _describe(Billboard b) {
    final photo = b.image == null ? 'default picture' : 'own photo';
    final when = b.postedAt == null
        ? ''
        : ' · posted ${b.postedAt!.day}/${b.postedAt!.month}/${b.postedAt!.year}';
    return 'Shown to ${Audience.label(b.audience)} · $photo$when';
  }

  Widget _card(int slot, Billboard? b) {
    final live = b != null;

    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Billboard $slot',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: (live ? Colors.green : Colors.grey).withOpacity(0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    live ? 'Live' : 'Empty',
                    style: TextStyle(
                      color: live ? Colors.green : Colors.grey.shade700,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            AspectRatio(
              aspectRatio: 16 / 9,
              child: BillboardSlide(slot: slot, board: b),
            ),
            const SizedBox(height: 8),
            Text(
              live ? _describe(b) : 'Showing the default picture.',
              style: const TextStyle(fontSize: 12, color: Colors.black54),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                FilledButton.icon(
                  onPressed: _busy ? null : () => _post(slot),
                  icon: const Icon(Icons.campaign),
                  label: Text(live ? 'Replace' : 'Post here'),
                ),
                if (b != null) ...[
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _setPhoto(slot),
                    icon: const Icon(Icons.photo_outlined),
                    label: Text(b.image == null ? 'Add photo' : 'Change photo'),
                  ),
                  if (b.image != null)
                    TextButton(
                      onPressed: _busy ? null : () => _removePhoto(slot),
                      child: const Text('Remove photo'),
                    ),
                  TextButton.icon(
                    onPressed: _busy ? null : () => _takeDown(slot),
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    label: const Text('Take down', style: TextStyle(color: Colors.red)),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Billboards'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _boards,
        builder: (context, snap) {
          if (snap.hasError) {
            return const Center(child: Text('Could not load billboards.'));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final boards = billboardsBySlot(snap.data);

          return ListView(
            padding: const EdgeInsets.all(12),
            children: [
              const Text(
                'The carousel always shows three billboards. Post to one to replace it, '
                    'take it down to show the default picture, or add a background photo.',
                style: TextStyle(color: Colors.black54),
              ),
              const SizedBox(height: 12),
              for (final s in billboardSlots) _card(s, boards[s]),
            ],
          );
        },
      ),
    );
  }
}