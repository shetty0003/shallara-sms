import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:shallara/shared/push_service.dart';
import 'signup_screen.dart';

// An error with a message that is safe to show the user.
class LoginException implements Exception {
  final String message;
  const LoginException(this.message);

  @override
  String toString() => message;
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _inputController = TextEditingController();
  final _passwordController = TextEditingController();

  // Role IDs: adm-001, par-001, stu-1023, sss-002
  static final _idRegex = RegExp(r'^(adm|par|stu|sss)-\d+$');

  bool _isLoading = false;
  bool _isPasswordVisible = false;
  bool _rememberMe = false;

  @override
  void initState() {
    super.initState();
    _loadSavedCredentials();
  }

  @override
  void dispose() {
    _inputController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _loadSavedCredentials() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('savedPassword'); // purge plaintext passwords saved by older builds
    if (!mounted) return;
    final remember = prefs.getBool('rememberMe') ?? false;
    setState(() {
      _rememberMe = remember;
      if (remember) {
        _inputController.text = prefs.getString('savedInput') ?? '';
      }
    });
  }

  Future<void> _saveCredentials(String input) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('savedPassword');
    if (_rememberMe) {
      await prefs.setBool('rememberMe', true);
      await prefs.setString('savedInput', input);
    } else {
      await prefs.remove('rememberMe');
      await prefs.remove('savedInput');
    }
  }

  // Turns what the user typed into an email address.
  // An email is used as-is. A role ID is looked up in login_ids.
  Future<String> _resolveEmail(String input) async {
    if (input.contains('@')) return input;

    final id = input.toLowerCase();
    if (!_idRegex.hasMatch(id)) {
      throw const LoginException('Enter your email or an ID like adm-001.');
    }

    final DocumentSnapshot<Map<String, dynamic>> doc;
    try {
      doc = await FirebaseFirestore.instance.collection('login_ids').doc(id).get();
    } on FirebaseException catch (e) {
      debugPrint('login_ids lookup failed for "$id": ${e.code} ${e.message}');
      if (e.code == 'permission-denied') {
        throw const LoginException(
          'The database is blocking the ID lookup. Contact the school office.',
        );
      }
      if (e.code == 'unavailable') {
        throw const LoginException('No internet connection. Try again.');
      }
      throw LoginException('Could not look up "$id" (${e.code}). Try again.');
    }

    if (!doc.exists) {
      debugPrint('login_ids/$id does not exist');
      throw LoginException(
        'The ID "$id" is not registered yet. Ask the admin to run "Sync login IDs".',
      );
    }

    final email = doc.data()?['email'];
    if (email is! String || email.trim().isEmpty) {
      debugPrint('login_ids/$id exists but has no valid email field: ${doc.data()}');
      throw LoginException('The ID "$id" has no email set. Ask the admin to fix it.');
    }

    return email.trim();
  }

  // Reads the role from the user's document and returns the dashboard route.
  Future<String> _routeForUser(String uid) async {
    final DocumentSnapshot<Map<String, dynamic>> doc;
    try {
      doc = await FirebaseFirestore.instance.collection('users').doc(uid).get();
    } on FirebaseException catch (e) {
      debugPrint('users/$uid read failed: ${e.code} ${e.message}');
      if (e.code == 'permission-denied') {
        throw const LoginException(
          'Your profile could not be read. Contact the school office.',
        );
      }
      throw LoginException('Could not load your profile (${e.code}). Try again.');
    }

    if (!doc.exists) {
      debugPrint('users/$uid does not exist');
      throw const LoginException(
        'Your profile is missing. Ask the admin to create it.',
      );
    }

    final data = doc.data() ?? {};
    if (data['suspended'] == true) {
      throw const LoginException(
        'This account has been suspended. Contact the school office.',
      );
    }

    final role = (data['role'] ?? '').toString().toLowerCase();
    switch (role) {
      case 'admin':
        return '/admin';
      case 'staff':
        return '/staff';
      case 'parent':
        return '/parent';
      case 'student':
        return '/student';
      default:
        debugPrint('users/$uid has unknown role: "$role"');
        throw LoginException(
          'Your account has no valid role (found "${role.isEmpty ? 'none' : role}"). '
              'Ask the admin to check it.',
        );
    }
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);
    try {
      final input = _inputController.text.trim();
      final email = await _resolveEmail(input);

      final cred = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email,
        password: _passwordController.text, // not trimmed
      );

      final uid = cred.user?.uid;
      if (uid == null) throw const LoginException('Login failed. Try again.');

      final route = await _routeForUser(uid);
      await PushService.updateToken(uid);

      await _saveCredentials(input);
      if (!mounted) return;
      Navigator.pushReplacementNamed(context, route);
    } on LoginException catch (e) {
      await _signOutIfSignedIn();
      if (mounted) _showError(e.message);
    } on FirebaseAuthException catch (e) {
      debugPrint('sign-in failed: ${e.code} ${e.message}');
      if (mounted) _showError(_authMessage(e));
    } on FirebaseException catch (e) {
      debugPrint('firebase error during login: ${e.code} ${e.message}');
      await _signOutIfSignedIn();
      if (mounted) _showError('Something went wrong (${e.code}). Try again.');
    } catch (e) {
      debugPrint('unexpected login error: $e');
      await _signOutIfSignedIn();
      if (mounted) _showError('An unexpected error occurred. Try again.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _signOutIfSignedIn() async {
    if (FirebaseAuth.instance.currentUser != null) {
      await FirebaseAuth.instance.signOut();
    }
  }

  String _authMessage(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-credential':
      case 'invalid-email':
      case 'wrong-password':
      case 'user-not-found':
        return 'Incorrect email/ID or password.';
      case 'too-many-requests':
        return 'Too many attempts. Try again later.';
      case 'user-disabled':
        return 'This account has been disabled.';
      case 'network-request-failed':
        return 'No internet connection.';
      default:
        return 'Login failed (${e.code}).';
    }
  }

  Future<void> _resetPassword() async {
    try {
      final email = await _resolveEmail(_inputController.text.trim());
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      if (!mounted) return;
      _showSuccess('Password reset email sent.');
    } on LoginException catch (e) {
      if (mounted) _showError(e.message);
    } on FirebaseAuthException catch (e) {
      if (mounted) _showError(_authMessage(e));
    } catch (_) {
      if (mounted) _showError('Enter your email or ID first.');
    }
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: Colors.red[800],
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  void _showSuccess(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: Colors.green[800],
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: Stack(
        children: [
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFFB0C4DE), Color(0xFF4682B4)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
          ),
          SafeArea(
            child: SingleChildScrollView(
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: size.width > 600 ? size.width * 0.2 : 24,
                  vertical: 24,
                ),
                child: Column(
                  children: [
                    const SizedBox(height: 20),
                    Image.asset(
                      'assets/shallara_logo.png',
                      height: 100,
                    ).animate().fadeIn(duration: 300.ms).scale(begin: const Offset(0.9, 0.9)),
                    const SizedBox(height: 20),
                    Text(
                      'Welcome Back!',
                      style: GoogleFonts.poppins(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Login with your email or ID',
                      style: GoogleFonts.poppins(fontSize: 16, color: Colors.white70),
                    ),
                    const SizedBox(height: 48),
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.95),
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.05),
                            blurRadius: 12,
                            spreadRadius: 4,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          children: [
                            TextFormField(
                              controller: _inputController,
                              keyboardType: TextInputType.emailAddress,
                              autocorrect: false,
                              validator: (value) => (value == null || value.trim().isEmpty)
                                  ? 'Enter your email or ID'
                                  : null,
                              style: GoogleFonts.poppins(),
                              decoration: InputDecoration(
                                labelText: 'Email or ID',
                                hintText: 'e.g. adm-001',
                                prefixIcon: const Icon(Icons.person_outline),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                filled: true,
                                fillColor: Colors.grey[100],
                              ),
                            ),
                            const SizedBox(height: 20),
                            TextFormField(
                              controller: _passwordController,
                              obscureText: !_isPasswordVisible,
                              validator: (value) => (value == null || value.length < 6)
                                  ? 'Enter valid password'
                                  : null,
                              style: GoogleFonts.poppins(),
                              decoration: InputDecoration(
                                labelText: 'Password',
                                prefixIcon: const Icon(Icons.lock_outline),
                                suffixIcon: IconButton(
                                  icon: Icon(_isPasswordVisible
                                      ? Icons.visibility
                                      : Icons.visibility_off),
                                  onPressed: () =>
                                      setState(() => _isPasswordVisible = !_isPasswordVisible),
                                ),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                filled: true,
                                fillColor: Colors.grey[100],
                              ),
                            ),
                            const SizedBox(height: 16),
                            Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              runSpacing: 8,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Checkbox(
                                      value: _rememberMe,
                                      onChanged: (val) =>
                                          setState(() => _rememberMe = val ?? false),
                                    ),
                                    const Text('Remember me'),
                                  ],
                                ),
                                TextButton(
                                  onPressed: _resetPassword,
                                  child: const Text('Forgot password?'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 20),
                            SizedBox(
                              width: double.infinity,
                              height: 50,
                              child: ElevatedButton(
                                onPressed: _isLoading ? null : _login,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFFFFFAE5),
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12)),
                                ),
                                child: _isLoading
                                    ? const CircularProgressIndicator(color: Color(0xFF4682B4))
                                    : Text('LOGIN',
                                    style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
                              ),
                            ),
                            const SizedBox(height: 24),
                            RichText(
                              text: TextSpan(
                                text: "Don't have an account? ",
                                style: GoogleFonts.poppins(color: Colors.black54),
                                children: [
                                  TextSpan(
                                    text: 'Sign Up',
                                    style: GoogleFonts.poppins(
                                      color: const Color(0xFF4682B4),
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ).clickable(() {
                              Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => const SignUpScreen()),
                              );
                            }),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

extension ClickableExtensions on Widget {
  Widget clickable(VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: this,
      ),
    );
  }
}
