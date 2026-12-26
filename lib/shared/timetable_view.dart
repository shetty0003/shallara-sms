import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shallara/shared/timetable_model.dart';

class _Entry {
  final Period p;
  final String className;

  const _Entry(this.p, this.className);
}

class TimetableView extends StatefulWidget {
  // Set by a class teacher to see their whole class. Leave null for
  // students (their own class) and subject teachers (their own periods).
  final String? classId;

  const TimetableView({super.key, this.classId});

  @override
  State<TimetableView> createState() => _TimetableViewState();
}

class _TimetableViewState extends State<TimetableView> {
  final _db = FirebaseFirestore.instance;
  final _uid = FirebaseAuth.instance.currentUser?.uid ?? '';

  bool _loading = true;
  String? _error;
  String _role = '';
  Stream<QuerySnapshot<Map<String, dynamic>>>? _stream;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final me = await _db.collection('users').doc(_uid).get();
      final d = me.data() ?? {};
      final role = (d['role'] ?? '').toString();
      final ownClass = (d['classId'] ?? '').toString();

      Query<Map<String, dynamic>>? query;

      if (widget.classId != null || role == 'student') {
        final classId = widget.classId ?? ownClass;
        if (classId.isNotEmpty) {
          query = _db
              .collection('timetables')
              .where('classId', isEqualTo: classId)
              .where('published', isEqualTo: true);
        }
      } else if (role == 'staff') {
        query = _db
            .collection('timetables')
            .where('teacherUids', arrayContains: _uid)
            .where('published', isEqualTo: true);
      }

      if (!mounted) return;
      setState(() {
        _role = role;
        _stream = query?.snapshots();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load the timetable: $e';
        _loading = false;
      });
    }
  }

  static Widget _header(String text) => Padding(
    padding: const EdgeInsets.all(8),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.teal),
    ),
  );

  static Widget _timeCell(String slot) => Padding(
    padding: const EdgeInsets.all(6),
    child: Text(
      slot.replaceFirst('-', '\n'),
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
    ),
  );

  static Widget _periodCell(List<_Entry> items, bool teacherMode) => Container(
    constraints: const BoxConstraints(minHeight: 64),
    padding: const EdgeInsets.all(6),
    color: items.isEmpty ? null : Colors.teal.withOpacity(0.06),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final e in items) ...[
          Text(
            e.p.subject,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
          ),
          Text(
            teacherMode ? e.className : e.p.teacherName,
            style: const TextStyle(fontSize: 11, color: Colors.black54),
          ),
          if (e.p.room.isNotEmpty)
            Text(
              'Room ${e.p.room}',
              style: const TextStyle(fontSize: 11, color: Colors.black54),
            ),
          const SizedBox(height: 4),
        ],
      ],
    ),
  );

  Widget _grid(List<_Entry> entries, bool teacherMode) {
    // Unique time slots, in order of start time.
    final slotStart = <String, int>{};
    for (final e in entries) {
      slotStart.putIfAbsent('${e.p.start}-${e.p.end}', () => e.p.startMin);
    }
    final slots = slotStart.keys.toList()
      ..sort((a, b) => slotStart[a]!.compareTo(slotStart[b]!));

    // Periods keyed by day index and slot.
    final cells = <String, List<_Entry>>{};
    for (final e in entries) {
      cells
          .putIfAbsent('${e.p.dayIndex}|${e.p.start}-${e.p.end}', () => [])
          .add(e);
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.all(12),
      child: SingleChildScrollView(
        child: Table(
          border: TableBorder.all(color: Colors.grey.shade300),
          defaultColumnWidth: const FixedColumnWidth(128),
          columnWidths: const <int, TableColumnWidth>{0: FixedColumnWidth(76)},
          children: [
            TableRow(
              decoration: BoxDecoration(color: Colors.teal.shade50),
              children: [
                _header('Time'),
                for (final d in timetableDays) _header(d),
              ],
            ),
            for (final slot in slots)
              TableRow(
                children: [
                  _timeCell(slot),
                  for (var i = 0; i < timetableDays.length; i++)
                    _periodCell(cells['$i|$slot'] ?? const [], teacherMode),
                ],
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(_error!, textAlign: TextAlign.center),
        ),
      );
    }

    final stream = _stream;
    if (stream == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'No timetable is available for your account yet.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    final teacherMode = widget.classId == null && _role == 'staff';

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: stream,
      builder: (context, snap) {
        if (snap.hasError) {
          return const Center(child: Text('Could not load the timetable.'));
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final entries = <_Entry>[];
        for (final doc in snap.data!.docs) {
          final t = ClassTimetable.fromDoc(doc);
          for (final p in t.periods) {
            if (p.dayIndex < 0) continue;
            if (teacherMode && p.teacherUid != _uid) continue;
            entries.add(_Entry(p, t.className));
          }
        }

        if (entries.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('No periods published yet.', textAlign: TextAlign.center),
            ),
          );
        }

        return _grid(entries, teacherMode);
      },
    );
  }
}