import 'package:cloud_firestore/cloud_firestore.dart';

class Audience {
  static const all = 'all';
  static const students = 'students';
  static const staff = 'staff';
  static const parents = 'parents';

  static const options = [all, students, staff, parents];

  static String label(String audience) {
    switch (audience) {
      case 'students':
        return 'Students';
      case 'staff':
        return 'Staff';
      case 'parents':
        return 'Parents';
      default:
        return 'Everyone';
    }
  }
}

// The audience a role belongs to. Unknown roles belong to none.
String audienceForRole(String role) {
  switch (role) {
    case 'student':
      return 'students';
    case 'staff':
      return 'staff';
    case 'parent':
      return 'parents';
    default:
      return '';
  }
}

// Whether a notice should be shown to someone with this role.
bool noticeVisibleTo(Map<String, dynamic> d, String role) {
  if (role == 'admin') return true;
  final audience = (d['audience'] ?? 'all').toString();
  if (audience == 'all') return true;
  final mine = audienceForRole(role);
  return mine.isNotEmpty && audience == mine;
}

// False before the start time or after the end time.
bool noticeInWindow(Map<String, dynamic> d, DateTime now) {
  final ends = d['endsAt'];
  if (ends is Timestamp && ends.toDate().isBefore(now)) return false;

  final starts = d['startsAt'];
  if (starts is Timestamp && starts.toDate().isAfter(now)) return false;

  return true;
}