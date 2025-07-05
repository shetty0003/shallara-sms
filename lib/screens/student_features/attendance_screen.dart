import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:percent_indicator/percent_indicator.dart';

class AttendanceScreen extends StatelessWidget {
  const AttendanceScreen({super.key});

  final double attendancePercent = 0.85;
  final int presentDays = 42;
  final int absentDays = 5;
  final int lateDays = 3;

  final List<Map<String, String>> attendanceHistory = const [
    {"date": "June 20, 2025", "status": "Present"},
    {"date": "June 21, 2025", "status": "Absent"},
    {"date": "June 22, 2025", "status": "Late"},
    {"date": "June 23, 2025", "status": "Present"},
    {"date": "June 24, 2025", "status": "Present"},
    {"date": "June 25, 2025", "status": "Present"},
  ];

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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("My Attendance"),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
      ),
      backgroundColor: Colors.grey.shade100,
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              /// Circular Progress
              CircularPercentIndicator(
                radius: 80.0,
                lineWidth: 12.0,
                percent: attendancePercent,
                animation: true,
                center: Text(
                  "${(attendancePercent * 100).toInt()}%",
                  style: GoogleFonts.poppins(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                progressColor: Colors.teal,
                backgroundColor: Colors.teal.shade100,
                circularStrokeCap: CircularStrokeCap.round,
              ),
              const SizedBox(height: 20),

              /// Stats
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _statBox("Present", presentDays, Colors.green),
                  _statBox("Absent", absentDays, Colors.red),
                  _statBox("Late", lateDays, Colors.orange),
                ],
              ),
              const SizedBox(height: 30),

              /// History
              Align(
                alignment: Alignment.centerLeft,
                child: Text("Attendance History", style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.w600)),
              ),
              const SizedBox(height: 10),

              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: attendanceHistory.length,
                itemBuilder: (context, index) {
                  final record = attendanceHistory[index];
                  final color = statusColor(record["status"]!);
                  return Card(
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    child: ListTile(
                      leading: statusIcon(record["status"]!),
                      title: Text(record["date"]!, style: GoogleFonts.poppins()),
                      trailing: Text(
                        record["status"]!,
                        style: GoogleFonts.poppins(color: color, fontWeight: FontWeight.w600),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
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
}
