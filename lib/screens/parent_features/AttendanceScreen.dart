import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:percent_indicator/percent_indicator.dart';

class ParentAttendanceScreen extends StatefulWidget {
  const ParentAttendanceScreen({super.key});

  @override
  State<ParentAttendanceScreen> createState() => _ParentAttendanceScreenState();
}

class _ParentAttendanceScreenState extends State<ParentAttendanceScreen> {
  bool isLoading = true;
  List<Map<String, dynamic>> childrenData = [];

  String? selectedTerm;
  String? selectedYear;

  final terms = ["1st Term", "2nd Term", "3rd Term"];
  final years = ["2023", "2024", "2025"];

  @override
  void initState() {
    super.initState();
    fetchChildren();
  }

  Future<void> fetchChildren() async {
    setState(() => isLoading = true);

    final uid = FirebaseAuth.instance.currentUser!.uid;
    final parentDoc = await FirebaseFirestore.instance.collection('users').doc(uid).get();
    final List<dynamic> childrenUids = parentDoc.data()?['childrenUids'] ?? [];

    if (childrenUids.isEmpty) {
      setState(() {
        isLoading = false;
        childrenData = [];
      });
      return;
    }

    final query = await FirebaseFirestore.instance
        .collection('users')
        .where(FieldPath.documentId, whereIn: childrenUids)
        .get();

    final List<Map<String, dynamic>> temp = [];

    for (var childDoc in query.docs) {
      final childData = childDoc.data();

      Query attendanceQuery = FirebaseFirestore.instance
          .collection('attendance')
          .where('studentId', isEqualTo: childDoc.id);

      if (selectedTerm != null) {
        attendanceQuery = attendanceQuery.where('term', isEqualTo: selectedTerm);
      }
      if (selectedYear != null) {
        attendanceQuery = attendanceQuery.where('year', isEqualTo: selectedYear);
      }

      attendanceQuery = attendanceQuery.orderBy('date', descending: true);

      final attendanceSnapshot = await attendanceQuery.get();

      final records = attendanceSnapshot.docs.map((e) => {
        'date': e['date'],
        'status': e['status'],
      }).toList();

      // Calculate stats
      int presentCount = records.where((r) => r['status'] == 'Present').length;
      int absentCount = records.where((r) => r['status'] == 'Absent').length;
      int lateCount = records.where((r) => r['status'] == 'Late').length;
      int totalDays = records.length;
      double attendancePercent = totalDays > 0 ? presentCount / totalDays : 0;

      temp.add({
        'name': "${childData['firstName']} ${childData['lastName']}",
        'customId': childData['customId'],
        'records': records,
        'present': presentCount,
        'absent': absentCount,
        'late': lateCount,
        'attendancePercent': attendancePercent,
      });
    }

    setState(() {
      childrenData = temp;
      isLoading = false;
    });
  }

  Color statusColor(String status) {
    switch (status) {
      case "Present":
        return Colors.green;
      case "Absent":
        return Colors.red;
      case "Late":
        return Colors.orange;
      default:
        return Colors.grey;
    }
  }

  Icon statusIcon(String status) {
    switch (status) {
      case "Present":
        return const Icon(Icons.check_circle, color: Colors.green);
      case "Absent":
        return const Icon(Icons.cancel, color: Colors.red);
      case "Late":
        return const Icon(Icons.access_time, color: Colors.orange);
      default:
        return const Icon(Icons.help_outline);
    }
  }

  Widget _statBox(String label, int count, Color color) {
    return Column(
      children: [
        CircleAvatar(
          backgroundColor: color.withOpacity(0.1),
          child: Icon(Icons.circle, color: color, size: 16),
        ),
        const SizedBox(height: 6),
        Text(
          "$count",
          style: GoogleFonts.poppins(fontWeight: FontWeight.bold),
        ),
        Text(
          label,
          style: GoogleFonts.poppins(fontSize: 12),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Children Attendance"),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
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
                    items: terms
                        .map((term) => DropdownMenuItem(value: term, child: Text(term)))
                        .toList(),
                    onChanged: (val) {
                      setState(() => selectedTerm = val);
                      fetchChildren();
                    },
                    decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: selectedYear,
                    hint: const Text("Filter by Year"),
                    items: years
                        .map((year) => DropdownMenuItem(value: year, child: Text(year)))
                        .toList(),
                    onChanged: (val) {
                      setState(() => selectedYear = val);
                      fetchChildren();
                    },
                    decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        contentPadding: EdgeInsets.symmetric(horizontal: 12)),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: isLoading
                ? const Center(child: CircularProgressIndicator())
                : childrenData.isEmpty
                ? const Center(child: Text("No children data found."))
                : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: childrenData.length,
              itemBuilder: (context, index) {
                final child = childrenData[index];
                return Card(
                  margin: const EdgeInsets.only(bottom: 16),
                  child: ExpansionTile(
                    title: Text(
                      "${child['name']} (${child['customId']})",
                      style: GoogleFonts.poppins(fontWeight: FontWeight.bold),
                    ),
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            CircularPercentIndicator(
                              radius: 70,
                              lineWidth: 10,
                              percent: child['attendancePercent'],
                              animation: true,
                              center: Text(
                                "${(child['attendancePercent'] * 100).toInt()}%",
                                style: GoogleFonts.poppins(
                                    fontSize: 20, fontWeight: FontWeight.bold),
                              ),
                              progressColor: Colors.teal,
                              backgroundColor: Colors.teal.shade100,
                              circularStrokeCap: CircularStrokeCap.round,
                            ),
                            const SizedBox(height: 20),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                _statBox(
                                    "Present", child['present'], Colors.green),
                                _statBox("Absent", child['absent'], Colors.red),
                                _statBox("Late", child['late'], Colors.orange),
                              ],
                            ),
                            const SizedBox(height: 20),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Text("Attendance History",
                                  style: GoogleFonts.poppins(
                                      fontSize: 16, fontWeight: FontWeight.w600)),
                            ),
                            const SizedBox(height: 10),
                            ListView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: (child['records'] as List).length,
                              itemBuilder: (context, i) {
                                final record = child['records'][i];
                                final color = statusColor(record['status']);
                                return Card(
                                  margin:
                                  const EdgeInsets.symmetric(vertical: 6),
                                  child: ListTile(
                                    leading: statusIcon(record['status']),
                                    title: Text(record['date'],
                                        style: GoogleFonts.poppins()),
                                    trailing: Text(record['status'],
                                        style: GoogleFonts.poppins(
                                            color: color,
                                            fontWeight: FontWeight.w600)),
                                  ),
                                );
                              },
                            )
                          ],
                        ),
                      )
                    ],
                  ),
                );
              },
            ),
          )
        ],
      ),
    );
  }
}
