import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'LoginScreen.dart';

class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _formKey = GlobalKey<FormState>();
  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  final confirmPasswordController = TextEditingController();
  final firstNameController = TextEditingController();
  final lastNameController = TextEditingController();
  final parentIdController = TextEditingController();

  bool isPasswordVisible = false;
  bool isConfirmPasswordVisible = false;
  bool isLoading = false;

  String role = 'student';
  String? grade;
  String? subject;
  List<String> selectedSubjects = [];
  List<String> selectedGradesTaught = [];

  final gradeOptions = List.generate(12, (i) => "Grade ${i + 1}");
  final subjectOptions = [
    "Mathematics",
    "English",
    "Biology",
    "Physics",
    "Chemistry",
    "Economics",
    "Geography"
  ];

  Future<String> generateCustomId(String role) async {
    final counterRef = FirebaseFirestore.instance.collection('counters').doc(role);
    final snapshot = await counterRef.get();
    int current = snapshot.exists ? snapshot['count'] : 0;
    int newCount = current + 1;
    await counterRef.set({'count': newCount});
    String prefix;

    if (role == 'student') {
      prefix = 'stu-';
    } else if (role == 'staff') {
      prefix = 'sss-';
    } else if (role == 'parent') {
      prefix = 'par-';
    } else {
      prefix = 'usr-';
    }

    return '$prefix${newCount.toString().padLeft(3, '0')}';
  }

  Future<void> signUp() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => isLoading = true);

    try {
      final credential = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: emailController.text.trim(),
        password: passwordController.text.trim(),
      );

      final uid = credential.user!.uid;
      final customId = await generateCustomId(role);

      final data = {
        'uid': uid,
        'email': emailController.text.trim(),
        'firstName': firstNameController.text.trim(),
        'lastName': lastNameController.text.trim(),
        'role': role,
        'customId': customId,
        'createdAt': FieldValue.serverTimestamp(),
      };

      if (role == 'student') {
        data['grade'] = grade ?? '';
        data['subjects'] = selectedSubjects;
        data['parentId'] = parentIdController.text.trim();

        final query = await FirebaseFirestore.instance
            .collection('users')
            .where('customId', isEqualTo: parentIdController.text.trim())
            .where('role', isEqualTo: 'parent')
            .limit(1)
            .get();

        if (query.docs.isEmpty) {
          showError('Parent ID not found. Please check again.');
          setState(() => isLoading = false);
          return;
        }

        final parentUid = query.docs.first.id;
        data['parentUid'] = parentUid;

        await FirebaseFirestore.instance.collection('users').doc(parentUid).update({
          'childrenUids': FieldValue.arrayUnion([uid]),
        });
      } else if (role == 'staff') {
        data['subject'] = subject ?? '';
        data['grades'] = selectedGradesTaught;
      }

      await FirebaseFirestore.instance.collection('users').doc(uid).set(data);
      showCustomIdDialog(customId);
    } catch (e) {
      showError("Error: ${e.toString()}");
    } finally {
      setState(() => isLoading = false);
    }
  }

  void showCustomIdDialog(String id) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("🎉 Account Created"),
        content: Row(
          children: [
            Expanded(
              child: Text("Your ID: $id", style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
            IconButton(
              icon: const Icon(Icons.copy),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: id));
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text("Copied to clipboard")),
                );
              },
            )
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  void showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red[800],
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  Widget buildInputField(TextEditingController controller, String label,
      {bool isPassword = false, bool isConfirm = false}) {
    final isVisible = isConfirm ? isConfirmPasswordVisible : isPasswordVisible;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: TextFormField(
        controller: controller,
        obscureText: isPassword ? !isVisible : false,
        validator: (value) {
          if (value == null || value.isEmpty) return 'Required';
          if (isConfirm && value != passwordController.text) return 'Passwords do not match';
          return null;
        },
        style: GoogleFonts.poppins(),
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: isPassword
              ? IconButton(
            icon: Icon(isVisible ? Icons.visibility : Icons.visibility_off),
            onPressed: () {
              setState(() {
                if (isConfirm) {
                  isConfirmPasswordVisible = !isConfirmPasswordVisible;
                } else {
                  isPasswordVisible = !isPasswordVisible;
                }
              });
            },
          )
              : null,
          filled: true,
          fillColor: Colors.grey[100],
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }

  Widget buildCheckboxList(String label, List<String> options, List<String> selectedList) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: options.map((option) {
        return CheckboxListTile(
          title: Text(option),
          value: selectedList.contains(option),
          onChanged: (val) {
            setState(() {
              if (val == true) {
                selectedList.add(option);
              } else {
                selectedList.remove(option);
              }
            });
          },
        );
      }).toList(),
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
                          buildInputField(firstNameController, "First Name"),
                          buildInputField(lastNameController, "Last Name"),
                          buildInputField(emailController, "Email"),
                          buildInputField(passwordController, "Password", isPassword: true),
                          buildInputField(confirmPasswordController, "Confirm Password", isPassword: true, isConfirm: true),
                          const SizedBox(height: 10),
                          DropdownButtonFormField<String>(
                            value: role,
                            decoration: const InputDecoration(labelText: "Select Role"),
                            items: const [
                              DropdownMenuItem(value: 'student', child: Text("Student")),
                              DropdownMenuItem(value: 'parent', child: Text("Parent")),
                              DropdownMenuItem(value: 'staff', child: Text("Staff")),
                            ],
                            onChanged: (val) => setState(() => role = val!),
                          ),
                          if (role == 'student') ...[
                            const SizedBox(height: 10),
                            DropdownButtonFormField<String>(
                              value: gradeOptions.contains(grade) ? grade : null,
                              decoration: const InputDecoration(labelText: "Select Grade"),
                              items: gradeOptions.map((g) => DropdownMenuItem(value: g, child: Text(g))).toList(),
                              onChanged: (val) => setState(() => grade = val),
                            ),
                            buildCheckboxList("Subjects", subjectOptions, selectedSubjects),
                            buildInputField(parentIdController, "Parent ID"),
                          ],
                          if (role == 'staff') ...[
                            const SizedBox(height: 10),
                            DropdownButtonFormField<String>(
                              value: subject,
                              decoration: const InputDecoration(labelText: "Subject Taught"),
                              items: subjectOptions.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                              onChanged: (val) => setState(() => subject = val),
                            ),
                            buildCheckboxList("Grades Taught", gradeOptions, selectedGradesTaught),
                          ],
                          const SizedBox(height: 20),
                          SizedBox(
                            width: double.infinity,
                            height: 50,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFFFFAE5),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              onPressed: signUp,
                              child: Text("CREATE ACCOUNT", style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
                            ),
                          ),
                          const SizedBox(height: 16),
                          TextButton(
                            onPressed: () => Navigator.pushReplacement(
                              context,
                              MaterialPageRoute(builder: (_) => const LoginScreen()),
                            ),
                            child: const Text("Already have an account? Login"),
                          ),
                        ],
                      ),
                    ),
                  )
                ],
              ),
            ),
            if (isLoading)
              Container(
                color: Colors.black45,
                child: const Center(child: CircularProgressIndicator()),
              )
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    confirmPasswordController.dispose();
    firstNameController.dispose();
    lastNameController.dispose();
    parentIdController.dispose();
    super.dispose();
  }
}
