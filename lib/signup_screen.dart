import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'login_screen.dart';

class _SignUpException implements Exception {
  final String message;
  const _SignUpException(this.message);
}

class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _formKey = GlobalKey<FormState>();
  final _db = FirebaseFirestore.instance;

  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _parentIdController = TextEditingController();

  bool _isPasswordVisible = false;
  bool _isConfirmVisible = false;
  bool _isLoading = false;

  // Only students and parents sign up. Staff accounts are created by the admin.
  String _role = 'student';
  String? _grade;

  final _gradeOptions = List.generate(12, (i) => 'Grade ${i + 1}');
  static const _prefixes = {'student': 'stu', 'parent': 'par'};

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    _firstNameController.dispose();
    _lastNameController.dispose();
    _parentIdController.dispose();
    super.dispose();
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red[800],
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  // Finds the parent's UID through login_ids, which is readable without sign-in.
  Future<String> _parentUidFor(String parentId) async {
    final id = parentId.trim().toLowerCase();
    if (!RegExp(r'^par-\d+$').hasMatch(id)) {
      throw const _SignUpException('Enter a valid parent ID like par-001.');
    }

    final doc = await _db.collection('login_ids').doc(id).get();
    if (!doc.exists) {
      throw const _SignUpException('Parent ID not found. Check it and try again.');
    }

    final uid = doc.data()?['uid'];
    if (uid is! String || uid.isEmpty) {
      throw const _SignUpException(
        'This parent is not set up for linking yet. Ask the admin to run "Sync login IDs".',
      );
    }
    return uid;
  }

  // Increments the role counter in a transaction and returns the new ID, e.g. stu-007.
  Future<String> _nextCustomId(String role) async {
    final ref = _db.collection('counters').doc(role);

    final next = await _db.runTransaction<int>((tx) async {
      final snap = await tx.get(ref);
      final current = (snap.data()?['count'] as num?)?.toInt() ?? 0;
      final n = current + 1;
      tx.set(ref, {'count': n});
      return n;
    });

    return '${_prefixes[role]}-${next.toString().padLeft(3, '0')}';
  }

  Future<void> _signUp() async {
    if (!_formKey.currentState!.validate()) return;
    if (_role == 'student' && _grade == null) {
      _showError('Choose a grade.');
      return;
    }

    setState(() => _isLoading = true);
    try {
      final email = _emailController.text.trim();
      final password = _passwordController.text;

      String? parentUid;
      if (_role == 'student') {
        parentUid = await _parentUidFor(_parentIdController.text);
      }

      final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      final user = cred.user!;
      final customId = await _nextCustomId(_role);

      final data = <String, dynamic>{
        'uid': user.uid,
        'email': user.email ?? email,
        'firstName': _firstNameController.text.trim(),
        'lastName': _lastNameController.text.trim(),
        'role': _role,
        'customId': customId,
        'suspended': false,
        'createdAt': FieldValue.serverTimestamp(),
      };

      if (_role == 'student') {
        data['grade'] = _grade;
        data['subjects'] = <String>[]; // Admin will assign subjects later
        data['classId'] = '';          // Admin will assign class arm (e.g. 1A) later
        data['parentId'] = _parentIdController.text.trim().toLowerCase();
        data['parentUid'] = parentUid;
      } else {
        data['childrenUids'] = <String>[];
      }

      await _db.collection('users').doc(user.uid).set(data);

      await _db.collection('login_ids').doc(customId).set({
        'email': user.email ?? email,
        'uid': user.uid,
      });

      if (parentUid != null) {
        await _db.collection('users').doc(parentUid).update({
          'childrenUids': FieldValue.arrayUnion([user.uid]),
        });
      }

      if (!mounted) return;
      await _showIdDialog(customId);

      await FirebaseAuth.instance.signOut();
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
      );
    } on _SignUpException catch (e) {
      if (mounted) _showError(e.message);
    } on FirebaseAuthException catch (e) {
      if (mounted) _showError(_authMessage(e));
    } catch (e) {
      if (mounted) _showError('An unexpected error occurred. Try again.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _authMessage(FirebaseAuthException e) {
    switch (e.code) {
      case 'email-already-in-use':
        return 'An account with this email already exists.';
      case 'invalid-email':
        return 'Enter a valid email address.';
      case 'weak-password':
        return 'Password must be at least 6 characters.';
      default:
        return 'Sign-up failed (${e.code}).';
    }
  }

  Future<void> _showIdDialog(String id) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Account created'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Your login ID is:'),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    id,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.copy),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: id));
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      const SnackBar(content: Text('Copied to clipboard')),
                    );
                  },
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Widget _field(
      TextEditingController controller,
      String label, {
        bool isPassword = false,
        bool isConfirm = false,
        String? hint,
        TextInputType? keyboardType,
        String? Function(String?)? extraValidator,
      }) {
    final visible = isConfirm ? _isConfirmVisible : _isPasswordVisible;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: TextFormField(
        controller: controller,
        obscureText: isPassword && !visible,
        keyboardType: keyboardType,
        autocorrect: false,
        style: GoogleFonts.poppins(),
        validator: (value) {
          if (value == null || value.trim().isEmpty) return 'Required';
          if (isPassword && value.length < 6) return 'At least 6 characters';
          if (isConfirm && value != _passwordController.text) {
            return 'Passwords do not match';
          }
          return extraValidator?.call(value);
        },
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          filled: true,
          fillColor: Colors.grey[100],
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          suffixIcon: isPassword
              ? IconButton(
            icon: Icon(visible ? Icons.visibility : Icons.visibility_off),
            onPressed: () => setState(() {
              if (isConfirm) {
                _isConfirmVisible = !_isConfirmVisible;
              } else {
                _isPasswordVisible = !_isPasswordVisible;
              }
            }),
          )
              : null,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF4682B4),
      body: SafeArea(
        child: Stack(
          children: [
            SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
              child: Column(
                children: [
                  const SizedBox(height: 20),
                  Image.asset('assets/shallara_logo.png', height: 100),
                  const SizedBox(height: 20),
                  Text(
                    'Create Account',
                    style: GoogleFonts.poppins(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.95),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        children: [
                          _field(_firstNameController, 'First name'),
                          _field(_lastNameController, 'Last name'),
                          _field(
                            _emailController,
                            'Email',
                            keyboardType: TextInputType.emailAddress,
                          ),
                          _field(_passwordController, 'Password', isPassword: true),
                          _field(
                            _confirmController,
                            'Confirm password',
                            isPassword: true,
                            isConfirm: true,
                          ),
                          const SizedBox(height: 10),
                          DropdownButtonFormField<String>(
                            value: _role,
                            decoration: const InputDecoration(labelText: 'Select role'),
                            items: const [
                              DropdownMenuItem(value: 'student', child: Text('Student')),
                              DropdownMenuItem(value: 'parent', child: Text('Parent')),
                            ],
                            onChanged: (val) => setState(() => _role = val ?? 'student'),
                          ),
                          if (_role == 'student') ...[
                            const SizedBox(height: 10),
                            DropdownButtonFormField<String>(
                              value: _grade,
                              decoration: const InputDecoration(labelText: 'Select grade'),
                              items: [
                                for (final g in _gradeOptions)
                                  DropdownMenuItem(value: g, child: Text(g)),
                              ],
                              onChanged: (val) => setState(() => _grade = val),
                              validator: (val) => val == null ? 'Select a grade' : null,
                            ),
                            const SizedBox(height: 10),
                            _field(
                              _parentIdController,
                              'Parent ID',
                              hint: 'e.g. par-001',
                              extraValidator: (v) =>
                              RegExp(r'^par-\d+$', caseSensitive: false)
                                  .hasMatch(v?.trim() ?? '')
                                  ? null
                                  : 'Enter a valid parent ID like par-001',
                            ),
                          ],
                          const SizedBox(height: 20),
                          SizedBox(
                            width: double.infinity,
                            height: 50,
                            child: ElevatedButton(
                              onPressed: _isLoading ? null : _signUp,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFFFFAE5),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: Text(
                                'CREATE ACCOUNT',
                                style: GoogleFonts.poppins(fontWeight: FontWeight.bold),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          TextButton(
                            onPressed: () => Navigator.pushReplacement(
                              context,
                              MaterialPageRoute(builder: (_) => const LoginScreen()),
                            ),
                            child: const Text('Already have an account? Login'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_isLoading)
              Container(
                color: Colors.black45,
                child: const Center(child: CircularProgressIndicator()),
              ),
          ],
        ),
      ),
    );
  }
}
