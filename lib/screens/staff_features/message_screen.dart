import 'package:flutter/material.dart';
import 'package:shallara/shared/chat_screen.dart';
import 'package:shallara/shared/messaging.dart';

class TeacherMessageScreen extends StatefulWidget {
  const TeacherMessageScreen({super.key});

  @override
  State<TeacherMessageScreen> createState() => _TeacherMessageScreenState();
}

class _TeacherMessageScreenState extends State<TeacherMessageScreen> {
  // Created once so rebuilds don't re-subscribe to Firestore.
  late final Stream<List<Msg>> _mine = Messaging.mine();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Parent Messages'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<List<Msg>>(
        stream: _mine,
        builder: (context, snap) {
          if (snap.hasError) {
            return const Center(child: Text('Could not load messages.'));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final convs = Messaging.conversations(snap.data!);
          if (convs.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No messages yet. Parents who message you will appear here.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: convs.length,
            itemBuilder: (context, i) {
              final c = convs[i];
              final name = c.otherName.isEmpty ? 'Parent' : c.otherName;

              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Colors.teal.shade50,
                    child: Text(name[0].toUpperCase()),
                  ),
                  title: Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(
                    c.lastText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: c.unreadCount > 0 ? FontWeight.bold : FontWeight.normal,
                      color: c.unreadCount > 0 ? Colors.black87 : Colors.black54,
                    ),
                  ),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (c.unreadCount > 0)
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: const BoxDecoration(
                            color: Colors.teal,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            '${c.unreadCount}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        )
                      else
                        const Icon(Icons.chevron_right, color: Colors.grey),
                    ],
                  ),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ChatScreen(
                        otherUid: c.otherId,
                        otherName: name,
                        otherRole: 'parent',
                        subtitle: 'Parent',
                      ),
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}