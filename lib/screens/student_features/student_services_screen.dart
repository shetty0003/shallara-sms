import 'package:flutter/material.dart';

class StudentServicesScreen extends StatelessWidget {
  const StudentServicesScreen({super.key});

  final List<_Service> services = const [
    _Service("My Profile", Icons.person, Colors.blue),
    _Service("Class Timetable", Icons.schedule, Colors.green),
    _Service("Homework", Icons.assignment, Colors.orange),
    _Service("Exam Results", Icons.bar_chart, Colors.red),
    _Service("Fees & Payments", Icons.payment, Colors.purple),
    _Service("Subjects", Icons.menu_book, Colors.teal),
    _Service("Report Card", Icons.insert_chart, Colors.indigo),
    _Service("School Library", Icons.local_library, Colors.brown),
    _Service("Clubs & Sports", Icons.sports_soccer, Colors.deepOrange),
    _Service("E-Learning", Icons.laptop_chromebook, Colors.cyan),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Student Services"),
        backgroundColor: Colors.deepPurple,
      ),
      body: Padding(
        padding: const EdgeInsets.all(12.0),
        child: GridView.count(
          crossAxisCount: 2,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.1,
          children: services.map((service) {
            return GestureDetector(
              onTap: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text("${service.title} clicked")),
                );
              },
              child: Card(
                elevation: 4,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircleAvatar(
                      radius: 28,
                      backgroundColor: service.color.withOpacity(0.1),
                      child: Icon(service.icon, color: service.color, size: 30),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      service.title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}

class _Service {
  final String title;
  final IconData icon;
  final Color color;

  const _Service(this.title, this.icon, this.color);
}
