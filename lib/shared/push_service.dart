import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:http/http.dart' as http;

class PushService {
  // Replace with your Worker URL, ending in /notify.
  static const workerUrl = 'https://shallara-push.shettima123abba.workers.dev/notify';

  // Every installed device subscribes to this topic, signed in or not.
  static const _allTopic = 'all';

  // Call once at startup, after Firebase.initializeApp(). Works without sign-in.
  static Future<void> init() async {
    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission();
      await messaging.subscribeToTopic(_allTopic);

      // If already logged in (e.g. app restart), refresh token
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        await updateToken(user.uid);
      }
    } catch (_) {
      // Push is best effort. The app works without it.
    }
  }

  /// Saves this device's FCM token to the user's Firestore document.
  static Future<void> updateToken(String uid) async {
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null) return;

      await FirebaseFirestore.instance.collection('users').doc(uid).set({
        'fcmTokens': FieldValue.arrayUnion([token]),
        'lastActive': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      // ignore: avoid_print
      print("Error updating push token: $e");
    }
  }

  /// Removes this device's FCM token from the user's Firestore document.
  /// Call this BEFORE signing out.
  static Future<void> clearToken() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      final token = await FirebaseMessaging.instance.getToken();
      if (token == null) return;

      await FirebaseFirestore.instance.collection('users').doc(user.uid).update({
        'fcmTokens': FieldValue.arrayRemove([token]),
      });
    } catch (e) {
      // ignore: avoid_print
      print("Error clearing push token: $e");
    }
  }

  // Asks the Worker to push a notice or event to every device.
  // Returns null on success, or a message describing the failure.
  static Future<String?> notify(String type, String id) async {
    if (workerUrl.contains('YOUR-SUBDOMAIN')) {
      return 'Set the Worker URL in push_service.dart first.';
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return 'You are not signed in.';

    try {
      final token = await user.getIdToken();
      final res = await http
          .post(
        Uri.parse(workerUrl),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({'type': type, 'id': id}),
      )
          .timeout(const Duration(seconds: 20));

      if (res.statusCode == 200) return null;
      return 'Push failed (${res.statusCode}).';
    } catch (e) {
      return 'Push failed: $e';
    }
  }
}
