import 'package:cloud_firestore/cloud_firestore.dart';

// Writes in batches of 400, committing as it goes.
class _Writes {
  final _db = FirebaseFirestore.instance;
  WriteBatch? _batch;
  int _pending = 0;
  int total = 0;

  Future<void> update(
      DocumentReference<Map<String, dynamic>> ref,
      Map<String, dynamic> data,
      ) async {
    _batch ??= _db.batch();
    _batch!.update(ref, data);
    _pending++;
    total++;
    if (_pending == 400) {
      await _batch!.commit();
      _batch = null;
      _pending = 0;
    }
  }

  Future<void> flush() async {
    if (_batch != null && _pending > 0) await _batch!.commit();
    _batch = null;
    _pending = 0;
  }
}

class SubjectRenameService {
  static final _db = FirebaseFirestore.instance;

  // Renames a subject everywhere it is stored.
  // Returns how many other records were updated (the catalogue entry is not counted).
  static Future<int> rename({
    required String subjectId,
    required String oldName,
    required String newName,
    required String category,
  }) async {
    final name = newName.trim();
    if (name.isEmpty) throw StateError('Enter a subject name.');

    final renaming = name != oldName;

    if (renaming) {
      final clash = await _db
          .collection('subjects')
          .where('name', isEqualTo: name)
          .limit(1)
          .get();
      if (clash.docs.any((d) => d.id != subjectId)) {
        throw StateError('"$name" is already in the catalogue.');
      }
    }

    final writes = _Writes();

    // The catalogue entry. Its id never changes, so every link to it stays intact.
    await writes.update(
      _db.collection('subjects').doc(subjectId),
      {'name': name, 'category': category},
    );

    // Curriculum rows for every grade that offers this subject.
    final rows = await _db
        .collection('curriculum')
        .where('subjectId', isEqualTo: subjectId)
        .get();
    for (final r in rows.docs) {
      await writes.update(r.reference, {'subject': name, 'category': category});
    }

    if (renaming) {
      // Grades and attendance stored under the old name.
      for (final collection in ['grades', 'attendance']) {
        final snap = await _db
            .collection(collection)
            .where('subject', isEqualTo: oldName)
            .get();
        for (final d in snap.docs) {
          await writes.update(d.reference, {'subject': name});
        }
      }

      // Staff whose teaching subject is being renamed.
      final staff = await _db
          .collection('users')
          .where('role', isEqualTo: 'staff')
          .where('subject', isEqualTo: oldName)
          .get();
      for (final d in staff.docs) {
        await writes.update(d.reference, {'subject': name});
      }

      // Students who take it as a choice subject.
      final students = await _db
          .collection('users')
          .where('role', isEqualTo: 'student')
          .where('subjects', arrayContains: oldName)
          .get();
      for (final d in students.docs) {
        final updated = ((d.data()['subjects'] as List?) ?? const [])
            .map((e) => e.toString())
            .map((s) => s == oldName ? name : s)
            .toSet()
            .toList();
        await writes.update(d.reference, {'subjects': updated});
      }

      // Timetables keep the subject name inside each period.
      final timetables = await _db.collection('timetables').get();
      for (final doc in timetables.docs) {
        final periods = ((doc.data()['periods'] as List?) ?? const [])
            .whereType<Map>()
            .map((m) => Map<String, dynamic>.from(m))
            .toList();

        var changed = false;
        for (final p in periods) {
          if (p['subject'] == oldName) {
            p['subject'] = name;
            changed = true;
          }
        }
        if (changed) {
          await writes.update(doc.reference, {'periods': periods});
        }
      }
    }

    await writes.flush();
    return writes.total - 1; // minus the catalogue entry
  }
}