import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({Key? key}) : super(key: key);

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  String selectedTab = "All";

  final List<String> tabs = ["All", "Posts", "Mentions"];

  List<Map<String, dynamic>> notifications = [
    {
      "title": "Matriculation",
      "desc": "Welcome to all freshmen!",
      "time": "2 hours ago",
      "type": "Posts",
      "read": false
    },
    {
      "title": "University Committee Meeting",
      "desc": "Reminder: meeting at 10 AM.",
      "time": "3 hours ago",
      "type": "Mentions",
      "read": false
    },
    {
      "title": "ADS",
      "desc": "Academic Development Seminar next week.",
      "time": "5 hours ago",
      "type": "Posts",
      "read": false
    },
    {
      "title": "@you were tagged in a comment",
      "desc": "Check your latest post for a mention.",
      "time": "6 hours ago",
      "type": "Mentions",
      "read": false
    },
    {
      "title": "Weekly Recap",
      "desc": "Here's what happened this week.",
      "time": "Yesterday",
      "type": "Posts",
      "read": false
    },
  ];

  List<Map<String, dynamic>> get filteredNotifications {
    if (selectedTab == "All") return notifications;
    return notifications.where((notif) => notif["type"] == selectedTab).toList();
  }

  void _markAsRead(int index) {
    final notifIndex = notifications.indexOf(filteredNotifications[index]);
    setState(() {
      notifications[notifIndex]['read'] = true;
    });
  }

  void _deleteNotification(int index) {
    final notifIndex = notifications.indexOf(filteredNotifications[index]);
    setState(() {
      notifications.removeAt(notifIndex);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.white,
        title: Text(
          "Notifications",
          style: GoogleFonts.poppins(
            color: Colors.black,
            fontSize: 20,
            fontWeight: FontWeight.w600,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.close, color: Colors.black),
            onPressed: () => Navigator.pop(context),
          )
        ],
      ),
      body: Column(
        children: [
          /// Tabs
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: tabs.map((tab) {
                final isSelected = tab == selectedTab;
                return GestureDetector(
                  onTap: () => setState(() => selectedTab = tab),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: isSelected ? Colors.green.shade100 : Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      tab,
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.w500,
                        color: isSelected ? Colors.green.shade900 : Colors.black54,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 10),

          /// Notification List
          Expanded(
            child: filteredNotifications.isEmpty
                ? Center(
              child: Text(
                "No ${selectedTab.toLowerCase()} notifications.",
                style: GoogleFonts.poppins(fontSize: 16, color: Colors.grey),
              ),
            )
                : ListView.builder(
              itemCount: filteredNotifications.length,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemBuilder: (context, index) {
                final notif = filteredNotifications[index];
                final isRead = notif['read'] as bool? ?? false;

                return Dismissible(
                  key: Key(notif['title']! + index.toString()),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    padding: const EdgeInsets.only(right: 20),
                    alignment: Alignment.centerRight,
                    color: Colors.red,
                    child: const Icon(Icons.delete, color: Colors.white),
                  ),
                  onDismissed: (_) => _deleteNotification(index),
                  child: GestureDetector(
                    onTap: () => _markAsRead(index),
                    child: Container(
                      margin: const EdgeInsets.symmetric(vertical: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isRead ? Colors.grey.shade200 : Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          radius: 20,
                          backgroundColor:
                          isRead ? Colors.grey : Colors.green.shade300,
                          child: Text(
                            notif['title']![0],
                            style: GoogleFonts.poppins(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        title: Text(
                          notif['title']!,
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w600,
                            color: isRead ? Colors.black54 : Colors.black,
                            decoration:
                            isRead ? TextDecoration.lineThrough : null,
                          ),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              notif['desc']!,
                              style: GoogleFonts.poppins(
                                fontSize: 13,
                                color: Colors.grey.shade700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              notif['time']!,
                              style: GoogleFonts.poppins(
                                fontSize: 11,
                                color: Colors.grey,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
