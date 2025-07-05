import 'package:flutter/material.dart';

class TaskScreen extends StatefulWidget {
  const TaskScreen({super.key});

  @override
  State<TaskScreen> createState() => _TaskScreenState();
}

class _TaskScreenState extends State<TaskScreen> {
  final List<_TaskItem> _tasks = [
    _TaskItem(title: "Math Homework", subject: "Mathematics", dueDate: DateTime.now().add(Duration(days: 2))),
    _TaskItem(title: "Science Project", subject: "Biology", dueDate: DateTime.now().add(Duration(days: 5))),
    _TaskItem(title: "Read Chapter 4", subject: "English", dueDate: DateTime.now().add(Duration(days: 1))),
  ];

  void _toggleComplete(int index) {
    setState(() {
      _tasks[index].isCompleted = !_tasks[index].isCompleted;
    });
  }

  void _addTask() {
    // Show dialog or navigate to AddTaskScreen
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("My Tasks"),
        backgroundColor: Colors.red,
      ),
      body: ListView.builder(
        itemCount: _tasks.length,
        itemBuilder: (context, index) {
          final task = _tasks[index];
          return Card(
            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: ListTile(
              leading: Checkbox(
                value: task.isCompleted,
                onChanged: (_) => _toggleComplete(index),
              ),
              title: Text(
                task.title,
                style: TextStyle(
                  decoration: task.isCompleted ? TextDecoration.lineThrough : null,
                ),
              ),
              subtitle: Text("${task.subject} • Due: ${_formatDate(task.dueDate)}"),
              trailing: const Icon(Icons.arrow_forward_ios, size: 14),
              onTap: () {
                // show task detail or edit
              },
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _addTask,
        backgroundColor: Colors.red,
        child: const Icon(Icons.add),
      ),
    );
  }

  String _formatDate(DateTime date) {
    return "${date.day}/${date.month}/${date.year}";
  }
}

class _TaskItem {
  final String title;
  final String subject;
  final DateTime dueDate;
  bool isCompleted;

  _TaskItem({
    required this.title,
    required this.subject,
    required this.dueDate,
    this.isCompleted = false,
  });
}
