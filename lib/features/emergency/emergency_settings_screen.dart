// lib/features/emergency/emergency_settings_screen.dart
// FIX: Replaced hard-coded Colors.red AppBar with theme; polished UI.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../auth/user_profile_service.dart';
import 'shake_detector_service.dart';
import 'voice_emergency_service.dart';

class EmergencySettingsScreen extends StatefulWidget {
  const EmergencySettingsScreen({super.key});

  @override
  State<EmergencySettingsScreen> createState() =>
      _EmergencySettingsScreenState();
}

class _EmergencySettingsScreenState
    extends State<EmergencySettingsScreen> {
  final List<TextEditingController> _controllers =
      List.generate(5, (_) => TextEditingController());
  final UserProfileService _profileService = UserProfileService();

  bool _shakeEnabled = false;
  bool _voiceEnabled = false;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadContacts();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _shakeEnabled =
            context.read<ShakeDetectorService>().isActive;
        _voiceEnabled =
            context.read<VoiceEmergencyService>().isEnabled;
      });
    });
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadContacts() async {
    try {
      final contacts = await _profileService.getEmergencyContacts();
      for (int i = 0; i < _controllers.length; i++) {
        _controllers[i].text = i < contacts.length ? contacts[i] : '';
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<String> _getContacts() => _controllers
      .map((c) => c.text.trim())
      .where((t) => t.isNotEmpty)
      .toList();

  Future<void> _saveContacts() async {
    final contacts = _getContacts();
    if (contacts.length < 3) {
      _snack('At least 3 emergency contacts are required.');
      return;
    }
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .set({'emergencyContacts': contacts}, SetOptions(merge: true));
    _snack('✅ Emergency contacts saved.');
  }

  Future<void> _toggleShake(bool v) async {
    final contacts = _getContacts();
    if (contacts.isEmpty) {
      _snack('Add at least one contact before enabling Shake SOS.');
      return;
    }
    final svc = context.read<ShakeDetectorService>();
    svc.initialize(emergencyContacts: contacts);
    if (v) {
      svc.startMonitoring();
    } else {
      svc.stopMonitoring();
    }
    if (mounted) setState(() => _shakeEnabled = v);
  }

  Future<void> _toggleVoice(bool v) async {
    final contacts = _getContacts();
    if (contacts.isEmpty) {
      _snack('Add at least one contact before enabling Voice SOS.');
      return;
    }
    final svc = context.read<VoiceEmergencyService>();
    svc.initialize(emergencyContacts: contacts);
    await svc.setEnabled(v);
    if (mounted) setState(() => _voiceEnabled = v);
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Row(children: [
          Icon(Icons.security_rounded, size: 20),
          SizedBox(width: 8),
          Text('Emergency Settings'),
        ]),
        // Uses theme's primary colour — no hard-coded red
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                // ── Contacts section ──────────────────────────────────────
                _SectionHeader(
                  icon: Icons.contacts_rounded,
                  title: 'Emergency Contacts',
                  subtitle:
                      'Minimum 3 contacts required for SOS to work.',
                ),
                const SizedBox(height: 16),
                ...List.generate(_controllers.length, (i) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: TextFormField(
                      controller: _controllers[i],
                      keyboardType: TextInputType.phone,
                      decoration: InputDecoration(
                        labelText:
                            'Contact ${i + 1}${i == 0 ? ' (Primary)' : ''}',
                        hintText: '10-digit mobile number',
                        prefixIcon: const Icon(
                            Icons.phone_rounded,
                            color: AppColors.textSecondary),
                        prefixText: '+91  ',
                      ),
                    ),
                  );
                }),
                FilledButton.icon(
                  onPressed: _saveContacts,
                  icon: const Icon(Icons.save_rounded, size: 18),
                  label: const Text('Save Contacts'),
                ),

                const SizedBox(height: 28),
                const Divider(),
                const SizedBox(height: 16),

                // ── Features section ──────────────────────────────────────
                _SectionHeader(
                  icon: Icons.crisis_alert_rounded,
                  title: 'SOS Features',
                  subtitle:
                      'Enable background monitoring for automatic alerts.',
                ),
                const SizedBox(height: 16),

                _FeatureCard(
                  icon: Icons.vibration_rounded,
                  color: AppColors.warning,
                  title: 'Silent SOS (Shake Pattern)',
                  subtitle:
                      'Shake pattern: Up → Down → Shake × 2. '
                      'Includes 3-second cancel window.',
                  value: _shakeEnabled,
                  onChanged: _toggleShake,
                ),
                const SizedBox(height: 12),
                _FeatureCard(
                  icon: Icons.mic_rounded,
                  color: AppColors.info,
                  title: 'Voice SOS',
                  subtitle:
                      'Continuously listens for keywords: "help", '
                      '"save me", "danger", "bachao".',
                  value: _voiceEnabled,
                  onChanged: _toggleVoice,
                ),

                const SizedBox(height: 16),

                // ── Status cards ──────────────────────────────────────────
                Consumer<ShakeDetectorService>(
                  builder: (_, svc, __) => _StatusCard(
                    isActive: svc.isActive,
                    statusText: svc.lastStatusMessage ??
                        (svc.isActive
                            ? 'Shake SOS monitoring...'
                            : 'Shake SOS inactive.'),
                    isDispatchPending: svc.isDispatchPending,
                    countdown: svc.pendingCountdown,
                    onCancel: svc.isDispatchPending
                        ? svc.cancelPendingEmergency
                        : null,
                  ),
                ),
                const SizedBox(height: 12),
                Consumer<VoiceEmergencyService>(
                  builder: (_, svc, __) => _VoiceStatusCard(
                    isListening: svc.isListening,
                    statusText: svc.lastStatusMessage ??
                        (svc.isListening
                            ? 'Voice SOS listening...'
                            : 'Voice SOS idle.'),
                    transcript: svc.lastTranscript,
                  ),
                ),

                const SizedBox(height: 32),
              ],
            ),
    );
  }
}

// ── Helper widgets ───────────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(
      {required this.icon,
      required this.title,
      required this.subtitle});
  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, color: AppColors.primary, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 2),
              Text(subtitle,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: AppColors.textSecondary)),
            ],
          ),
        ),
      ],
    );
  }
}

class _FeatureCard extends StatelessWidget {
  const _FeatureCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: value
            ? color.withValues(alpha: 0.08)
            : AppColors.surfaceVariant,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
            color: value
                ? color.withValues(alpha: 0.35)
                : AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(subtitle,
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall),
              ],
            ),
          ),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.isActive,
    required this.statusText,
    required this.isDispatchPending,
    required this.countdown,
    required this.onCancel,
  });

  final bool isActive;
  final String statusText;
  final bool isDispatchPending;
  final int countdown;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isActive ? Icons.check_circle_rounded : Icons.circle_outlined,
                  color: isActive ? AppColors.success : AppColors.noData,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                    child: Text(statusText,
                        style: Theme.of(context).textTheme.bodyMedium)),
              ],
            ),
            if (isDispatchPending) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                      color: AppColors.error.withValues(alpha: 0.4)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.timer_rounded,
                        color: AppColors.error, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Emergency dispatching in ${countdown}s...',
                        style: const TextStyle(
                          color: AppColors.error,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    if (onCancel != null)
                      TextButton(
                        onPressed: onCancel,
                        style: TextButton.styleFrom(
                            foregroundColor: AppColors.error),
                        child: const Text('Cancel'),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _VoiceStatusCard extends StatelessWidget {
  const _VoiceStatusCard({
    required this.isListening,
    required this.statusText,
    required this.transcript,
  });

  final bool isListening;
  final String statusText;
  final String transcript;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isListening
                      ? Icons.hearing_rounded
                      : Icons.hearing_disabled_rounded,
                  color: isListening ? AppColors.info : AppColors.noData,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                    child: Text(statusText,
                        style: Theme.of(context).textTheme.bodyMedium)),
              ],
            ),
            if (transcript.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                '🎙 "$transcript"',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.info,
                    fontStyle: FontStyle.italic),
              ),
            ],
          ],
        ),
      ),
    );
  }
}