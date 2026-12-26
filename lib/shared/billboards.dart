import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:shallara/shared/notice_audience.dart';

// The three billboard slots on every carousel.
const billboardSlots = [1, 2, 3];

// Picture shown on a slot when it is empty or has no photo of its own.
const billboardDefaults = {
  1: 'assets/explore.jpg',
  2: 'assets/banner.jpg',
  3: 'assets/shallara_logo.png',
};

class Billboard {
  final int slot;
  final String title;
  final String message;
  final String audience;
  final String noticeId;
  final String eventId;
  final Uint8List? image;
  final DateTime? postedAt;

  const Billboard({
    required this.slot,
    this.title = '',
    this.message = '',
    this.audience = Audience.all,
    this.noticeId = '',
    this.eventId = '',
    this.image,
    this.postedAt,
  });

  factory Billboard.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};

    Uint8List? image;
    final b64 = d['imageBase64'];
    if (b64 is String && b64.isNotEmpty) {
      try {
        image = base64Decode(b64);
      } catch (_) {
        image = null;
      }
    }

    final ts = d['postedAt'];
    return Billboard(
      slot: int.tryParse(doc.id) ?? 0,
      title: (d['title'] ?? '').toString(),
      message: (d['message'] ?? '').toString(),
      audience: (d['audience'] ?? Audience.all).toString(),
      noticeId: (d['noticeId'] ?? '').toString(),
      eventId: (d['eventId'] ?? '').toString(),
      image: image,
      postedAt: ts is Timestamp ? ts.toDate() : null,
    );
  }

  // Admins see every billboard. Others see the ones meant for their role.
  bool showsFor(String role) =>
      role == 'admin' ||
          audience == Audience.all ||
          audience == audienceForRole(role);
}

Map<int, Billboard> billboardsBySlot(QuerySnapshot<Map<String, dynamic>>? snap) {
  final out = <int, Billboard>{};
  for (final d in snap?.docs ?? const <QueryDocumentSnapshot<Map<String, dynamic>>>[]) {
    final b = Billboard.fromDoc(d);
    if (billboardSlots.contains(b.slot)) out[b.slot] = b;
  }
  return out;
}

// One billboard. Shows the slot's default picture when there is no billboard.
class BillboardSlide extends StatelessWidget {
  final int slot;
  final Billboard? board;
  final VoidCallback? onTap;

  const BillboardSlide({super.key, required this.slot, this.board, this.onTap});

  @override
  Widget build(BuildContext context) {
    final b = board;
    final defaultAsset = billboardDefaults[slot] ?? billboardDefaults[1]!;
    final hasPhoto = b?.image != null;
    final hasText = b != null && b.title.isNotEmpty;

    final Widget background;
    if (hasPhoto) {
      background = Image.memory(b!.image!, fit: BoxFit.cover, gaplessPlayback: true);
    } else if (defaultAsset.endsWith('shallara_logo.png')) {
      background = ColoredBox(
        color: Colors.white,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Image.asset(defaultAsset, fit: BoxFit.contain),
        ),
      );
    } else {
      background = Image.asset(defaultAsset, fit: BoxFit.cover);
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: GestureDetector(
        onTap: hasText ? onTap : null,
        child: Stack(
          fit: StackFit.expand,
          children: [
            background,
            if (hasText) ...[
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.black87, Colors.transparent],
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      b!.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (b.message.isNotEmpty)
                      Text(
                        b.message,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white70, fontSize: 13),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}