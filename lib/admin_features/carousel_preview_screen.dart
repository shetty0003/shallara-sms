import 'package:flutter/material.dart';
import 'package:shallara/shared/banner_carousel.dart';

class CarouselPreviewScreen extends StatefulWidget {
  const CarouselPreviewScreen({super.key});

  @override
  State<CarouselPreviewScreen> createState() => _CarouselPreviewScreenState();
}

class _CarouselPreviewScreenState extends State<CarouselPreviewScreen> {
  String _role = 'student';

  static const _short = {
    'student': 'Student',
    'parent': 'Parent',
    'staff': 'Staff',
    'admin': 'Admin',
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Carousel Preview'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'See the carousel the way each dashboard shows it. Empty carousels '
                'show the Shallara images.',
            style: TextStyle(color: Colors.black54),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in _short.entries)
                ChoiceChip(
                  label: Text(e.value),
                  selected: _role == e.key,
                  onSelected: (_) => setState(() => _role = e.key),
                ),
            ],
          ),
          const SizedBox(height: 16),
          BannerCarousel(key: ValueKey(_role), role: _role),
        ],
      ),
    );
  }
}