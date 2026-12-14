import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:go_router/go_router.dart';

import 'data/api.dart';

/// FCM: register the device token with the back end; show reminders in the foreground; open the appointment on tap.
/// Needs the user's Firebase project (google-services.json / GoogleService-Info.plist); without it push is skipped.
class Push {
  Push(this.api, this.router);
  final SalonApi api;
  final GoRouter router;
  final _local = FlutterLocalNotificationsPlugin();

  Future<void> start() async {
    try {
      await Firebase.initializeApp();
    } catch (_) {
      return; // no Firebase config in this build
    }
    final fcm = FirebaseMessaging.instance;
    await fcm.requestPermission();
    await _local.initialize(settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher'), iOS: DarwinInitializationSettings()));
    Future<void> register(String? token) async {
      if (token != null) await api.registerDevice(token, Platform.isIOS ? 'ios' : 'android');
    }
    // register() starts registration; onRegistered delivers the token now and whenever it rotates.
    fcm.onRegistered.listen(register);
    await fcm.register();
    FirebaseMessaging.onMessage.listen((m) => _local.show(
        id: m.hashCode, title: m.notification?.title, body: m.notification?.body,
        notificationDetails: const NotificationDetails(android: AndroidNotificationDetails('reminders', 'Reminders', importance: Importance.high))));
    FirebaseMessaging.onMessageOpenedApp.listen(_open);
    final initial = await fcm.getInitialMessage();
    if (initial != null) _open(initial);
  }

  void _open(RemoteMessage m) {
    final route = m.data['route'] as String?;
    if (route != null) router.go(route);
  }
}
