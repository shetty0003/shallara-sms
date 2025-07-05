import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class UploadGradesScreen extends StatefulWidget {
  const UploadGradesScreen({super.key});

  @override
  State<UploadGradesScreen> createState() => _UploadGradesScreenState();
}

class _UploadGradesScreenState extends State<UploadGradesScreen> {
  String? selectedStudentId;
  String? selectedTerm;
  String? selectedYear;
  String? selectedGrade;
  String? selectedSubject;

  final TextEditingController test1Controller = TextEditingController();
  final TextEditingController test2Controller = TextEditingController();
  final TextEditingController hwController = TextEditingController();
  final TextEditingController cwController = TextEditingController();
  final TextEditingController examController = TextEditingController();
  final TextEditingController commentController = TextEditingController();

  final terms = ["1st Term", "2nd Term", "3rd Term"];
  final years = ["2023", "2024", "2025"];

  List<String> teacherSubjects = [];
  List<String> teacherGrades = [];
  List<Map<String, dynamic>> students = [];
  DocumentSnapshot? existingGradeDoc;

  @override
  void initState() {
    super.initState();
    loadTeacherData();
  }

  Future<void> loadTeacherData() async {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final doc = await FirebaseFirestore.instance.collection('users').doc(uid).get();
    final data = doc.data();
    if (data == null) return;

    setState(() {
      teacherSubjects = [data['subject']];
      teacherGrades = List<String>.from(data['grades'] ?? []);
    });
  }

  Future<void> fetchStudents() async {
    if (selectedGrade == null) return;

    final query = await FirebaseFirestore.instance
        .collection('users')
        .where('role', isEqualTo: 'student')
        .where('grade', isEqualTo: selectedGrade)
        .get();

    setState(() {
      students = query.docs.map((doc) {
        final data = doc.data();
        data['uid'] = doc.id;
        return data;
      }).toList();
    });
  }

  String calculateGradeLetter(num total) {
    if (total >= 70) return "A";
    if (total >= 60) return "B";
    if (total >= 50) return "C";
    if (total >= 40) return "D";
    return "F";
  }

  Future<void> checkForExistingGrade() async {
    if (selectedStudentId == null || selectedTerm == null || selectedYear == null || selectedSubject == null) return;

    final query = await FirebaseFirestore.instance
        .collection('grades')
        .where('studentId', isEqualTo: selectedStudentId)
        .where('subject', isEqualTo: selectedSubject)
        .where('term', isEqualTo: selectedTerm)
        .where('year', isEqualTo: selectedYear)
        .limit(1)
        .get();

    if (query.docs.isNotEmpty) {
      final grade = query.docs.first;
      final data = grade.data();

      test1Controller.text = data['test1'].toString();
      test2Controller.text = data['test2'].toString();
      hwController.text = data['homework'].toString();
      cwController.text = data['classwork'].toString();
      examController.text = data['exam'].toString();
      commentController.text = data['comment'] ?? '';

      setState(() => existingGradeDoc = grade);
    } else {
      test1Controller.clear();
      test2Controller.clear();
      hwController.clear();
      cwController.clear();
      examController.clear();
      commentController.clear();

      setState(() => existingGradeDoc = null);
    }
  }

  Future<void> uploadGrade() async {
    if (selectedStudentId == null || selectedTerm == null || selectedYear == null || selectedSubject == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please complete all fields')));
      return;
    }

    final num test1 = num.tryParse(test1Controller.text.trim()) ?? 0;
    final num test2 = num.tryParse(test2Controller.text.trim()) ?? 0;
    final num hw = num.tryParse(hwController.text.trim()) ?? 0;
    final num cw = num.tryParse(cwController.text.trim()) ?? 0;
    final num exam = num.tryParse(examController.text.trim()) ?? 0;
    final num total = test1 + test2 + hw + cw + exam;
    final String letterGrade = calculateGradeLetter(total);

    final student = students.firstWhere((s) => s['uid'] == selectedStudentId);
    final teacher = FirebaseAuth.instance.currentUser!;

    final data = {
      'studentId': selectedStudentId,
      'studentName': "${student['firstName']} ${student['lastName']}",
      'subject': selectedSubject,
      'test1': test1,
      'test2': test2,
      'homework': hw,
      'classwork': cw,
      'exam': exam,
      'total': total,
      'grade': letterGrade,
      'comment': commentController.text.trim(),
      'term': selectedTerm,
      'year': selectedYear,
      'timestamp': FieldValue.serverTimestamp(),
      'teacherId': teacher.uid,
      'teacherEmail': teacher.email,
    };

    if (existingGradeDoc != null) {
      await FirebaseFirestore.instance.collection('grades').doc(existingGradeDoc!.id).update(data);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Grade updated successfully')));
    } else {
      await FirebaseFirestore.instance.collection('grades').add(data);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Grade uploaded successfully')));
    }
  }

  void goToViewGrades() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => GradeTableSelectorScreen(subject: selectedSubject ?? '')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Upload Grades"),
        backgroundColor: Colors.deepPurple,
        actions: [
          IconButton(
            icon: const Icon(Icons.table_chart),
            onPressed: goToViewGrades,
            tooltip: "View Grade Table",
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            DropdownButtonFormField<String>(
              value: selectedSubject,
              decoration: const InputDecoration(labelText: "Subject"),
              items: teacherSubjects.map((subject) => DropdownMenuItem(value: subject, child: Text(subject))).toList(),
              onChanged: (val) => setState(() => selectedSubject = val),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: selectedGrade,
              decoration: const InputDecoration(labelText: "Grade"),
              items: teacherGrades.map((grade) => DropdownMenuItem(value: grade, child: Text("Grade $grade"))).toList(),
              onChanged: (val) async {
                setState(() {
                  selectedGrade = val;
                  selectedStudentId = null;
                });
                await fetchStudents();
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: selectedStudentId,
              decoration: const InputDecoration(labelText: "Select Student"),
              items: students.map((student) {
                return DropdownMenuItem<String>(
                  value: student['uid'],
                  child: Text("${student['firstName']} ${student['lastName']} (${student['customId']})"),
                );
              }).toList(),
              onChanged: (val) async {
                setState(() => selectedStudentId = val);
                await checkForExistingGrade();
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: selectedTerm,
              decoration: const InputDecoration(labelText: "Term"),
              items: terms.map((term) => DropdownMenuItem(value: term, child: Text(term))).toList(),
              onChanged: (val) async {
                setState(() => selectedTerm = val);
                await checkForExistingGrade();
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: selectedYear,
              decoration: const InputDecoration(labelText: "Year"),
              items: years.map((year) => DropdownMenuItem(value: year, child: Text(year))).toList(),
              onChanged: (val) async {
                setState(() => selectedYear = val);
                await checkForExistingGrade();
              },
            ),
            const SizedBox(height: 12),
            TextField(controller: test1Controller, decoration: const InputDecoration(labelText: "Test 1")),
            TextField(controller: test2Controller, decoration: const InputDecoration(labelText: "Test 2")),
            TextField(controller: hwController, decoration: const InputDecoration(labelText: "Homework")),
            TextField(controller: cwController, decoration: const InputDecoration(labelText: "Classwork")),
            TextField(controller: examController, decoration: const InputDecoration(labelText: "Exam")),
            TextField(controller: commentController, decoration: const InputDecoration(labelText: "Teacher Comment")),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              icon: const Icon(Icons.upload),
              label: const Text("Submit Grade"),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.deepPurple),
              onPressed: uploadGrade,
            )
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    test1Controller.dispose();
    test2Controller.dispose();
    hwController.dispose();
    cwController.dispose();
    examController.dispose();
    commentController.dispose();
    super.dispose();
  }
}



class GradeTableSelectorScreen extends StatefulWidget {
  final String subject;
  const GradeTableSelectorScreen({super.key, required this.subject});

  @override
  State<GradeTableSelectorScreen> createState() => _GradeTableSelectorScreenState();
}

class _GradeTableSelectorScreenState extends State<GradeTableSelectorScreen> {
  String? selectedStudentId;
  String? selectedYear;
  String? selectedTerm;
  List<Map<String, dynamic>> students = [];
  final years = ["2023", "2024", "2025"];
  final terms = ["1st Term", "2nd Term", "3rd Term"];

  @override
  void initState() {
    super.initState();
    loadStudents();
  }

  Future<void> loadStudents() async {
    final currentUser = FirebaseAuth.instance.currentUser;
    final userDoc = await FirebaseFirestore.instance.collection('users').doc(currentUser!.uid).get();
    final teacherGrades = List<String>.from(userDoc.data()?['grades'] ?? []);

    final query = await FirebaseFirestore.instance
        .collection('users')
        .where('role', isEqualTo: 'student')
        .where('grade', whereIn: teacherGrades)
        .get();

    setState(() {
      students = query.docs.map((doc) {
        final data = doc.data();
        data['uid'] = doc.id;
        return data;
      }).toList();
    });
  }

  void goToGradeTable() {
    if (selectedStudentId != null && selectedYear != null && selectedTerm != null) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => GradeTableScreen(
            studentId: selectedStudentId!,
            year: selectedYear!,
            term: selectedTerm!,
            subject: widget.subject,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Select Student & Term"), backgroundColor: Colors.teal),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            DropdownButtonFormField<String>(
              value: selectedStudentId,
              decoration: const InputDecoration(labelText: "Select Student"),
              items: students.map((student) {
                return DropdownMenuItem<String>(
                  value: student['uid'],
                  child: Text("${student['firstName']} ${student['lastName']} (${student['customId']})"),
                );
              }).toList(),
              onChanged: (val) => setState(() => selectedStudentId = val),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: selectedTerm,
              decoration: const InputDecoration(labelText: "Select Term"),
              items: terms.map((term) => DropdownMenuItem(value: term, child: Text(term))).toList(),
              onChanged: (val) => setState(() => selectedTerm = val),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: selectedYear,
              decoration: const InputDecoration(labelText: "Select Year"),
              items: years.map((year) => DropdownMenuItem(value: year, child: Text(year))).toList(),
              onChanged: (val) => setState(() => selectedYear = val),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              icon: const Icon(Icons.visibility),
              label: const Text("View Grades"),
              onPressed: goToGradeTable,
              style: ElevatedButton.styleFrom(backgroundColor: Colors.teal),
            )
          ],
        ),
      ),
    );
  }
}

class GradeTableScreen extends StatelessWidget {
  final String studentId;
  final String term;
  final String year;
  final String subject;

  const GradeTableScreen({super.key, required this.studentId, required this.term, required this.year, required this.subject});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Grade Table"), backgroundColor: Colors.teal),
      body: FutureBuilder<QuerySnapshot>(
        future: FirebaseFirestore.instance
            .collection('grades')
            .where('studentId', isEqualTo: studentId)
            .where('subject', isEqualTo: subject)
            .where('term', isEqualTo: term)
            .where('year', isEqualTo: year)
            .get(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return const Center(child: Text("No grades found for selected term/year"));
          }

          final data = snapshot.data!.docs.first.data() as Map<String, dynamic>;

          return Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("Subject: $subject", style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                Table(
                  border: TableBorder.all(),
                  columnWidths: const {
                    0: FlexColumnWidth(2),
                    1: FlexColumnWidth(1)
                  },
                )
              ],
            ),
          );
        },
      ),
    );
  }
}
