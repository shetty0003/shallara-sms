import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class GradeScreen extends StatefulWidget {
  const GradeScreen({super.key});

  @override
  State<GradeScreen> createState() => _GradeScreenState();
}

class _GradeScreenState extends State<GradeScreen> {
  bool isLoading = true;
  List<Map<String, dynamic>> childrenGrades = [];

  String? selectedTerm;
  String? selectedYear;

  final terms = ["1st Term", "2nd Term", "3rd Term"];
  final years = ["2023", "2024", "2025"];

  @override
  void initState() {
    super.initState();
    fetchGrades();
  }

  Future<void> fetchGrades() async {
    try {
      setState(() => isLoading = true);
      final currentUser = FirebaseAuth.instance.currentUser;
      final userDoc = await FirebaseFirestore.instance.collection('users').doc(currentUser!.uid).get();
      final userData = userDoc.data();

      List<Map<String, dynamic>> gradesData = [];

      if (userData?['role'] == 'student') {
        gradesData = await fetchStudentGrades(currentUser.uid, userData);
      } else if (userData?['role'] == 'parent') {
        final List<dynamic> childrenUids = userData?['childrenUids'] ?? [];
        for (final childUid in childrenUids) {
          final childDoc = await FirebaseFirestore.instance.collection('users').doc(childUid).get();
          final childData = childDoc.data();
          if (childData == null) continue;

          final childGrades = await fetchStudentGrades(childUid, childData);
          gradesData.addAll(childGrades);
        }
      }

      setState(() {
        childrenGrades = gradesData;
        isLoading = false;
      });
    } catch (e) {
      setState(() => isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error fetching grades: $e')),
      );
    }
  }

  Future<List<Map<String, dynamic>>> fetchStudentGrades(String uid, Map<String, dynamic>? data) async {
    Query query = FirebaseFirestore.instance.collection('grades').where('studentId', isEqualTo: uid);

    if (selectedTerm != null) {
      query = query.where('term', isEqualTo: selectedTerm);
    }
    if (selectedYear != null) {
      query = query.where('year', isEqualTo: selectedYear);
    }

    final gradeSnapshot = await query.orderBy('timestamp', descending: true).get();

    return [
      {
        'name': "${data?['firstName']} ${data?['lastName']}",
        'customId': data?['customId'],
        'grade': data?['grade'],
        'grades': gradeSnapshot.docs.map((doc) => doc.data()).toList(),
      }
    ];
  }

  Color _gradeColor(dynamic grade) {
    if (grade is num) {
      if (grade >= 70) return Colors.green;
      if (grade >= 60) return Colors.blue;
      if (grade >= 50) return Colors.orange;
      return Colors.red;
    }
    return Colors.grey;
  }

  Color _gradeLetterColor(String letter) {
    switch (letter) {
      case 'A':
        return Colors.green;
      case 'B':
        return Colors.blue;
      case 'C':
        return Colors.orange;
      case 'D':
        return Colors.deepOrange;
      case 'F':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Grades"),
        backgroundColor: Colors.teal,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: selectedTerm,
                    hint: const Text("Filter by Term"),
                    items: terms.map((term) => DropdownMenuItem(value: term, child: Text(term))).toList(),
                    onChanged: (val) {
                      setState(() => selectedTerm = val);
                      fetchGrades();
                    },
                    decoration: const InputDecoration(border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 12)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: selectedYear,
                    hint: const Text("Filter by Year"),
                    items: years.map((year) => DropdownMenuItem(value: year, child: Text(year))).toList(),
                    onChanged: (val) {
                      setState(() => selectedYear = val);
                      fetchGrades();
                    },
                    decoration: const InputDecoration(border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 12)),
                  ),
                ),
              ],
            ),
          ),
          const Divider(),
          Expanded(
            child: isLoading
                ? const Center(child: CircularProgressIndicator())
                : childrenGrades.isEmpty
                ? const Center(child: Text("No grade data found."))
                : ListView.builder(
              itemCount: childrenGrades.length,
              itemBuilder: (context, index) {
                final child = childrenGrades[index];
                final grades = child['grades'] as List<dynamic>;
                final subjects = grades.map((e) => e['subject']).toSet().toList();

                return Card(
                  margin: const EdgeInsets.all(12),
                  child: ExpansionTile(
                    title: Text("${child['name']} (${child['customId']}) - Grade ${child['grade'] ?? ''}"),
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Table(
                            border: TableBorder.all(),
                            defaultColumnWidth: const FixedColumnWidth(120),
                            children: [
                              TableRow(
                                children: [
                                  const TableCell(child: Padding(padding: EdgeInsets.all(8), child: Text(""))),
                                  ...subjects.map((subj) => TableCell(
                                    child: Padding(
                                      padding: const EdgeInsets.all(8),
                                      child: Text(subj, style: const TextStyle(fontWeight: FontWeight.bold)),
                                    ),
                                  ))
                                ],
                              ),
                              ...['test1', 'test2', 'homework', 'classwork', 'exam', 'total', 'grade', 'comment'].map((field) {
                                return TableRow(
                                  children: [
                                    TableCell(
                                      child: Padding(
                                        padding: const EdgeInsets.all(8),
                                        child: Text(field.toUpperCase()),
                                      ),
                                    ),
                                    ...subjects.map((subj) {
                                      final subjGrade = grades.firstWhere((g) => g['subject'] == subj, orElse: () => {});
                                      final value = subjGrade[field] ?? '';

                                      Color? color;
                                      if (field == 'total') {
                                        color = _gradeColor(value);
                                      } else if (field == 'grade') {
                                        color = _gradeLetterColor(value.toString());
                                      }

                                      return TableCell(
                                        child: Padding(
                                          padding: const EdgeInsets.all(8),
                                          child: Text(
                                            value.toString(),
                                            style: TextStyle(color: color),
                                          ),
                                        ),
                                      );
                                    })
                                  ],
                                );
                              }).toList(),
                            ],
                          ),
                        ),
                      )
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
