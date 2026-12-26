import 'package:carousel_slider/carousel_slider.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:shallara/shared/billboards.dart';

// The school's billboard carousel. Always three slides.
// Empty slots show that slot's default picture.
class BannerCarousel extends StatefulWidget {
  final String role;

  const BannerCarousel({super.key, required this.role});

  @override
  State<BannerCarousel> createState() => _BannerCarouselState();
}

class _BannerCarouselState extends State<BannerCarousel> {
  // Created once so rebuilds don't re-subscribe to Firestore.
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _boards =
  FirebaseFirestore.instance.collection('billboards').snapshots();

  int _index = 0;

  void _open(Billboard b) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(b.title),
        content: Text(b.message.isEmpty ? 'No more details.' : b.message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // 16:9 on any screen, between 160 and 300 px tall.
          final height = (constraints.maxWidth * 9 / 16).clamp(160.0, 300.0).toDouble();

          return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _boards,
            builder: (context, snap) {
              final boards = billboardsBySlot(snap.data);
              final current = _index.clamp(0, billboardSlots.length - 1).toInt();

              return Column(
                children: [
                  CarouselSlider.builder(
                    itemCount: billboardSlots.length,
                    itemBuilder: (context, i, _) {
                      final slot = billboardSlots[i];
                      final b = boards[slot];
                      final visible = (b != null && b.showsFor(widget.role)) ? b : null;
                      return BillboardSlide(
                        slot: slot,
                        board: visible,
                        onTap: visible == null ? null : () => _open(visible),
                      );
                    },
                    options: CarouselOptions(
                      height: height,
                      viewportFraction: 1,
                      autoPlay: true,
                      autoPlayInterval: const Duration(seconds: 4),
                      autoPlayAnimationDuration: const Duration(milliseconds: 600),
                      onPageChanged: (i, _) => setState(() => _index = i),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < billboardSlots.length; i++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          width: i == current ? 16 : 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: i == current ? Colors.teal : Colors.teal.shade100,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                    ],
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}