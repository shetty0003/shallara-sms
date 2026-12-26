import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shallara/admin_features/account_service.dart';
import 'package:shallara/admin_features/user_link_service.dart';

const _subjectOptions = [
  'Mathematics',
  'English',
  'Biology',
  'Physics',
  'Chemistry',
  'Economics',
  'Geography',
];

final _gradeOptions = List.generate(12, (i) => 'Grade ${i + 1}');

class CreateAccountScreen extends StatefulWidget {
  const CreateAccountScreen({super.key});

  @override
  State<CreateAccountScreen> createState() => _CreateAccountScreenState();
}

class _CreateAccountScreenState extends State<CreateAccountScreen> {
  final _formKey = GlobalKey<FormState>();
  final _first = TextEditingController();
  final _last = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _parentId = TextEditingController();

  String _role = 'student';
  String? _grade;
  final List<String> _studentSubjects = [];
  String? _subject;
  final List<String> _gradesTaught = [];

  bool _saving = false;

  @override
  void dispose() {
    _first.dispose();
    _last.dispose();
    _email.dispose();
    _password.dispose();
    _parentId.dispose();
    super.dispose();
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  String _authMessage(FirebaseAuthException e) => switch (e.code) {
    'email-already-in-use' => 'That email already has an account.',
    'invalid-email' => 'Enter a valid email address.',
    'weak-password' => 'The temporary password must be at least 6 characters.',
    'network-request-failed' => 'No internet connection.',
    _ => 'Could not create the login (${e.code}).',
  };

  Future<void> _create() async {
    if (!_formKey.currentState!.validate()) return;

    if (_role == 'student' && _grade == null) {
      _snack('Choose a grade.');
      return;
    }
    if (_role == 'staff' && (_subject == null || _gradesTaught.isEmpty)) {
      _snack('Choose a subject and at least one grade.');
      return;
    }

    setState(() => _saving = true);
    try {
      // Check the parent before creating any login, so a bad ID leaves nothing behind.
      final parentId = _parentId.text.trim().toLowerCase();
      DocumentSnapshot<Map<String, dynamic>>? parent;
      if (_role == 'student' && parentId.isNotEmpty) {
        parent = await UserLinkService.findByCustomId(parentId, 'parent');
        if (parent == null) {
          throw StateError('No parent found with ID $parentId. Check it or leave it blank.');
        }
      }

      final created = await AccountService.createAccount(
        role: _role,
        firstName: _first.text.trim(),
        lastName: _last.text.trim(),
        email: _email.text.trim(),
        password: _password.text,
        grade: _grade ?? '',
        subjects: _studentSubjects,
        subject: _subject ?? '',
        grades: _gradesTaught,
      );

      if (parent != null) {
        await UserLinkService.setParent(
          studentUid: created.uid,
          parentUid: parent.id,
          parentCustomId: parentId,
        );
      }

      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Account created'),
          content: Text(
            'Login ID: ${created.customId}\n'
                'Email: ${_email.text.trim()}\n\n'
                'Give them the email and the temporary password. They can use '
                '"Forgot password" on the login screen to set their own.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
          ],
        ),
      );

      if (!mounted) return;
      Navigator.pop(context, true);
    } on FirebaseAuthException catch (e) {
      if (mounted) _snack(_authMessage(e));
    } on StateError catch (e) {
      if (mounted) _snack(e.message.toString());
    } catch (e) {
      if (mounted) {
        _snack(
          'Something went wrong: $e. If the login was created, delete it in '
              'Authentication before trying again.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _field(
      TextEditingController c,
      String label, {
        bool required = true,
        TextInputType? type,
        String? Function(String?)? extra,
      }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          controller: c,
          keyboardType: type,
          autocorrect: false,
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
          ),
          validator: (v) {
            final t = v?.trim() ?? '';
            if (required && t.isEmpty) return 'Required';
            return extra?.call(v);
          },
        ),
      );

  Widget _checks(String title, List<String> options, List<String> selected) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
          for (final o in options)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(o),
              value: selected.contains(o),
              onChanged: _saving
                  ? null
                  : (v) => setState(() {
                if (v == true) {
                  selected.add(o);
                } else {
                  selected.remove(o);
                }
              }),
            ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('New account'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            DropdownButtonFormField<String>(
              initialValue: _role,
              decoration: const InputDecoration(
                labelText: 'Role',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(value: 'student', child: Text('Student')),
                DropdownMenuItem(value: 'parent', child: Text('Parent')),
                DropdownMenuItem(value: 'staff', child: Text('Staff')),
              ],
              onChanged: _saving ? null : (v) => setState(() => _role = v ?? 'student'),
            ),
            const SizedBox(height: 16),
            _field(_first, 'First name'),
            _field(_last, 'Last name'),
            _field(
              _email,
              'Email',
              type: TextInputType.emailAddress,
              extra: (v) => (v ?? '').contains('@') ? null : 'Enter a valid email',
            ),
            _field(
              _password,
              'Temporary password (6+ characters)',
              extra: (v) => (v ?? '').length >= 6 ? null : 'At least 6 characters',
            ),
            if (_role == 'student') ...[
              DropdownButtonFormField<String>(
                initialValue: _grade,
                decoration: const InputDecoration(
                  labelText: 'Grade',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final g in _gradeOptions)
                    DropdownMenuItem(value: g, child: Text(g)),
                ],
                onChanged: _saving ? null : (v) => setState(() => _grade = v),
              ),
              const SizedBox(height: 8),
              _checks('Subjects', _subjectOptions, _studentSubjects),
              const SizedBox(height: 12),
              _field(
                _parentId,
                'Parent ID (optional, e.g. par-001)',
                required: false,
              ),
              const Text(
                'Leave blank to link a parent later in Manage Users.',
                style: TextStyle(fontSize: 12, color: Colors.black54),
              ),
            ],
            if (_role == 'staff') ...[
              DropdownButtonFormField<String>(
                initialValue: _subject,
                decoration: const InputDecoration(
                  labelText: 'Subject taught',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final s in _subjectOptions)
                    DropdownMenuItem(value: s, child: Text(s)),
                ],
                onChanged: _saving ? null : (v) => setState(() => _subject = v),
              ),
              _checks('Grades taught', _gradeOptions, _gradesTaught),
            ],
            const SizedBox(height: 24),
            SizedBox(
              height: 48,
              child: ElevatedButton(
                onPressed: _saving ? null : _create,
                style: ElevatedButton.styleFrom(backgroundColor: Colors.teal),
                child: _saving
                    ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
                    : const Text('Create account', style: TextStyle(color: Colors.white)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}