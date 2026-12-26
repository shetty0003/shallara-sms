import 'package:cloud_firestore/cloud_firestore.dart';

const timetableDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri'];

const timetableSubjects = [
  'Mathematics',
  'English',
  'Biology',
  'Physics',
  'Chemistry',
  'Economics',
  'Geography',
];

const _dayNames = {
  'Mon': 'Monday',
  'Tue': 'Tuesday',
  'Wed': 'Wednesday',
  'Thu': 'Thursday',
  'Fri': 'Friday',
};

String dayName(String d) => _dayNames[d] ?? d;

// 'HH:mm' to minutes after midnight, or -1 if it isn't a valid time.
int minutesOf(String hhmm) {
  final p = hhmm.split(':');
  if (p.length != 2) return -1;
  final h = int.tryParse(p[0]);
  final m = int.tryParse(p[1]);
  if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) return -1;
  return h * 60 + m;
}

class Period {
  final String day;
  final String start; // HH:mm
  final String end; // HH:mm
  final String subject;
  final String teacherUid;
  final String teacherName;
  final String room;

  const Period({
    required this.day,
    required this.start,
    required this.end,
    required this.subject,
    required this.teacherUid,
    required this.teacherName,
    required this.room,
  });

  factory Period.fromMap(Map<String, dynamic> m) => Period(
    day: (m['day'] ?? '').toString(),
    start: (m['start'] ?? '').toString(),
    end: (m['end'] ?? '').toString(),
    subject: (m['subject'] ?? '').toString(),
    teacherUid: (m['teacherUid'] ?? '').toString(),
    teacherName: (m['teacherName'] ?? '').toString(),
    room: (m['room'] ?? '').toString(),
  );

  Map<String, dynamic> toMap() => {
    'day': day,
    'start': start,
    'end': end,
    'subject': subject,
    'teacherUid': teacherUid,
    'teacherName': teacherName,
    'room': room,
  };

  int get startMin => minutesOf(start);
  int get endMin => minutesOf(end);
  int get dayIndex => timetableDays.indexOf(day);
}

// One timetable per class, year and term.
String timetableDocId(String classId, String year, String term) =>
    '${classId}__${year}__${term.replaceAll(' ', '').toLowerCase()}';

class ClassTimetable {
  final String id;
  final String classId;
  final String className;
  final String grade;
  final String year;
  final String term;
  final bool published;
  final List<String> teacherUids;
  final List<Period> periods;

  const ClassTimetable({
    required this.id,
    required this.classId,
    required this.className,
    required this.grade,
    required this.year,
    required this.term,
    required this.published,
    required this.teacherUids,
    required this.periods,
  });

  factory ClassTimetable.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? <String, dynamic>{};
    return ClassTimetable(
      id: doc.id,
      classId: (d['classId'] ?? '').toString(),
      className: (d['className'] ?? '').toString(),
      grade: (d['grade'] ?? '').toString(),
      year: (d['year'] ?? '').toString(),
      term: (d['term'] ?? '').toString(),
      published: d['published'] == true,
      teacherUids: ((d['teacherUids'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      periods: ((d['periods'] as List?) ?? const [])
          .whereType<Map>()
          .map((m) => Period.fromMap(Map<String, dynamic>.from(m)))
          .toList(),
    );
  }
}

// A message if the period overlaps another one on the same day, else null.
String? clashFor(List<Period> periods, Period p, {int? ignoreIndex}) {
  for (var i = 0; i < periods.length; i++) {
    if (i == ignoreIndex) continue;
    final o = periods[i];
    if (o.day != p.day) continue;
    if (p.startMin < o.endMin && o.startMin < p.endMin) {
      return '${o.subject} is already ${o.start} to ${o.end} on ${dayName(o.day)}.';
    }
  }
  return null;
}