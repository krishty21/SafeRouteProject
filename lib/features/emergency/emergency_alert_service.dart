// lib/features/emergency/emergency_alert_service.dart
//
// Sends emergency SMS + calls directly via native Android MethodChannel.
// Uses SmsManager.sendMultipartTextMessage (silent, background, no UI).
// Uses Intent.ACTION_CALL (direct call, no dialer confirmation).
//
// After the initial alert, sends the user's updated location every 15 minutes
// for up to 2 hours so contacts can track movement.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';

class EmergencyAlertService {
  static const Duration _locationUpdateInterval = Duration(minutes: 15);
  static const Duration _locationUpdateDuration = Duration(hours: 2);

  static const MethodChannel _channel = MethodChannel('com.saferoute/emergency');

  Timer? _locationUpdateTimer;
  bool _locationUpdateActive = false;

  bool get locationUpdateActive => _locationUpdateActive;

  // ── Main trigger ────────────────────────────────────────────────────────────

  Future<EmergencyDispatchResult> triggerEmergency({
    required List<String> contacts,
    required String triggerSource,
  }) async {
    if (contacts.isEmpty) {
      return const EmergencyDispatchResult(
        smsAttempted: false,
        callAttempted: false,
        message: 'No emergency contacts configured.',
      );
    }

    final location = await _tryGetLocation();
    final locationLink = location != null
        ? 'https://maps.google.com/?q=${location.latitude},${location.longitude}'
        : 'Location unavailable';

    final message =
        '🚨 EMERGENCY SOS ($triggerSource) — I need help NOW!\n'
        'My location: $locationLink';

    final sent = await _sendSmsToAll(contacts: contacts, message: message);

    // Immediately call the primary (first) contact — direct, no dialer
    final called = await _directCall(contacts.first);

    // Start 15-minute location update loop
    _startLocationUpdates(contacts: contacts);

    return EmergencyDispatchResult(
      smsAttempted: sent,
      callAttempted: called,
      message: sent
          ? 'SOS sent to ${contacts.length} contact(s)${called ? ' & calling ${contacts.first}' : ''}. Location updates every 15 min.'
          : 'SMS failed — check SEND_SMS permission.',
      locationLink: locationLink,
    );
  }

  /// Used by DisasterService to fire a typed disaster alert SMS.
  Future<EmergencyDispatchResult> triggerDisasterAlert({
    required List<String> contacts,
    required String disasterType,
    required String eventName,
  }) async {
    if (contacts.isEmpty) {
      return const EmergencyDispatchResult(
        smsAttempted: false,
        callAttempted: false,
        message: 'No emergency contacts configured.',
      );
    }

    final location = await _tryGetLocation();
    final locationLink = location != null
        ? 'https://maps.google.com/?q=${location.latitude},${location.longitude}'
        : 'Location unavailable';

    final message =
        '🚨 DISASTER ALERT: $disasterType detected near me ($eventName).\n'
        'I may be in danger. My location: $locationLink';

    final sent = await _sendSmsToAll(contacts: contacts, message: message);
    _startLocationUpdates(contacts: contacts);

    return EmergencyDispatchResult(
      smsAttempted: sent,
      callAttempted: false,
      message: sent ? 'Disaster SOS sent.' : 'SMS failed.',
      locationLink: locationLink,
    );
  }

  // ── Location update loop ────────────────────────────────────────────────────

  void _startLocationUpdates({required List<String> contacts}) {
    _locationUpdateTimer?.cancel();
    _locationUpdateActive = true;

    int ticks = 0;
    final maxTicks = _locationUpdateDuration.inMinutes ~/
        _locationUpdateInterval.inMinutes;

    _locationUpdateTimer =
        Timer.periodic(_locationUpdateInterval, (timer) async {
      ticks++;
      if (ticks >= maxTicks) {
        timer.cancel();
        _locationUpdateActive = false;
        return;
      }

      final pos = await _tryGetLocation();
      if (pos == null) return;

      final link =
          'https://maps.google.com/?q=${pos.latitude},${pos.longitude}';
      final msg =
          '📍 SafeRoute UPDATE: My current location (${ticks * 15} min after SOS): $link';

      await _sendSmsToAll(contacts: contacts, message: msg);
    });
  }

  void stopLocationUpdates() {
    _locationUpdateTimer?.cancel();
    _locationUpdateActive = false;
  }

  // ── Native channel helpers ──────────────────────────────────────────────────

  /// Sends SMS directly via Android SmsManager (silent, no UI, background-safe).
  Future<bool> _sendSmsToAll({
    required List<String> contacts,
    required String message,
  }) async {
    bool atLeastOneSent = false;
    for (final contact in contacts) {
      try {
        final result = await _channel.invokeMethod('sendSms', {
          'phone': contact,
          'message': message,
        });
        if (result == true) atLeastOneSent = true;
        debugPrint('[SOS SMS] $contact → sent');
      } catch (e) {
        debugPrint('[SOS SMS] Failed to $contact: $e');
      }
    }
    return atLeastOneSent;
  }

  /// Calls phone number directly via Intent.ACTION_CALL (no dialer confirmation).
  Future<bool> _directCall(String phoneNumber) async {
    try {
      final result = await _channel.invokeMethod('directCall', {
        'phone': phoneNumber,
      });
      debugPrint('[SOS Call] $phoneNumber → ${result == true ? 'direct' : 'dialer'}');
      return result == true;
    } catch (e) {
      debugPrint('[SOS Call] Failed: $e');
      return false;
    }
  }

  Future<Position?> _tryGetLocation() async {
    try {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      );
    } catch (e) {
      debugPrint('[SOS] Location error: $e');
      return null;
    }
  }
}

class EmergencyDispatchResult {
  const EmergencyDispatchResult({
    required this.smsAttempted,
    required this.message,
    this.callAttempted = false,
    this.locationLink,
  });

  final bool smsAttempted;
  final bool callAttempted;
  final String message;
  final String? locationLink;
}
