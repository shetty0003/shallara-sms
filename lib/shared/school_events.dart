import 'package:cloud_firestore/cloud_firestore.dart';

DateTime dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

class SchoolEvent {
  final String id;
  final String title;
  final String description;
  final String location;
  final DateTime start;
  final DateTime? end;
  final String audience;
  final String createdByName;
  final Map<String, dynamic> raw;

  const SchoolEvent({
    required this.id,
    required this.title,
    required this.description,
    required this.location,
    required this.start,
    required this.end,
    required this.audience,
    required this.createdByName,
    required this.raw,
  });

  // Returns null for a document without a valid date, so it is skipped.
  static SchoolEvent? fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data();
    final start = d['date'];
    if (start is! Timestamp) return null;

    final end = d['endDate'];
    return SchoolEvent(
      id: doc.id,
      title: (d['title'] ?? 'Event').toString(),
      description: (d['description'] ?? '').toString(),
      location: (d['location'] ?? '').toString(),
      start: start.toDate(),
      end: end is Timestamp ? end.toDate() : null,
      audience: (d['audience'] ?? 'all').toString(),
      createdByName: (d['createdByName'] ?? '').toString(),
      raw: d,
    );
  }

  // True when the event covers this calendar day, including multi-day events.
  bool onDay(DateTime day) {
    final s = dayOnly(start);
    final e = dayOnly(end ?? start);
    final x = dayOnly(day);
    return !x.isBefore(s) && !x.isAfter(e);
  }

  static String dateText(DateTime d) => '${d.day}/${d.month}/${d.year}';

  static String timeText(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  String get whenText => end == null
      ? '${dateText(start)}  ${timeText(start)}'
      : '${dateText(start)} – ${dateText(end!)}';
}