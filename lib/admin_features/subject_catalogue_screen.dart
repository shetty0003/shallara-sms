import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shallara/admin_features/subject_rename_service.dart';
import 'package:shallara/shared/curriculum_model.dart';

class SubjectCatalogueScreen extends StatefulWidget {
  const SubjectCatalogueScreen({super.key});

  @override
  State<SubjectCatalogueScreen> createState() => _SubjectCatalogueScreenState();
}

class _SubjectCatalogueScreenState extends State<SubjectCatalogueScreen> {
  final _db = FirebaseFirestore.instance;

  // Created once so rebuilds don't re-subscribe to Firestore.
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _subjects =
  _db.collection('subjects').snapshots();

  bool _busy = false;

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Future<bool> _confirm(String title, String body, String action,
      {bool danger = false}) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action, style: TextStyle(color: danger ? Colors.red : null)),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _openForm({QueryDocumentSnapshot<Map<String, dynamic>>? existing}) async {
    final draft = await showDialog<({String name, String category})>(
      context: context,
      builder: (_) => _SubjectFormDialog(
        name: existing?.data()['name']?.toString(),
        category: existing?.data()['category']?.toString(),
        editing: existing != null,
      ),
    );
    if (draft == null || !mounted) return;
    await _save(existing, draft);
  }

  Future<void> _save(
      QueryDocumentSnapshot<Map<String, dynamic>>? existing,
      ({String name, String category}) draft,
      ) async {
    final name = draft.name.trim();

    setState(() => _busy = true);
    try {
      if (existing == null) {
        final id = slugOf(name);
        final exists = await _db.collection('subjects').doc(id).get();
        if (exists.exists) {
          _snack('"$name" is already in the catalogue.');
          return;
        }
        await _db.collection('subjects').doc(id).set({
          'name': name,
          'category': draft.category,
        });
        _snack('Subject added.');
        return;
      }

      final oldName = (existing.data()['name'] ?? '').toString();
      final updated = await SubjectRenameService.rename(
        subjectId: existing.id,
        oldName: oldName,
        newName: name,
        category: draft.category,
      );

      if (!mounted) return;
      _snack(updated == 0
          ? 'Subject updated.'
          : 'Subject updated everywhere it is used ($updated records).');
    } on StateError catch (e) {
      if (mounted) _snack(e.message.toString());
    } catch (e) {
      if (mounted) _snack('Could not save: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(QueryDocumentSnapshot<Map<String, dynamic>> doc) async {
    final name = (doc.data()['name'] ?? '').toString();

    final used = await _db
        .collection('curriculum')
        .where('subjectId', isEqualTo: doc.id)
        .limit(1)
        .get();
    if (used.docs.isNotEmpty) {
      _snack('"$name" is still in a grade. Remove it from Curriculum first.');
      return;
    }

    final ok = await _confirm(
      'Delete "$name"?',
      'It will be removed from the catalogue.',
      'Delete',
      danger: true,
    );
    if (!ok) return;

    try {
      await doc.reference.delete();
      _snack('Subject deleted.');
    } catch (e) {
      _snack('Could not delete: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Subject Catalogue'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _busy ? null : () => _openForm(),
        backgroundColor: Colors.teal,
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text('New subject', style: TextStyle(color: Colors.white)),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _subjects,
        builder: (context, snap) {
          if (snap.hasError) {
            return const Center(child: Text('Could not load subjects.'));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snap.data!.docs.toList()
            ..sort((a, b) {
              final c = (a.data()['category'] ?? '')
                  .toString()
                  .compareTo((b.data()['category'] ?? '').toString());
              if (c != 0) return c;
              return (a.data()['name'] ?? '')
                  .toString()
                  .toLowerCase()
                  .compareTo((b.data()['name'] ?? '').toString().toLowerCase());
            });

          if (docs.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No subjects yet. Tap New subject, or load the default curriculum from the Curriculum screen.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
            itemCount: docs.length,
            itemBuilder: (context, i) {
              final doc = docs[i];
              final d = doc.data();
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFFE0F2F1),
                    child: Icon(Icons.menu_book, color: Colors.teal),
                  ),
                  title: Text(
                    (d['name'] ?? '').toString(),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text((d['category'] ?? '').toString()),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Edit',
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: _busy ? null : () => _openForm(existing: doc),
                      ),
                      IconButton(
                        tooltip: 'Delete',
                        icon: const Icon(Icons.delete_outline, color: Colors.red),
                        onPressed: _busy ? null : () => _delete(doc),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _SubjectFormDialog extends StatefulWidget {
  final String? name;
  final String? category;
  final bool editing;

  const _SubjectFormDialog({this.name, this.category, required this.editing});

  @override
  State<_SubjectFormDialog> createState() => _SubjectFormDialogState();
}

class _SubjectFormDialogState extends State<_SubjectFormDialog> {
  late final _name = TextEditingController(text: widget.name ?? '');
  late String _category = widget.category ?? subjectCategories.first;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.editing ? 'Edit subject' : 'New subject'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              autofocus: !widget.editing,
              decoration: const InputDecoration(
                labelText: 'Subject name',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: subjectCategories.contains(_category)
                  ? _category
                  : subjectCategories.first,
              decoration: const InputDecoration(
                labelText: 'Category',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final c in subjectCategories)
                  DropdownMenuItem(value: c, child: Text(c)),
              ],
              onChanged: (v) => setState(() => _category = v ?? _category),
            ),
            if (widget.editing)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text(
                  'Renaming updates the subject everywhere it is used: grades, '
                      'attendance, timetables, teachers and student subject lists.',
                  style: TextStyle(fontSize: 12, color: Colors.black54),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () {
            final n = _name.text.trim();
            if (n.isEmpty) return;
            Navigator.pop(context, (name: n, category: _category));
          },
          child: Text(widget.editing ? 'Save' : 'Add'),
        ),
      ],
    );
  }
}