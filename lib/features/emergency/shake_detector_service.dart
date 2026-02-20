import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:vibration/vibration.dart';

import 'emergency_alert_service.dart';

class ShakeDetectorService extends ChangeNotifier {
  static const double shakeThreshold = 15.0;
  static const int patternTimeoutMs = 3000;
  static const int cancelWindowSeconds = 3;

  final EmergencyAlertService _emergencyAlertService = EmergencyAlertService();

  StreamSubscription<AccelerometerEvent>? _accelerometerSubscription;
  final List<String> _detectedMoves = [];
  DateTime? _patternStartTime;
  DateTime? _lastShakeEventTime;
  Timer? _dispatchTimer;
  Timer? _countdownTimer;

  List<String> _emergencyContacts = [];
  bool _isActive = false;
  bool _isDispatchPending = false;
  bool _isDispatching = false;
  int _pendingCountdown = 0;
  String? _lastStatusMessage;

  bool get isActive => _isActive;
  bool get isDispatchPending => _isDispatchPending;
  bool get isDispatching => _isDispatching;
  int get pendingCountdown => _pendingCountdown;
  String? get lastStatusMessage => _lastStatusMessage;

  void initialize({required List<String> emergencyContacts}) {
    _emergencyContacts = emergencyContacts
        .map((c) => c.trim())
        .where((c) => c.isNotEmpty)
        .toList();
  }

  void startMonitoring() {
    if (_isActive || _emergencyContacts.isEmpty) return;

    _isActive = true;
    _accelerometerSubscription = accelerometerEventStream().listen(
      _processAccelerometerData,
      onError: (Object error) {
        debugPrint('Accelerometer stream error: $error');
      },
    );

    notifyListeners();
  }

  void stopMonitoring() {
    _isActive = false;
    _accelerometerSubscription?.cancel();
    _accelerometerSubscription = null;
    _resetPattern();
    _clearPendingDispatch();
    notifyListeners();
  }

  void cancelPendingEmergency() {
    if (!_isDispatchPending) return;
    _clearPendingDispatch();
    _lastStatusMessage = 'Emergency dispatch cancelled.';
    notifyListeners();
  }

  void _processAccelerometerData(AccelerometerEvent event) {
    if (!_isActive || _isDispatching) return;

    final magnitude = sqrt(
      (event.x * event.x) + (event.y * event.y) + (event.z * event.z),
    );

    if (event.y > 8.0) {
      _recordMove('UP');
    }

    if (event.y < -8.0) {
      _recordMove('DOWN');
    }

    if (magnitude > shakeThreshold) {
      final now = DateTime.now();
      final canRecordShake =
          _lastShakeEventTime == null ||
          now.difference(_lastShakeEventTime!).inMilliseconds > 250;
      if (canRecordShake) {
        _lastShakeEventTime = now;
        _recordMove('SHAKE');
      }
    }

    _checkPattern();
  }

  void _recordMove(String move) {
    final now = DateTime.now();
    if (_patternStartTime != null &&
        now.difference(_patternStartTime!).inMilliseconds > patternTimeoutMs) {
      _resetPattern();
    }

    if (_detectedMoves.isEmpty) {
      _patternStartTime = now;
    }

    if (_detectedMoves.isNotEmpty && _detectedMoves.last == move) {
      return;
    }

    _detectedMoves.add(move);
    if (_detectedMoves.length > 10) {
      _detectedMoves.removeAt(0);
    }
  }

  void _checkPattern() {
    const expectedPattern = <String>[
      'UP',
      'DOWN',
      'SHAKE',
      'UP',
      'DOWN',
      'SHAKE',
    ];

    if (_detectedMoves.length < expectedPattern.length) return;

    final recent = _detectedMoves.sublist(
      _detectedMoves.length - expectedPattern.length,
    );
    final isMatch = listEquals(recent, expectedPattern);

    if (isMatch) {
      _scheduleEmergencyDispatch();
      _resetPattern();
    }
  }

  void _scheduleEmergencyDispatch() {
    if (_isDispatchPending || _isDispatching) return;

    _isDispatchPending = true;
    _pendingCountdown = cancelWindowSeconds;
    _lastStatusMessage = 'Shake pattern detected. Emergency in 3 seconds.';

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_pendingCountdown > 0) {
        _pendingCountdown -= 1;
      }
      notifyListeners();
      if (_pendingCountdown == 0) {
        timer.cancel();
      }
    });

    _dispatchTimer = Timer(const Duration(seconds: cancelWindowSeconds), () {
      _executeEmergencyDispatch();
    });

    notifyListeners();
  }

  Future<void> _executeEmergencyDispatch() async {
    if (!_isDispatchPending) return;

    _dispatchTimer?.cancel();
    _countdownTimer?.cancel();
    _isDispatchPending = false;
    _pendingCountdown = 0;
    _isDispatching = true;
    _lastStatusMessage = 'Triggering emergency alert...';
    notifyListeners();

    try {
      if (await Vibration.hasVibrator()) {
        await Vibration.vibrate(duration: 700);
      }

      final result = await _emergencyAlertService.triggerEmergency(
        contacts: _emergencyContacts,
        triggerSource: 'Shake SOS',
      );
      _lastStatusMessage = result.message;
    } catch (e) {
      _lastStatusMessage = 'Failed to trigger emergency: $e';
      debugPrint('Shake dispatch error: $e');
    } finally {
      _isDispatching = false;
      notifyListeners();
    }
  }

  void _resetPattern() {
    _detectedMoves.clear();
    _patternStartTime = null;
  }

  void _clearPendingDispatch() {
    _dispatchTimer?.cancel();
    _countdownTimer?.cancel();
    _isDispatchPending = false;
    _pendingCountdown = 0;
  }

  @override
  void dispose() {
    stopMonitoring();
    super.dispose();
  }
}
