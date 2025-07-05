import 'package:flutter/material.dart';

class EmailScreen extends StatelessWidget {
  final List<_EmailItem> emails = [
    _EmailItem(
      sender: "Registrar Office",
      subject: "Course Registration Reminder",
      preview: "Dear student, please complete your registration before Friday...",
      timestamp: "10:34 AM",
    ),
    _EmailItem(
      sender: "Prof. Adams",
      subject: "Assignment Deadline Extended",
      preview: "The due date for your project has been moved to next Wednesday.",
      timestamp: "Yesterday",
    ),
    _EmailItem(
      sender: "Library",
      subject: "Overdue Book Notice",
      preview: "Please return 'Modern Physics' to the library to avoid fines.",
      timestamp: "2 days ago",
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Inbox"),
        backgroundColor: Colors.red,
      ),
      body: ListView.builder(
        itemCount: emails.length,
        itemBuilder: (context, index) {
          final email = emails[index];
          return ListTile(
            leading: const CircleAvatar(child: Icon(Icons.email_outlined)),
            title: Text(email.subject, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text("${email.sender} • ${email.preview}", maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: Text(email.timestamp, style: const TextStyle(fontSize: 12, color: Colors.grey)),
            onTap: () => _showEmailDetail(context, email),
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          // Navigate to compose screen (future)
        },
        backgroundColor: Colors.red,
        child: const Icon(Icons.edit),
      ),
    );
  }

  void _showEmailDetail(BuildContext context, _EmailItem email) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(email.subject),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("From: ${email.sender}", style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(email.preview + "\n\nFull email message would appear here..."),
          ],
        ),
        actions: [
          TextButton(child: const Text("Close"), onPressed: () => Navigator.pop(context)),
        ],
      ),
    );
  }
}

class _EmailItem {
  final String sender;
  final String subject;
  final String preview;
  final String timestamp;

  _EmailItem({
    required this.sender,
    required this.subject,
    required this.preview,
    required this.timestamp,
  });
}
