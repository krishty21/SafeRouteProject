// lib/core/services/background_service_manager.dart
//
// Manages background safety features:
//   1. Persistent Foreground Service (flutter_background_service)
//      • Runs 24/7 background shake detection (no cancel window).
//      • Runs 24/7 background microphone amplitude check via flutter_sound 
//        (triggers SOS if loud sustained noise > 85dB is detected).
//   2. WorkManager
//      • Polls for global disasters every 15 minutes.
//      • Uses DisaterService to auto-send SOS SMS with event type if nearby.

import 'dart:async';
import 'dart:math';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_sound/flutter_sound.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import 'notification_service.dart';
import '../../features/disaster/disaster_service.dart';
import '../../features/emergency/emergency_alert_service.dart';

const String kDisasterPollTaskName = 'disaster_poll';
const String kContactsPrefKey = 'emergency_contacts_local';

// ── Tuning (Shake) ───────────────────────────────────────────────────────────
const double _kShakeThreshold = 16.0;
const Duration _kSustainDuration = Duration(seconds: 4);
const double _kShakeFraction = 0.65;

// ── Tuning (Voice/Mic Amplitude) ─────────────────────────────────────────────
const double _kLoudNoiseThresholdDb = 85.0; // dB threshold for loud scream/shout
const Duration _kLoudNoiseSustainDuration = Duration(seconds: 3);

// ── Public API ───────────────────────────────────────────────────────────────

class BackgroundServiceManager {
  BackgroundServiceManager._();

  static Future<void> initializeBackgroundServices() async {
    try {
      await _initFlutterBackgroundService();
    } catch (e) {
      debugPrint('[BGService] flutter_bg_service init failed: $e');
    }
    try {
      await _initWorkmanager();
    } catch (e) {
      debugPrint('[BGService] workmanager init failed: $e');
    }
  }

  /// Called by the UI when the user updates contacts.
  /// Saves locally for all background isolates to access.
  static Future<void> pushContactsToService(List<String> contacts) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(kContactsPrefKey, contacts);
    
    // Also push to the already running background service to update instantly
    FlutterBackgroundService().invoke('setContacts', {'contacts': contacts});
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
        initialNotificationContent: 'Shake & Voice background monitoring running.',
        foregroundServiceNotificationId: 999,
        foregroundServiceTypes: [AndroidForegroundType.dataSync],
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

// ── Background service entry-point ───────────────────────────────────────────

List<String> _bgContacts = [];

@pragma('vm:entry-point')
void _onBackgroundServiceStart(ServiceInstance service) async {
  DartPluginRegistrant.ensureInitialized();
  await NotificationService.instance.initialize();
  
  // Load initial contacts
  final prefs = await SharedPreferences.getInstance();
  _bgContacts = prefs.getStringList(kContactsPrefKey) ?? [];

  // Listen for live updates
  service.on('setContacts').listen((data) {
    if (data == null) return;
    final raw = data['contacts'];
    if (raw is List) {
      _bgContacts = raw.cast<String>().map((c) => c.trim()).where((c) => c.isNotEmpty).toList();
    }
  });

  _runBackgroundShakeMonitor();
  _runBackgroundMicMonitor();
}

@pragma('vm:entry-point')
Future<bool> _onIosBackground(ServiceInstance service) async {
  DartPluginRegistrant.ensureInitialized();
  return true;
}

// ── Background SOS Dispatcher ────────────────────────────────────────────────

bool _isDispatchingBgSos = false;

Future<void> _fireBackgroundSos(String triggerReason) async {
  if (_isDispatchingBgSos) return;
  _isDispatchingBgSos = true;

  debugPrint('[BGService] 🚨 SOS triggered by $triggerReason!');
  
  // Send SMS silently with background telephony
  final emergencyAlert = EmergencyAlertService();
  await emergencyAlert.triggerEmergency(
    contacts: _bgContacts,
    triggerSource: triggerReason,
  );

  // Still show a high-priority notification to wake the screen
  await NotificationService.instance.showDisasterAlert(
    title: '🚨 $triggerReason SOS Sent!',
    body: 'Emergency contacts alerted. Keeping location updated for 2 hours.',
  );
  
  Future.delayed(const Duration(minutes: 2), () => _isDispatchingBgSos = false);
}

// ── Background shake detection ───────────────────────────────────────────────

void _runBackgroundShakeMonitor() {
  final allSamples = <DateTime>[];
  final shakeSamples = <DateTime>[];

  accelerometerEventStream().listen((AccelerometerEvent e) {
    if (_isDispatchingBgSos) return;

    final now = DateTime.now();
    final cutoff = now.subtract(_kSustainDuration);

    allSamples.removeWhere((t) => t.isBefore(cutoff));
    shakeSamples.removeWhere((t) => t.isBefore(cutoff));

    allSamples.add(now);
    final magnitude = sqrt(e.x * e.x + e.y * e.y + e.z * e.z);
    if (magnitude > _kShakeThreshold) shakeSamples.add(now);

    if (allSamples.length < 10) return;
    if (now.difference(allSamples.first) < _kSustainDuration) return;

    if (shakeSamples.length / allSamples.length >= _kShakeFraction) {
      allSamples.clear();
      shakeSamples.clear();
      _fireBackgroundSos('Background Shake');
    }
  });
}

// ── Background mic tracking ──────────────────────────────────────────────────

void _runBackgroundMicMonitor() async {
  final recorder = FlutterSoundRecorder();
  try {
    await recorder.openRecorder();
    await recorder.setSubscriptionDuration(const Duration(milliseconds: 250));

    final loudSamples = <DateTime>[];

    // Start listening without writing to a file (null path)
    await recorder.startRecorder(
      toFile: 'foo', // flutter_sound requires toFile, but OS throws it in cache
    );

    recorder.onProgress!.listen((e) {
      if (_isDispatchingBgSos) return;

      final db = e.decibels ?? 0.0;
      final now = DateTime.now();

      if (db > _kLoudNoiseThresholdDb) {
        loudSamples.add(now);
      }

      final cutoff = now.subtract(_kLoudNoiseSustainDuration);
      loudSamples.removeWhere((t) => t.isBefore(cutoff));

      // If we have at least 10 loud samples in a 3-second window
      if (loudSamples.length >= 8 && loudSamples.first.isBefore(now.subtract(const Duration(seconds: 2)))) {
        loudSamples.clear();
        _fireBackgroundSos('Background Audio Anomaly');
      }
    });
  } catch (e) {
    debugPrint('[BGMic] Mic monitor init failed: $e');
  }
}

// ── WorkManager callback ─────────────────────────────────────────────────────

@pragma('vm:entry-point')
void _workmanagerCallbackDispatcher() {
  Workmanager().executeTask((taskName, _) async {
    DartPluginRegistrant.ensureInitialized();
    
    if (taskName == kDisasterPollTaskName) {
      try {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.low),
        );
        await DisasterService.runBackgroundCheck(LatLng(pos.latitude, pos.longitude));
      } catch (e) {
        debugPrint('[BGDisaster] location fetch error: $e');
      }
    }
    return true;
  });
}