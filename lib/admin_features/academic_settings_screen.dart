import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

// Shared model for the school's academic settings.
// Other screens can import this to read the current year and term.
class AcademicConfig {
  static const terms = ['1st Term', '2nd Term', '3rd Term'];

  static DocumentReference<Map<String, dynamic>> get docRef =>
      FirebaseFirestore.instance.doc('school/academic');

  final String year;
  final String term;
  final List<String> lockedYears;
  final bool exists;

  const AcademicConfig({
    required this.year,
    required this.term,
    required this.lockedYears,
    required this.exists,
  });

  factory AcademicConfig.fromMap(Map<String, dynamic>? d) {
    return AcademicConfig(
      year: (d?['currentYear'] ?? DateTime.now().year.toString()).toString(),
      term: (d?['currentTerm'] ?? terms.first).toString(),
      lockedYears: ((d?['lockedYears'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      exists: d != null,
    );
  }

  bool isLocked(String y) => lockedYears.contains(y);

  // Years the admin can pick from: a range around the current year,
  // plus any locked year outside that range.
  List<String> get yearOptions {
    final base = int.tryParse(year) ?? DateTime.now().year;
    final all = <String>{
      for (var y = base - 3; y <= base + 2; y++) '$y',
      ...lockedYears,
      year,
    };
    return all.toList()..sort();
  }
}

class AcademicSettingsScreen extends StatefulWidget {
  const AcademicSettingsScreen({super.key});

  @override
  State<AcademicSettingsScreen> createState() => _AcademicSettingsScreenState();
}

class _AcademicSettingsScreenState extends State<AcademicSettingsScreen> {
  // Created once so rebuilds don't re-subscribe to Firestore.
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _stream =
  AcademicConfig.docRef.snapshots();

  bool _busy = false;

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Future<bool> _confirm(String message, {String action = 'Confirm'}) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      _snack(done);
    } catch (e) {
      if (!mounted) return;
      _snack('Could not save: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // Creates the settings document if it doesn't exist, so later writes
  // and the staff rules have something to read.
  static Future<void> _ensureDoc(AcademicConfig c) async {
    if (c.exists) return;
    await AcademicConfig.docRef.set({
      'currentYear': c.year,
      'currentTerm': c.term,
      'lockedYears': <String>[],
    });
  }

  Future<void> _changeCurrent(AcademicConfig c) async {
    var year = c.year;
    var term = c.term;
    final years = c.yearOptions;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Set current year and term'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: year,
                decoration: const InputDecoration(labelText: 'Academic year'),
                items: years
                    .map((y) => DropdownMenuItem(value: y, child: Text(y)))
                    .toList(),
                onChanged: (v) => setD(() => year = v ?? year),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: term,
                decoration: const InputDecoration(labelText: 'Term'),
                items: AcademicConfig.terms
                    .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                    .toList(),
                onChanged: (v) => setD(() => term = v ?? term),
              ),
            ],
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
      ),
    );
    if (ok != true) return;

    await _run(() async {
      await _ensureDoc(c);
      await AcademicConfig.docRef.set(
        {'currentYear': year, 'currentTerm': term},
        SetOptions(merge: true),
      );
    }, 'Current year set to $year, $term.');
  }

  Future<void> _toggleLock(AcademicConfig c, String year, bool lock) async {
    if (lock && year == c.year) {
      final ok = await _confirm(
        'Lock $year? Staff will no longer be able to change its attendance or grades.',
        action: 'Lock',
      );
      if (!ok) return;
    }

    await _run(() async {
      await _ensureDoc(c);
      await AcademicConfig.docRef.set({
        'lockedYears':
        lock ? FieldValue.arrayUnion([year]) : FieldValue.arrayRemove([year]),
      }, SetOptions(merge: true));
    }, lock ? '$year locked.' : '$year unlocked.');
  }

  Future<void> _startNewYear(AcademicConfig c) async {
    final base = int.tryParse(c.year) ?? DateTime.now().year;
    final next = '${base + 1}';

    final ok = await _confirm(
      'Start $next, 1st Term? ${c.year} will be locked, so staff can no longer '
          'change its attendance or grades. You can unlock it later.',
      action: 'Start $next',
    );
    if (!ok) return;

    await _run(() async {
      await _ensureDoc(c);
      await AcademicConfig.docRef.set({
        'currentYear': next,
        'currentTerm': AcademicConfig.terms.first,
        'lockedYears': FieldValue.arrayUnion([c.year]),
      }, SetOptions(merge: true));
    }, 'Started $next.');
  }

  Widget _sectionTitle(String text) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 6),
    child: Text(
      text,
      style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.teal),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Academic Year'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _stream,
        builder: (context, snap) {
          if (snap.hasError) {
            return const Center(child: Text('Could not load academic settings.'));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final c = AcademicConfig.fromMap(snap.data!.data());
          final currentLocked = c.isLocked(c.year);

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (!c.exists)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.orange.shade50,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    'Not set up yet. Set the current year and term to start. '
                        'Staff cannot enter attendance or grades until this is done.',
                    style: TextStyle(color: Colors.orange.shade900),
                  ),
                ),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Current academic year',
                          style: TextStyle(color: Colors.black54)),
                      const SizedBox(height: 4),
                      Text(
                        '${c.year}  •  ${c.term}',
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        currentLocked
                            ? 'Locked. Staff cannot change this year\'s attendance or grades.'
                            : 'Open. Staff can enter attendance and grades for this year.',
                        style: TextStyle(
                          color: currentLocked ? Colors.red.shade700 : Colors.green.shade700,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: _busy ? null : () => _changeCurrent(c),
                            icon: const Icon(Icons.edit_calendar),
                            label: const Text('Change year or term'),
                          ),
                          ElevatedButton.icon(
                            onPressed: _busy ? null : () => _startNewYear(c),
                            style: ElevatedButton.styleFrom(backgroundColor: Colors.teal),
                            icon: const Icon(Icons.start, color: Colors.white),
                            label: const Text(
                              'Start new year',
                              style: TextStyle(color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              _sectionTitle('Years'),
              for (final y in c.yearOptions)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(y),
                  subtitle: Text(
                    y == c.year
                        ? 'Current year${c.isLocked(y) ? ' • locked' : ''}'
                        : (c.isLocked(y) ? 'Locked' : 'Open'),
                  ),
                  value: c.isLocked(y),
                  onChanged: _busy ? null : (v) => _toggleLock(c, y, v),
                ),
              const SizedBox(height: 8),
              const Text(
                'Switch on to lock a year. Locked years stay visible to parents '
                    'and students, but staff cannot change them.',
                style: TextStyle(fontSize: 12, color: Colors.black54),
              ),
            ],
          );
        },
      ),
    );
  }
}