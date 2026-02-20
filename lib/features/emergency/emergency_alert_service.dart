import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

class EmergencyAlertService {
  static const Duration defaultCallGap = Duration(seconds: 30);

  bool _isCallLoopRunning = false;
  bool get isCallLoopRunning => _isCallLoopRunning;

  Future<EmergencyDispatchResult> triggerEmergency({
    required List<String> contacts,
    required String triggerSource,
    Duration perContactCallGap = defaultCallGap,
    bool sendSms = true,
    bool startCallLoop = true,
  }) async {
    if (contacts.isEmpty) {
      return const EmergencyDispatchResult(
        smsAttempted: false,
        callAttempted: false,
        message: 'No emergency contacts configured.',
      );
    }

    final location = await _tryGetLocation();
    final locationLink = location == null
        ? 'Location unavailable'
        : 'https://maps.google.com/?q=${location.latitude},${location.longitude}';
    final message =
        'EMERGENCY ALERT ($triggerSource). I need help now. My location: $locationLink';

    bool smsAttempted = false;
    bool callAttempted = false;

    if (sendSms) {
      smsAttempted = await _sendSmsToContacts(
        contacts: contacts,
        message: message,
      );
    }
    if (startCallLoop) {
      callAttempted = await _startAutoCallLoop(
        contacts: contacts,
        perContactCallGap: perContactCallGap,
      );
    }

    return EmergencyDispatchResult(
      smsAttempted: smsAttempted,
      callAttempted: callAttempted,
      message: 'Emergency workflow started.',
      locationLink: locationLink,
    );
  }

  Future<Position?> _tryGetLocation() async {
    try {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        await Geolocator.requestPermission();
      }

      return Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
    } catch (e) {
      debugPrint('Emergency location error: $e');
      return null;
    }
  }

  Future<bool> _sendSmsToContacts({
    required List<String> contacts,
    required String message,
  }) async {
    final smsUri = Uri.parse(
      'sms:${contacts.join(',')}?body=${Uri.encodeComponent(message)}',
    );
    try {
      if (await canLaunchUrl(smsUri)) {
        await launchUrl(smsUri, mode: LaunchMode.externalApplication);
        return true;
      }
    } catch (e) {
      debugPrint('Emergency SMS launch error: $e');
    }
    return false;
  }

  Future<bool> _startAutoCallLoop({
    required List<String> contacts,
    required Duration perContactCallGap,
  }) async {
    if (_isCallLoopRunning) return false;
    _isCallLoopRunning = true;

    try {
      for (final contact in contacts) {
        final callUri = Uri.parse('tel:$contact');
        if (await canLaunchUrl(callUri)) {
          await launchUrl(callUri, mode: LaunchMode.externalApplication);
        }
        await Future<void>.delayed(perContactCallGap);
      }
      return true;
    } catch (e) {
      debugPrint('Emergency call loop error: $e');
      return false;
    } finally {
      _isCallLoopRunning = false;
    }
  }
}

class EmergencyDispatchResult {
  const EmergencyDispatchResult({
    required this.smsAttempted,
    required this.callAttempted,
    required this.message,
    this.locationLink,
  });

  final bool smsAttempted;
  final bool callAttempted;
  final String message;
  final String? locationLink;
}
