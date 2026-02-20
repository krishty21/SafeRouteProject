import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'emergency_alert_service.dart';

class VoiceEmergencyService extends ChangeNotifier {
  VoiceEmergencyService() : _speechToText = SpeechToText();

  final SpeechToText _speechToText;
  final EmergencyAlertService _emergencyAlertService = EmergencyAlertService();

  bool _isEnabled = false;
  bool _isListening = false;
  bool _isDispatching = false;
  String _lastTranscript = '';
  String? _lastStatusMessage;
  List<String> _emergencyContacts = const [];
  List<String> _keywords = const ['help', 'save me', 'danger', 'bachao'];

  bool get isEnabled => _isEnabled;
  bool get isListening => _isListening;
  bool get isDispatching => _isDispatching;
  String get lastTranscript => _lastTranscript;
  String? get lastStatusMessage => _lastStatusMessage;
  List<String> get keywords => _keywords;

  void initialize({
    required List<String> emergencyContacts,
    List<String>? keywords,
  }) {
    _emergencyContacts = emergencyContacts
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (keywords != null && keywords.isNotEmpty) {
      _keywords = keywords
          .map((e) => e.trim().toLowerCase())
          .where((e) => e.isNotEmpty)
          .toList();
    }
  }

  Future<void> setEnabled(bool enabled) async {
    if (enabled && _emergencyContacts.isEmpty) {
      _lastStatusMessage = 'Add emergency contacts before enabling voice SOS.';
      notifyListeners();
      return;
    }

    _isEnabled = enabled;
    notifyListeners();

    if (enabled) {
      await startListening();
    } else {
      await stopListening();
    }
  }

  Future<void> startListening() async {
    if (_isListening) return;

    final available = await _speechToText.initialize(
      onStatus: _handleStatusChange,
      onError: (error) {
        _lastStatusMessage = 'Voice error: ${error.errorMsg}';
        notifyListeners();
      },
    );

    if (!available) {
      _lastStatusMessage = 'Speech recognition not available on this device.';
      notifyListeners();
      return;
    }

    _isListening = true;
    _lastStatusMessage = 'Voice SOS active.';
    notifyListeners();

    await _speechToText.listen(
      listenFor: const Duration(seconds: 30),
      pauseFor: const Duration(seconds: 5),
      listenOptions: SpeechListenOptions(partialResults: true),
      onResult: (result) async {
        _lastTranscript = result.recognizedWords;
        notifyListeners();
        if (result.recognizedWords.isNotEmpty) {
          await _handleTranscript(result.recognizedWords);
        }
      },
    );
  }

  Future<void> stopListening() async {
    if (!_isListening) return;
    await _speechToText.stop();
    _isListening = false;
    _lastStatusMessage = 'Voice SOS stopped.';
    notifyListeners();
  }

  Future<void> _handleTranscript(String transcript) async {
    if (_isDispatching) return;

    final normalized = transcript.toLowerCase();
    final matchedKeyword = _keywords.any(
      (keyword) => normalized.contains(keyword),
    );

    if (!matchedKeyword) return;

    _isDispatching = true;
    _lastStatusMessage = 'Emergency keyword detected. Triggering SOS...';
    notifyListeners();

    try {
      await _speechToText.stop();
      _isListening = false;
      notifyListeners();

      final result = await _emergencyAlertService.triggerEmergency(
        contacts: _emergencyContacts,
        triggerSource: 'Voice SOS',
      );

      _lastStatusMessage = result.message;
    } catch (e) {
      _lastStatusMessage = 'Voice SOS failed: $e';
    } finally {
      _isDispatching = false;
      notifyListeners();
      if (_isEnabled) {
        await startListening();
      }
    }
  }

  Future<void> _handleStatusChange(String status) async {
    if (!_isEnabled) return;
    if (status == 'done' || status == 'notListening') {
      _isListening = false;
      notifyListeners();
      await startListening();
    }
  }

  @override
  void dispose() {
    _speechToText.stop();
    super.dispose();
  }
}
