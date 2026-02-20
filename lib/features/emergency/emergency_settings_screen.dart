import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../auth/user_profile_service.dart';
import 'shake_detector_service.dart';
import 'voice_emergency_service.dart';

class EmergencySettingsScreen extends StatefulWidget {
  const EmergencySettingsScreen({super.key});

  @override
  State<EmergencySettingsScreen> createState() =>
      _EmergencySettingsScreenState();
}

class _EmergencySettingsScreenState extends State<EmergencySettingsScreen> {
  final List<TextEditingController> _contactControllers = List.generate(
    5,
    (_) => TextEditingController(),
  );
  final UserProfileService _userProfileService = UserProfileService();

  bool _shakeDetectionEnabled = false;
  bool _voiceDetectionEnabled = false;
  bool _isLoadingContacts = true;

  @override
  void initState() {
    super.initState();
    _loadContactsFromProfile();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _shakeDetectionEnabled = context.read<ShakeDetectorService>().isActive;
        _voiceDetectionEnabled = context
            .read<VoiceEmergencyService>()
            .isEnabled;
      });
    });
  }

  @override
  void dispose() {
    for (final controller in _contactControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _loadContactsFromProfile() async {
    try {
      final contacts = await _userProfileService.getEmergencyContacts();
      for (int i = 0; i < _contactControllers.length; i++) {
        _contactControllers[i].text = i < contacts.length ? contacts[i] : '';
      }
    } finally {
      if (mounted) {
        setState(() => _isLoadingContacts = false);
      }
    }
  }

  List<String> _getEmergencyContacts() {
    return _contactControllers
        .map((c) => c.text.trim())
        .where((t) => t.isNotEmpty)
        .toList();
  }

  Future<void> _saveContactsToProfile() async {
    final contacts = _getEmergencyContacts();
    if (contacts.length < 3) {
      _showSnackBar('Please add at least 3 emergency contacts.');
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
      'emergencyContacts': contacts,
    }, SetOptions(merge: true));
    _showSnackBar('Emergency contacts saved.');
  }

  Future<void> _toggleShakeDetection(bool value) async {
    final contacts = _getEmergencyContacts();
    if (contacts.isEmpty) {
      _showSnackBar('Please add at least one emergency contact.');
      return;
    }

    final shakeService = context.read<ShakeDetectorService>();
    shakeService.initialize(emergencyContacts: contacts);
    if (value) {
      shakeService.startMonitoring();
    } else {
      shakeService.stopMonitoring();
    }

    if (mounted) {
      setState(() => _shakeDetectionEnabled = value);
    }
  }

  Future<void> _toggleVoiceDetection(bool value) async {
    final contacts = _getEmergencyContacts();
    if (contacts.isEmpty) {
      _showSnackBar('Please add at least one emergency contact.');
      return;
    }

    final voiceService = context.read<VoiceEmergencyService>();
    voiceService.initialize(emergencyContacts: contacts);
    await voiceService.setEnabled(value);

    if (mounted) {
      setState(() => _voiceDetectionEnabled = value);
    }
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Emergency Settings'),
        backgroundColor: Colors.red,
        foregroundColor: Colors.white,
      ),
      body: _isLoadingContacts
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'Emergency Contacts',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Minimum 3 contacts are recommended for reliable SOS reach.',
                  style: TextStyle(fontSize: 14, color: Colors.grey),
                ),
                const SizedBox(height: 16),
                ...List.generate(
                  _contactControllers.length,
                  (index) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: TextField(
                      controller: _contactControllers[index],
                      keyboardType: TextInputType.phone,
                      decoration: InputDecoration(
                        labelText: 'Contact ${index + 1}',
                        hintText: '10-digit mobile number',
                        prefixIcon: const Icon(Icons.phone),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                FilledButton.icon(
                  onPressed: _saveContactsToProfile,
                  icon: const Icon(Icons.save),
                  label: const Text('Save Contacts'),
                ),
                const SizedBox(height: 20),
                const Divider(),
                const SizedBox(height: 12),
                const Text(
                  'Emergency Features',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),
                _FeatureToggleCard(
                  title: 'Silent SOS (Shake Pattern)',
                  subtitle:
                      'Pattern: Up -> Down -> Shake, repeated twice. Includes 3-second cancel window.',
                  icon: Icons.vibration,
                  color: Colors.orange,
                  value: _shakeDetectionEnabled,
                  onChanged: _toggleShakeDetection,
                ),
                const SizedBox(height: 12),
                _FeatureToggleCard(
                  title: 'Voice SOS',
                  subtitle:
                      'Continuously listens for keywords like "help", "save me", "danger", "bachao".',
                  icon: Icons.mic,
                  color: Colors.blue,
                  value: _voiceDetectionEnabled,
                  onChanged: _toggleVoiceDetection,
                ),
                const SizedBox(height: 16),
                Consumer<ShakeDetectorService>(
                  builder: (context, shakeService, child) {
                    final statusText =
                        shakeService.lastStatusMessage ??
                        (shakeService.isActive
                            ? 'Shake detection active.'
                            : 'Shake detection inactive.');
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  shakeService.isActive
                                      ? Icons.check_circle
                                      : Icons.cancel,
                                  color: shakeService.isActive
                                      ? Colors.green
                                      : Colors.grey,
                                ),
                                const SizedBox(width: 8),
                                Expanded(child: Text(statusText)),
                              ],
                            ),
                            if (shakeService.isDispatchPending) ...[
                              const SizedBox(height: 8),
                              Text(
                                'Dispatch in ${shakeService.pendingCountdown}s',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.red,
                                ),
                              ),
                              const SizedBox(height: 8),
                              OutlinedButton.icon(
                                onPressed: shakeService.cancelPendingEmergency,
                                icon: const Icon(Icons.cancel),
                                label: const Text('Cancel Emergency'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),
                Consumer<VoiceEmergencyService>(
                  builder: (context, voiceService, child) {
                    final status =
                        voiceService.lastStatusMessage ??
                        (voiceService.isListening
                            ? 'Voice SOS listening.'
                            : 'Voice SOS idle.');
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            Icon(
                              voiceService.isListening
                                  ? Icons.hearing
                                  : Icons.hearing_disabled,
                              color: voiceService.isListening
                                  ? Colors.blue
                                  : Colors.grey,
                            ),
                            const SizedBox(width: 8),
                            Expanded(child: Text(status)),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
    );
  }
}

class _FeatureToggleCard extends StatelessWidget {
  const _FeatureToggleCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: const TextStyle(fontSize: 13, color: Colors.black87),
                ),
              ],
            ),
          ),
          Switch(value: value, onChanged: onChanged, activeThumbColor: color),
        ],
      ),
    );
  }
}
