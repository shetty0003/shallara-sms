import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

const complaintOpen = 'open';
const complaintResolved = 'resolved';

class Complaint {
  final String id;
  final String senderId;
  final String senderName;
  final String senderRole;
  final String subject;
  final String message;
  final String status;
  final String response;
  final DateTime? sentAt;
  final DateTime? resolvedAt;

  const Complaint({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.senderRole,
    required this.subject,
    required this.message,
    required this.status,
    required this.response,
    required this.sentAt,
    required this.resolvedAt,
  });

  bool get isResolved => status == complaintResolved;

  factory Complaint.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    final sent = d['timestamp'];
    final resolved = d['resolvedAt'];

    return Complaint(
      id: doc.id,
      senderId: (d['senderId'] ?? '').toString(),
      senderName: (d['senderName'] ?? 'Unknown').toString(),
      senderRole: (d['senderRole'] ?? '').toString(),
      subject: (d['subject'] ?? 'Complaint').toString(),
      message: (d['message'] ?? '').toString(),
      status: (d['status'] ?? complaintOpen).toString(),
      response: (d['response'] ?? '').toString(),
      sentAt: sent is Timestamp ? sent.toDate() : null,
      resolvedAt: resolved is Timestamp ? resolved.toDate() : null,
    );
  }
}

int byNewest(Complaint a, Complaint b) =>
    (b.sentAt ?? DateTime(0)).compareTo(a.sentAt ?? DateTime(0));

String roleLabel(String role) => switch (role) {
  'student' => 'Student',
  'parent' => 'Parent',
  'staff' => 'Staff',
  _ => 'User',
};

String dateLabel(DateTime? d) =>
    d == null ? '' : DateFormat('d MMM yyyy, HH:mm').format(d.toLocal());