// lib/features/emergency/shake_detector_service.dart
//
// Shake SOS — foreground (app visible) side.
//
// Algorithm: sustained ABNORMAL shake for 4 seconds, INSTANT trigger.
//   • Samples accelerometer at native rate.
//   • A "shake sample" = magnitude > 16 m/s² (≈ 1.6g net, reasonable for panic).
//   • Sliding 4-second window: if ≥ 65% of samples exceed threshold → FIRE.
//   • NO cancel window — SOS fires immediately.
//
// Background shake is handled in BackgroundServiceManager.

import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:vibration/vibration.dart';

import 'emergency_alert_service.dart';

class ShakeDetectorService extends ChangeNotifier {
  // ── Tuning ──────────────────────────────────────────────────────────────────
  static const double kShakeThreshold = 16.0; // m/s² (lowered for sensitivity)
  static const Duration kSustainDuration = Duration(seconds: 4);
  static const double kShakeFraction = 0.65; // 65% of samples must be shaking

  // ── State ───────────────────────────────────────────────────────────────────
  final EmergencyAlertService _alertService = EmergencyAlertService();

  StreamSubscription<AccelerometerEvent>? _sub;
  final List<DateTime> _allSamples = [];
  final List<DateTime> _shakeSamples = [];

  List<String> _contacts = [];
  bool _isActive = false;
  bool _isDispatching = false;
  String? _lastStatusMessage;

  bool get isActive => _isActive;
  bool get isDispatching => _isDispatching;
  String? get lastStatusMessage => _lastStatusMessage;

  // ── Public API ──────────────────────────────────────────────────────────────

  void initialize({required List<String> emergencyContacts}) {
    _contacts = emergencyContacts
        .map((c) => c.trim())
        .where((c) => c.isNotEmpty)
        .toList();
  }

  void startMonitoring() {
    if (_isActive || _contacts.isEmpty) return;
    _isActive = true;
    _allSamples.clear();
    _shakeSamples.clear();
    _sub = accelerometerEventStream().listen(
      _onAccelerometer,
      onError: (e) => debugPrint('[ShakeSOS] Accel error: $e'),
    );
    notifyListeners();
  }

  void stopMonitoring() {
    _isActive = false;
    _sub?.cancel();
    _sub = null;
    _allSamples.clear();
    _shakeSamples.clear();
    notifyListeners();
  }

  // ── Accelerometer ───────────────────────────────────────────────────────────

  void _onAccelerometer(AccelerometerEvent e) {
    if (!_isActive || _isDispatching) return;

    final now = DateTime.now();
    final cutoff = now.subtract(kSustainDuration);
    _allSamples.removeWhere((t) => t.isBefore(cutoff));
    _shakeSamples.removeWhere((t) => t.isBefore(cutoff));

    _allSamples.add(now);
    final mag = sqrt(e.x * e.x + e.y * e.y + e.z * e.z);
    if (mag > kShakeThreshold) _shakeSamples.add(now);

    if (_allSamples.length < 10) return;
    final elapsed = now.difference(_allSamples.first);
    if (elapsed < kSustainDuration) return;

    final fraction = _shakeSamples.length / _allSamples.length;
    if (fraction >= kShakeFraction) {
      _allSamples.clear();
      _shakeSamples.clear();
      _fireImmediate();
    }
  }

  // ── Instant dispatch ────────────────────────────────────────────────────────

  Future<void> _fireImmediate() async {
    if (_isDispatching) return;
    _isDispatching = true;
    _lastStatusMessage = '🚨 Shake SOS triggered — sending alert…';
    notifyListeners();

    try {
      if (await Vibration.hasVibrator()) {
        await Vibration.vibrate(pattern: [0, 300, 100, 300, 100, 500]);
      }
      final result = await _alertService.triggerEmergency(
        contacts: _contacts,
        triggerSource: 'Shake SOS',
      );
      _lastStatusMessage = result.message;
    } catch (e) {
      _lastStatusMessage = 'SOS dispatch error: $e';
      debugPrint('[ShakeSOS] $e');
    } finally {
      _isDispatching = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    stopMonitoring();
    super.dispose();
  }
}
