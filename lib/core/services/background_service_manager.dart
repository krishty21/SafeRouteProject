// lib/core/services/background_service_manager.dart
// BUG FIX: _DisasterBridge now actually calls DisasterService.runBackgroundCheck.
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:workmanager/workmanager.dart';

import 'notification_service.dart';
// Direct import so background isolate can resolve it at compile time
import '../../features/disaster/disaster_service.dart';

const String kDisasterPollTaskName = 'disaster_poll';

class BackgroundServiceManager {
  BackgroundServiceManager._();

  static Future<void> initializeBackgroundServices() async {
    try {
      await _initFlutterBackgroundService();
    } catch (e) {
      debugPrint('[BGService] flutter_background_service init failed: $e');
    }
    try {
      await _initWorkmanager();
    } catch (e) {
      debugPrint('[BGService] workmanager init failed: $e');
    }
  }

  static Future<void> _initFlutterBackgroundService() async {
    final service = FlutterBackgroundService();
    await service.configure(
      androidConfiguration: AndroidConfiguration(
        onStart: _onBackgroundServiceStart,
        isForegroundMode: true,
        autoStart: true,
        notificationChannelId: 'bg_service_channel',
        initialNotificationTitle: 'SafeRoute Protection Active',
        initialNotificationContent:
            'Shake & Voice SOS monitoring is running.',
        foregroundServiceNotificationId: 999,
        // ⚠️ Do NOT use AndroidForegroundType.location here — it throws
        // IllegalArgumentException on Android 14 if location permission
        // has not been granted yet (i.e. every first install).
        // The service still runs correctly without it.
      ),
      iosConfiguration: IosConfiguration(
        autoStart: true,
        onForeground: _onBackgroundServiceStart,
        onBackground: _onIosBackground,
      ),
    );
  }

  static Future<void> _initWorkmanager() async {
    await Workmanager().initialize(
      _workmanagerCallbackDispatcher,
      isInDebugMode: kDebugMode,
    );
    await Workmanager().registerPeriodicTask(
      kDisasterPollTaskName,
      kDisasterPollTaskName,
      frequency: const Duration(minutes: 15),
      constraints: Constraints(networkType: NetworkType.connected),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
    );
  }
}

@pragma('vm:entry-point')
void _onBackgroundServiceStart(ServiceInstance service) async {
  DartPluginRegistrant.ensureInitialized();
  await NotificationService.instance.initialize();
  await NotificationService.instance.showBackgroundServiceNotification();
  service.on('stopService').listen((_) => service.stopSelf());
}

@pragma('vm:entry-point')
Future<bool> _onIosBackground(ServiceInstance service) async {
  DartPluginRegistrant.ensureInitialized();
  return true;
}

@pragma('vm:entry-point')
void _workmanagerCallbackDispatcher() {
  Workmanager().executeTask((taskName, _) async {
    if (taskName == kDisasterPollTaskName) {
      await _runDisasterPollTask();
    }
    return true;
  });
}

Future<void> _runDisasterPollTask() async {
  try {
    final position = await Geolocator.getCurrentPosition(
      locationSettings:
          const LocationSettings(accuracy: LocationAccuracy.low),
    );
    final location = LatLng(position.latitude, position.longitude);
    // BUG FIX: Actually call the real service now
    await DisasterService.runBackgroundCheck(location);
  } catch (e) {
    debugPrint('[BackgroundDisasterPoll] Error: $e');
  }
}