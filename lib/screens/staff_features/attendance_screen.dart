import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:shallara/admin_features/academic_settings_screen.dart';
import 'package:shallara/shared/school_events.dart';

const _statuses = ['Present', 'Absent', 'Late'];

class _Existing {
  final DocumentReference<Map<String, dynamic>> ref;
  final String status;
  final bool approved;

  const _Existing(this.ref, this.status, this.approved);
}

class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key});

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  final _db = FirebaseFirestore.instance;
  final _uid = FirebaseAuth.instance.currentUser?.uid ?? '';
  final _dateFmt = DateFormat('yyyy-MM-dd');

  AcademicConfig? _config;
  String _subject = '';
  List<String> _grades = [];
  List<Map<String, dynamic>> _students = [];
  final Map<String, String> _status = {};
  final Map<String, _Existing> _existing = {};
  DateTime _date = dayOnly(DateTime.now());

  bool _loading = true;
  bool _saving = false;
  String? _error;

  String get _year => _config?.year ?? '';

  bool get _dateInYear => _date.year.toString() == _year;

  bool get _yearOpen =>
      _config != null && _config!.exists && !_config!.isLocked(_year);

  bool get _canEdit => _yearOpen && _dateInYear && _students.isNotEmpty;

  // Why attendance can't be changed right now, or null if it can.
  String? get _blockedReason {
    if (_config == null || !_config!.exists) {
      return 'The academic year is not set yet. Ask the admin to set it.';
    }
    if (_config!.isLocked(_year)) {
      return '$_year is locked. Attendance can no longer be changed.';
    }
    if (!_dateInYear) return 'Pick a date in $_year.';
    return null;
  }

  static String _nameOf(Map<String, dynamic> s) =>
      '${s['firstName'] ?? ''} ${s['lastName'] ?? ''}'.trim();

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final cfgSnap = await AcademicConfig.docRef.get();
      final cfg = AcademicConfig.fromMap(cfgSnap.data());

      final me = await _db.collection('users').doc(_uid).get();
      final d = me.data() ?? {};

      final today = dayOnly(DateTime.now());
      final year = int.tryParse(cfg.year) ?? today.year;

      if (!mounted) return;
      setState(() {
        _config = cfg;
        _subject = (d['subject'] ?? '').toString();
        _grades = List<String>.from(d['grades'] ?? const []);
        _date = today.year == year ? today : DateTime(year, 1, 1);
      });

      await _loadStudentsAndDay();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not load: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // Reloads the students and any existing records for the chosen day.
  Future<void> _reloadDay() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _loadStudentsAndDay();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not load: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadStudentsAndDay() async {
    if (_grades.isEmpty) {
      if (!mounted) return;
      setState(() {
        _students = [];
        _status.clear();
        _existing.clear();
      });
      return;
    }

    final studentSnap = await _db
        .collection('users')
        .where('role', isEqualTo: 'student')
        .where('grade', whereIn: _grades)
        .get();

    final students = studentSnap.docs
        .map((d) => {...d.data(), 'uid': d.id})
        .toList()
      ..sort((a, b) => _nameOf(a).toLowerCase().compareTo(_nameOf(b).toLowerCase()));

    // This teacher's records for the chosen day in the current year.
    final daySnap = await _db
        .collection('attendance')
        .where('date', isEqualTo: _dateFmt.format(_date))
        .where('year', isEqualTo: _year)
        .where('teacherId', isEqualTo: _uid)
        .get();

    final existing = <String, _Existing>{};
    for (final d in daySnap.docs) {
      final data = d.data();
      existing[(data['studentId'] ?? '').toString()] = _Existing(
        d.reference,
        (data['status'] ?? 'Present').toString(),
        data['approved'] == true,
      );
    }

    final status = <String, String>{
      for (final s in students)
        s['uid'] as String: existing[s['uid']]?.status ?? 'Present',
    };

    if (!mounted) return;
    setState(() {
      _students = students;
      _status
        ..clear()
        ..addAll(status);
      _existing
        ..clear()
        ..addAll(existing);
    });
  }

  Future<void> _pickDate() async {
    final year = int.tryParse(_year) ?? DateTime.now().year;
    final today = dayOnly(DateTime.now());

    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(year, 1, 1),
      lastDate: year == today.year ? today : DateTime(year, 12, 31),
    );
    if (picked == null || !mounted) return;

    setState(() => _date = dayOnly(picked));
    await _reloadDay();
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _submit() async {
    final dateStr = _dateFmt.format(_date);

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Save attendance?'),
        content: Text(
          'Save attendance for $dateStr? It stays a draft until the admin approves it.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _saving = true);
    try {
      var batch = _db.batch();
      var pending = 0;
      var changed = 0;

      for (final s in _students) {
        final uid = s['uid'] as String;
        final status = _status[uid] ?? 'Present';
        final existing = _existing[uid];

        if (existing != null) {
          // Approved records are locked for staff, and unchanged ones need no write.
          if (existing.approved || existing.status == status) continue;
          batch.update(existing.ref, {
            'status': status,
            'timestamp': FieldValue.serverTimestamp(),
          });
        } else {
          batch.set(_db.collection('attendance').doc(), {
            'studentId': uid,
            'studentName': _nameOf(s),
            'date': dateStr,
            'year': _year,
            'term': _config!.term,
            'status': status,
            'subject': _subject,
            'teacherId': _uid,
            'approved': false,
            'timestamp': FieldValue.serverTimestamp(),
          });
        }

        changed++;
        pending++;
        if (pending == 400) {
          await batch.commit();
          batch = _db.batch();
          pending = 0;
        }
      }
      if (pending > 0) await batch.commit();

      await _loadStudentsAndDay();
      if (!mounted) return;
      _snack(changed == 0
          ? 'Nothing new to save.'
          : 'Saved $changed record${changed == 1 ? '' : 's'}.');
    } on FirebaseException catch (e) {
      if (!mounted) return;
      _snack('Could not save (${e.code}). Check the academic year is open.');
    } catch (e) {
      if (!mounted) return;
      _snack('Could not save: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _noticeCard(String text) => Container(
    width: double.infinity,
    margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.orange.shade50,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(text, style: TextStyle(color: Colors.orange.shade900)),
  );

  Widget _studentTile(Map<String, dynamic> s) {
    final uid = s['uid'] as String;
    final existing = _existing[uid];
    final approved = existing?.approved == true;
    final locked = approved || !_canEdit || _saving;

    return ListTile(
      title: Text(_nameOf(s).isEmpty ? 'Unnamed student' : _nameOf(s)),
      subtitle: Text(
        approved
            ? '${s['customId'] ?? ''}  •  Approved'
            : (s['customId'] ?? '').toString(),
      ),
      trailing: DropdownButton<String>(
        value: _status[uid] ?? 'Present',
        items: [
          for (final st in _statuses)
            DropdownMenuItem(value: st, child: Text(st)),
        ],
        onChanged: locked ? null : (v) => setState(() => _status[uid] = v ?? 'Present'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final reason = _config == null ? null : _blockedReason;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mark Attendance'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
      ),
      body: _loading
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
          if (reason != null) _noticeCard(reason),
          ListTile(
            title: Text(
              DateFormat('EEE, d MMM yyyy').format(_date),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(_config == null ? '' : 'Year $_year  •  ${_config!.term}'),
            trailing: IconButton(
              icon: const Icon(Icons.calendar_today),
              tooltip: 'Pick a date',
              onPressed: _saving ? null : _pickDate,
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _students.isEmpty
                ? const Center(
              child: Text('No students in your grades yet.'),
            )
                : ListView.builder(
              itemCount: _students.length,
              itemBuilder: (context, i) => _studentTile(_students[i]),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: _canEdit && !_saving ? _submit : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.teal,
                    foregroundColor: Colors.white,
                  ),
                  icon: _saving
                      ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                      : const Icon(Icons.check_circle),
                  label: Text(_saving ? 'Saving...' : 'Save attendance'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}