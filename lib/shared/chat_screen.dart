import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shallara/shared/messaging.dart';

class ChatScreen extends StatefulWidget {
  final String otherUid;
  final String otherName;
  final String otherRole;
  final String subtitle;

  const ChatScreen({
    super.key,
    required this.otherUid,
    required this.otherName,
    required this.otherRole,
    this.subtitle = '',
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _controller = TextEditingController();
  late final Stream<List<Msg>> _stream = Messaging.mine();
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    Messaging.markAsRead(widget.otherUid);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _send() async {
    if (_sending || _controller.text.trim().isEmpty) return;

    setState(() => _sending = true);
    try {
      await Messaging.send(
        otherUid: widget.otherUid,
        otherName: widget.otherName,
        otherRole: widget.otherRole,
        content: _controller.text,
      );
      if (!mounted) return;
      _controller.clear();
    } on StateError catch (e) {
      if (mounted) _snack(e.message.toString());
    } on FirebaseException catch (e) {
      if (mounted) _snack('Message not sent (${e.code}).');
    } catch (_) {
      if (mounted) _snack('Message not sent. Try again.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  static String _timeText(DateTime? t) {
    if (t == null) return 'Sending...';
    final l = t.toLocal();
    return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}'
        '  •  ${l.day}/${l.month}/${l.year}';
  }

  Widget _bubble(Msg m) {
    final isMe = m.senderId == Messaging.me;

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.all(10),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.75,
        ),
        decoration: BoxDecoration(
          color: isMe ? Colors.teal.shade100 : Colors.grey.shade300,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            Text(m.content, style: const TextStyle(fontSize: 15)),
            const SizedBox(height: 2),
            Text(
              _timeText(m.sentAt),
              style: const TextStyle(fontSize: 10, color: Colors.black54),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.otherName, style: const TextStyle(fontSize: 16)),
            if (widget.subtitle.isNotEmpty)
              Text(
                widget.subtitle,
                style: const TextStyle(fontSize: 12, color: Colors.white70),
              ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<List<Msg>>(
              stream: _stream,
              builder: (context, snap) {
                if (snap.hasError) {
                  return const Center(child: Text('Could not load messages.'));
                }
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final thread = Messaging.between(snap.data!, widget.otherUid);
                if (thread.isEmpty) {
                  return const Center(child: Text('No messages yet. Say hello.'));
                }

                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(10),
                  itemCount: thread.length,
                  itemBuilder: (context, i) => _bubble(thread[i]),
                );
              },
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 1000,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: const InputDecoration(
                        hintText: 'Type your message',
                        counterText: '',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton(
                    onPressed: _sending ? null : _send,
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.teal),
                    child: _sending
                        ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                        : const Icon(Icons.send, color: Colors.white),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}