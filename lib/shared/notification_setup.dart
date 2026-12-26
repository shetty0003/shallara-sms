import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

const noticeChannelId = 'school_notices';

final _local = FlutterLocalNotificationsPlugin();

class NotificationSetup {
  // Call once at startup, before PushService.init().
  static Future<void> init() async {
    await _local.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );

    final android = _local.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();

    // The channel must exist with sound on. Pushes use it.
    await android?.createNotificationChannel(
      const AndroidNotificationChannel(
        noticeChannelId,
        'School notices',
        description: 'Notices and events from the school',
        importance: Importance.max,
        playSound: true,
      ),
    );

    await android?.requestNotificationsPermission();

    // When the app is open, Android doesn't show push messages itself.
    // Show them here, with sound.
    FirebaseMessaging.onMessage.listen((message) {
      final n = message.notification;
      if (n == null) return;

      _local.show(
        id: n.hashCode,
        title: n.title,
        body: n.body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            noticeChannelId,
            'School notices',
            channelDescription: 'Notices and events from the school',
            importance: Importance.max,
            priority: Priority.high,
            playSound: true,
          ),
        ),
      );
    });
  }
}