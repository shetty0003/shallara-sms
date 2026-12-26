import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shallara/admin_features/academic_settings_screen.dart';
import 'package:shallara/admin_features/school_directory.dart';
import 'package:shallara/shared/curriculum_model.dart';
import 'package:shallara/shared/timetable_model.dart';

String _fmt(TimeOfDay t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

TimeOfDay? _parse(String hhmm) {
  final m = minutesOf(hhmm);
  if (m < 0) return null;
  return TimeOfDay(hour: m ~/ 60, minute: m % 60);
}

CurriculumRow? _rowNamed(List<CurriculumRow> rows, String subject) {
  for (final r in rows) {
    if (r.subject == subject) return r;
  }
  return null;
}

class AdminTimetableScreen extends StatefulWidget {
  const AdminTimetableScreen({super.key});

  @override
  State<AdminTimetableScreen> createState() => _AdminTimetableScreenState();
}

class _AdminTimetableScreenState extends State<AdminTimetableScreen> {
  final _db = FirebaseFirestore.instance;

  bool _loading = true;
  bool _saving = false;
  String? _error;

  AcademicConfig? _cfg;
  List<SchoolClass> _classes = [];
  SchoolClass? _selected;

  // Subjects and teachers for the selected class's grade.
  List<CurriculumRow> _rows = [];

  List<Period> _periods = [];
  bool _published = false;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final cfg = AcademicConfig.fromMap((await AcademicConfig.docRef.get()).data());
      final classSnap = await _db.collection('classes').get();

      final classes = classSnap.docs.map(SchoolClass.fromDoc).toList()
        ..sort((a, b) {
          final g = gradeNumber(a.grade).compareTo(gradeNumber(b.grade));
          return g != 0 ? g : a.name.compareTo(b.name);
        });

      if (!mounted) return;
      setState(() {
        _cfg = cfg;
        _classes = classes;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load: $e';
        _loading = false;
      });
    }
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  // Problems that stop a timetable being published.
  List<String> get _problems {
    final grade = _selected?.grade ?? 'this grade';
    final out = <String>[];
    for (final p in _periods) {
      final r = _rowNamed(_rows, p.subject);
      if (r == null) {
        out.add('${p.subject} is not in $grade');
      } else if (r.teacherUid.isEmpty) {
        out.add('${p.subject} has no teacher');
      }
    }
    return out.toSet().toList();
  }

  // Refreshes a period's teacher from the curriculum, in case it changed.
  Period _syncPeriod(Period p) {
    final r = _rowNamed(_rows, p.subject);
    if (r == null || r.teacherUid.isEmpty) return p;
    return Period(
      day: p.day,
      start: p.start,
      end: p.end,
      subject: p.subject,
      teacherUid: r.teacherUid,
      teacherName: r.teacherName,
      room: p.room,
    );
  }

  Future<void> _selectClass(SchoolClass c) async {
    final cfg = _cfg;
    if (cfg == null) return;

    setState(() {
      _loading = true;
      _selected = c;
    });

    try {
      final ttSnap = await _db
          .collection('timetables')
          .doc(timetableDocId(c.id, cfg.year, cfg.term))
          .get();
      final curSnap = await _db.collection('curriculum').where('grade', isEqualTo: c.grade).get();

      final t = ttSnap.exists ? ClassTimetable.fromDoc(ttSnap) : null;
      final rows = curSnap.docs.map(CurriculumRow.fromDoc).toList()..sort(compareRows);

      if (!mounted) return;
      setState(() {
        _rows = rows;
        _periods = t?.periods.toList() ?? [];
        _published = t?.published ?? false;
        _dirty = false;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      _snack('Could not load the timetable: $e');
    }
  }

  Future<void> _editPeriod({int? index}) async {
    final c = _selected;
    if (c == null) return;

    final result = await showDialog<Period>(
      context: context,
      builder: (_) => _PeriodDialog(
        grade: c.grade,
        rows: _rows,
        existing: index == null ? null : _periods[index],
        others: _periods,
        ignoreIndex: index,
      ),
    );
    if (result == null || !mounted) return;

    setState(() {
      if (index == null) {
        _periods.add(result);
      } else {
        _periods[index] = result;
      }
      _dirty = true;
    });
  }

  void _deletePeriod(int index) {
    setState(() {
      _periods.removeAt(index);
      _dirty = true;
    });
  }

  // publish: true to publish, false to unpublish, null to keep the current state.
  Future<void> _save({bool? publish}) async {
    final c = _selected;
    final cfg = _cfg;
    if (c == null || cfg == null) return;

    final nextPublished = publish ?? _published;

    if (nextPublished) {
      if (_periods.isEmpty) {
        _snack('Add at least one period before publishing.');
        return;
      }
      final problems = _problems;
      if (problems.isNotEmpty) {
        _snack('Fix before publishing: ${problems.first}');
        return;
      }
    }

    setState(() => _saving = true);
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      final synced = _periods.map(_syncPeriod).toList();
      final teacherUids = {
        for (final p in synced)
          if (p.teacherUid.isNotEmpty) p.teacherUid,
      }.toList();

      await _db
          .collection('timetables')
          .doc(timetableDocId(c.id, cfg.year, cfg.term))
          .set({
        'classId': c.id,
        'className': c.name,
        'grade': c.grade,
        'year': cfg.year,
        'term': cfg.term,
        'published': nextPublished,
        'teacherUids': teacherUids,
        'periods': synced.map((p) => p.toMap()).toList(),
        if (publish == true) 'publishedAt': FieldValue.serverTimestamp(),
        'updatedBy': uid,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;
      setState(() {
        _periods = synced;
        _published = nextPublished;
        _dirty = false;
      });
      _snack(publish == true
          ? 'Published. ${c.name} can see it now.'
          : publish == false
          ? 'Unpublished.'
          : 'Saved.');
    } catch (e) {
      if (!mounted) return;
      _snack('Could not save: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _periodTile(int index) {
    final p = _periods[index];
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        onTap: _saving ? null : () => _editPeriod(index: index),
        leading: SizedBox(
          width: 56,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(p.start, style: const TextStyle(fontWeight: FontWeight.bold)),
              Text(p.end, style: const TextStyle(fontSize: 12, color: Colors.black54)),
            ],
          ),
        ),
        title: Text(p.subject, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(
          [p.teacherName, if (p.room.isNotEmpty) 'Room ${p.room}']
              .where((s) => s.isNotEmpty)
              .join('  •  '),
        ),
        trailing: IconButton(
          tooltip: 'Remove',
          icon: const Icon(Icons.delete_outline, color: Colors.red),
          onPressed: _saving ? null : () => _deletePeriod(index),
        ),
      ),
    );
  }

  Widget _body() {
    if (_selected == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Choose a class to build its timetable.', textAlign: TextAlign.center),
        ),
      );
    }

    if (_rows.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            '${_selected!.grade} has no subjects yet. Set them up in Curriculum first.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    final indexed = [for (var i = 0; i < _periods.length; i++) i]
      ..sort((a, b) {
        final day = _periods[a].dayIndex.compareTo(_periods[b].dayIndex);
        return day != 0 ? day : _periods[a].startMin.compareTo(_periods[b].startMin);
      });

    if (indexed.isEmpty) {
      return const Center(child: Text('No periods yet. Tap Add period.'));
    }

    final children = <Widget>[];
    String? currentDay;
    for (final i in indexed) {
      final day = _periods[i].day;
      if (day != currentDay) {
        currentDay = day;
        children.add(Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
          child: Text(
            dayName(day),
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              color: Colors.teal,
              fontSize: 16,
            ),
          ),
        ));
      }
      children.add(_periodTile(i));
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 88),
      children: children,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cfg = _cfg;
    final selected = _selected;
    final problems = selected == null ? <String>[] : _problems;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Timetable'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
      ),
      floatingActionButton: selected == null || _loading || _saving || _rows.isEmpty
          ? null
          : FloatingActionButton.extended(
        onPressed: () => _editPeriod(),
        backgroundColor: Colors.teal,
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text('Add period', style: TextStyle(color: Colors.white)),
      ),
      body: _loading && cfg == null
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(_error!, textAlign: TextAlign.center),
        ),
      )
          : Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: DropdownButtonFormField<String>(
              initialValue: selected?.id,
              decoration: const InputDecoration(
                labelText: 'Class',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final c in _classes)
                  DropdownMenuItem(value: c.id, child: Text(c.name)),
              ],
              onChanged: _saving
                  ? null
                  : (id) {
                if (id == null) return;
                _selectClass(_classes.firstWhere((x) => x.id == id));
              },
            ),
          ),
          if (selected != null && cfg != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '${cfg.year}  •  ${cfg.term}  •  '
                      '${_published ? 'Published' : 'Draft, not visible yet'}'
                      '${_dirty ? '  •  Unsaved changes' : ''}',
                  style: TextStyle(
                    color: _published ? Colors.green.shade700 : Colors.black54,
                  ),
                ),
              ),
            ),
          if (problems.isNotEmpty)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.orange.shade50,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'Needs attention before publishing:\n'
                    '${problems.take(3).join('\n')}'
                    '${problems.length > 3 ? '\n…and ${problems.length - 3} more' : ''}',
                style: TextStyle(color: Colors.orange.shade900),
              ),
            ),
          const SizedBox(height: 8),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _body(),
          ),
          if (selected != null)
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _saving ? null : () => _save(),
                        child: Text(_published ? 'Save changes' : 'Save draft'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _saving
                            ? null
                            : () => _save(publish: !_published),
                        style: ElevatedButton.styleFrom(
                          backgroundColor:
                          _published ? Colors.orange : Colors.teal,
                          foregroundColor: Colors.white,
                        ),
                        child: Text(_published ? 'Unpublish' : 'Publish'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PeriodDialog extends StatefulWidget {
  final String grade;
  final List<CurriculumRow> rows;
  final Period? existing;
  final List<Period> others;
  final int? ignoreIndex;

  const _PeriodDialog({
    required this.grade,
    required this.rows,
    required this.existing,
    required this.others,
    required this.ignoreIndex,
  });

  @override
  State<_PeriodDialog> createState() => _PeriodDialogState();
}

class _PeriodDialogState extends State<_PeriodDialog> {
  late String _day = widget.existing?.day ?? timetableDays.first;
  late String? _subject = widget.existing?.subject;
  late TimeOfDay? _start = widget.existing == null ? null : _parse(widget.existing!.start);
  late TimeOfDay? _end = widget.existing == null ? null : _parse(widget.existing!.end);
  late final _room = TextEditingController(text: widget.existing?.room ?? '');
  String? _error;

  @override
  void dispose() {
    _room.dispose();
    super.dispose();
  }

  CurriculumRow? get _row =>
      _subject == null ? null : _rowNamed(widget.rows, _subject!);

  Future<void> _pickTime(bool start) async {
    final initial = (start ? _start : _end) ?? const TimeOfDay(hour: 8, minute: 0);
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked == null) return;
    setState(() {
      if (start) {
        _start = picked;
      } else {
        _end = picked;
      }
      _error = null;
    });
  }

  void _submit() {
    final row = _row;
    final start = _start;
    final end = _end;

    if (row == null) return setState(() => _error = 'Choose a subject.');
    if (row.teacherUid.isEmpty) {
      return setState(() => _error = '${row.subject} has no teacher yet. Assign one in Curriculum.');
    }
    if (start == null || end == null) {
      return setState(() => _error = 'Pick the start and end times.');
    }

    final p = Period(
      day: _day,
      start: _fmt(start),
      end: _fmt(end),
      subject: row.subject,
      teacherUid: row.teacherUid,
      teacherName: row.teacherName,
      room: _room.text.trim(),
    );

    if (p.endMin <= p.startMin) {
      return setState(() => _error = 'The end time must be after the start.');
    }

    final clash = clashFor(widget.others, p, ignoreIndex: widget.ignoreIndex);
    if (clash != null) return setState(() => _error = clash);

    Navigator.pop(context, p);
  }

  @override
  Widget build(BuildContext context) {
    final rows = widget.rows;
    final row = _row;
    final subjectValue = rows.any((r) => r.subject == _subject) ? _subject : null;

    return AlertDialog(
      title: Text(widget.existing == null ? 'Add period' : 'Edit period'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _day,
              decoration: const InputDecoration(labelText: 'Day'),
              items: [
                for (final d in timetableDays)
                  DropdownMenuItem(value: d, child: Text(dayName(d))),
              ],
              onChanged: (v) => setState(() => _day = v ?? _day),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: subjectValue,
              isExpanded: true,
              decoration: InputDecoration(labelText: 'Subject (${widget.grade})'),
              hint: Text(
                rows.isEmpty ? 'No subjects for this grade' : 'Choose a subject',
              ),
              items: [
                for (final r in rows)
                  DropdownMenuItem(
                    value: r.subject,
                    child: Text(
                      r.teacherUid.isEmpty ? '${r.subject}  (no teacher)' : r.subject,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: rows.isEmpty
                  ? null
                  : (v) => setState(() {
                _subject = v;
                _error = null;
              }),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                row == null
                    ? 'The teacher is set by the curriculum.'
                    : row.teacherName.isEmpty
                    ? 'No teacher assigned yet.'
                    : 'Taught by ${row.teacherName}',
                style: TextStyle(
                  color: row != null && row.teacherName.isEmpty
                      ? Colors.orange.shade800
                      : Colors.black87,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _pickTime(true),
                    child: Text(_start == null ? 'Start' : _fmt(_start!)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _pickTime(false),
                    child: Text(_end == null ? 'End' : _fmt(_end!)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _room,
              decoration: const InputDecoration(
                labelText: 'Room (optional)',
                border: OutlineInputBorder(),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: const TextStyle(color: Colors.red)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: _submit,
          child: const Text('Save'),
        ),
      ],
    );
  }
}