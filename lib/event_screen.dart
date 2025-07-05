import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:table_calendar/table_calendar.dart';

class Event {
  final String title;
  final String date;
  final String category;
  final String location;
  final String description;
  final String image;

  Event({
    required this.title,
    required this.date,
    required this.category,
    required this.location,
    required this.description,
    required this.image,
  });
}

class EventScreen extends StatefulWidget {
  const EventScreen({super.key});

  @override
  _EventScreenState createState() => _EventScreenState();
}

class _EventScreenState extends State<EventScreen> {
  DateTime _focusedDay = DateTime.now();
  DateTime? _selectedDay;
  String _selectedCategory = 'All';

  final List<Event> events = [
    Event(
      title: 'Science Fair 2025',
      date: '2025-07-14',
      category: 'Academic',
      location: 'Main Hall',
      description: 'A showcase of projects from students.',
      image: 'assets/explore.jpg',
    ),
    Event(
      title: 'Football Tournament',
      date: '2025-07-18',
      category: 'Sports',
      location: 'School Field',
      description: 'Inter-house football finals.',
      image: 'assets/banner.jpg',
    ),
    Event(
      title: 'Music Festival',
      date: '2025-07-20',
      category: 'Arts',
      location: 'Auditorium',
      description: 'Students perform music and drama.',
      image: 'assets/student_life.jpg',
    ),
  ];

  List<Event> get filteredEvents {
    return events.where((e) {
      final matchDate = _selectedDay == null || DateTime.parse(e.date) == _selectedDay;
      final matchCategory = _selectedCategory == 'All' || e.category == _selectedCategory;
      return matchDate && matchCategory;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: const Text('Event Calendar'),
        backgroundColor: Colors.deepPurple,
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.filter_alt),
            onSelected: (value) => setState(() => _selectedCategory = value),
            itemBuilder: (context) => [
              'All', 'Academic', 'Sports', 'Arts'
            ].map((cat) => PopupMenuItem(value: cat, child: Text(cat))).toList(),
          ),
        ],
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: TableCalendar(
              firstDay: DateTime.utc(2020, 1, 1),
              lastDay: DateTime.utc(2030, 12, 31),
              focusedDay: _focusedDay,
              selectedDayPredicate: (day) => isSameDay(_selectedDay, day),
              onDaySelected: (selectedDay, focusedDay) => setState(() {
                _selectedDay = selectedDay;
                _focusedDay = focusedDay;
              }),
              calendarStyle: CalendarStyle(
                todayDecoration: BoxDecoration(color: Colors.deepPurple.shade300, shape: BoxShape.circle),
                selectedDecoration: BoxDecoration(color: Colors.deepPurple, shape: BoxShape.circle),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.all(16),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                    (context, index) {
                  final event = filteredEvents[index];
                  return EventCard(event: event);
                },
                childCount: filteredEvents.length,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class EventCard extends StatelessWidget {
  final Event event;

  const EventCard({required this.event});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 3,
      child: Column(
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            child: Image.asset(event.image, height: 160, width: double.infinity, fit: BoxFit.cover),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(event.title, style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(Icons.calendar_today, size: 14, color: Colors.grey),
                    const SizedBox(width: 6),
                    Text(event.date, style: TextStyle(color: Colors.grey.shade700)),
                  ],
                ),
                Row(
                  children: [
                    const Icon(Icons.location_on, size: 14, color: Colors.grey),
                    const SizedBox(width: 6),
                    Text(event.location, style: TextStyle(color: Colors.grey.shade700)),
                  ],
                ),
                const SizedBox(height: 10),
                Text(event.description, style: const TextStyle(fontSize: 14)),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text("You've RSVPed for ${event.title}")),
                      );
                    },
                    icon: const Icon(Icons.event_available),
                    label: const Text("RSVP"),
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.deepPurple),
                  ),
                )
              ],
            ),
          )
        ],
      ),
    );
  }
}
