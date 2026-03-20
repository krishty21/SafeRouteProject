// lib/core/services/notification_service.dart
//
// Centralised wrapper around flutter_local_notifications.
// Provides two notification channels:
//   • sos_channel      — high-priority SOS alerts
//   • disaster_channel — critical disaster warnings

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  // --------------------------------------------------------------------------
  // Initialisation
  // --------------------------------------------------------------------------

  Future<void> initialize() async {
    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );

    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
    );

    await _plugin.initialize(initSettings);

    // Create Android notification channels
    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(
          const AndroidNotificationChannel(
            'sos_channel',
            'SOS Alerts',
            description: 'High-priority SafeRoute emergency alerts',
            importance: Importance.max,
            enableVibration: true,
            playSound: true,
          ),
        );

    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(
          const AndroidNotificationChannel(
            'disaster_channel',
            'Disaster Warnings',
            description: 'Critical disaster alerts near your location',
            importance: Importance.max,
            enableVibration: true,
            playSound: true,
          ),
        );

    // Background service persistent notification channel
    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(
          const AndroidNotificationChannel(
            'bg_service_channel',
            'Background Protection',
            description: 'SafeRoute shake & voice SOS background monitoring',
            importance: Importance.low,
            enableVibration: false,
            playSound: false,
          ),
        );
  }

  // --------------------------------------------------------------------------
  // SOS notification
  // --------------------------------------------------------------------------

  Future<void> showSosAlert({
    required String title,
    required String body,
  }) async {
    const androidDetails = AndroidNotificationDetails(
      'sos_channel',
      'SOS Alerts',
      importance: Importance.max,
      priority: Priority.high,
      fullScreenIntent: true,
      ticker: 'SafeRoute SOS',
    );

    const details = NotificationDetails(
      android: androidDetails,
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentSound: true,
        interruptionLevel: InterruptionLevel.critical,
      ),
    );

    await _plugin.show(1001, title, body, details);
  }

  // --------------------------------------------------------------------------
  // Disaster notification
  // --------------------------------------------------------------------------

  Future<void> showDisasterAlert({
    required String title,
    required String body,
  }) async {
    const androidDetails = AndroidNotificationDetails(
      'disaster_channel',
      'Disaster Warnings',
      importance: Importance.max,
      priority: Priority.high,
      fullScreenIntent: true,
      ticker: 'SafeRoute Disaster Warning',
    );

    const details = NotificationDetails(
      android: androidDetails,
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentSound: true,
        interruptionLevel: InterruptionLevel.critical,
      ),
    );

    await _plugin.show(1002, title, body, details);
  }

  // --------------------------------------------------------------------------
  // Background service persistent notification
  // --------------------------------------------------------------------------

  Future<void> showBackgroundServiceNotification() async {
    const androidDetails = AndroidNotificationDetails(
      'bg_service_channel',
      'Background Protection',
      importance: Importance.low,
      priority: Priority.low,
      ongoing: true,
      autoCancel: false,
    );

    const details = NotificationDetails(android: androidDetails);

    await _plugin.show(
      999,
      'SafeRoute Protection Active',
      'Shake & Voice SOS monitoring is running.',
      details,
    );
  }
}
