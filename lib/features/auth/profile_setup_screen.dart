// lib/features/auth/profile_setup_screen.dart — polished UI, no logic changes
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/custom_button.dart';
import '../../core/widgets/custom_text_field.dart';
import '../../core/widgets/loading_overlay.dart';

class ProfileSetupScreen extends StatefulWidget {
  const ProfileSetupScreen({super.key});

  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final List<TextEditingController> _contactControllers = [
    TextEditingController(),
    TextEditingController(),
    TextEditingController(),
  ];
  bool _isLoading = false;
  int _contactCount = 3;

  @override
  void dispose() {
    _nameController.dispose();
    for (final c in _contactControllers) {
      c.dispose();
    }
    super.dispose();
  }

  void _addContact() {
    if (_contactCount < 5) {
      setState(() {
        _contactCount++;
        _contactControllers.add(TextEditingController());
      });
    }
  }

  void _removeContact(int index) {
    if (_contactCount > 3) {
      setState(() {
        _contactControllers[index].dispose();
        _contactControllers.removeAt(index);
        _contactCount--;
      });
    }
  }

  String? _validatePhone(String? value) {
    if (value == null || value.isEmpty) return 'Required';
    if (value.length != 10) return 'Must be 10 digits';
    if (!RegExp(r'^[6-9]\d{9}$').hasMatch(value)) {
      return 'Enter a valid Indian mobile number';
    }
    return null;
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception('Not authenticated');

      final contacts = _contactControllers
          .take(_contactCount)
          .map((c) => c.text.trim())
          .toList();

      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .set({
        'name': _nameController.text.trim(),
        'phone': user.phoneNumber,
        'emergencyContacts': contacts,
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (mounted) context.go('/home');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Error: ${e.toString()}'),
            backgroundColor: AppColors.error));
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Complete Your Profile'),
        automaticallyImplyLeading: false,
      ),
      body: LoadingOverlay(
        isLoading: _isLoading,
        message: 'Saving profile...',
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Welcome card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                              gradient: AppColors.primaryGradient,
                              borderRadius: BorderRadius.circular(14)),
                          child: const Icon(Icons.person_rounded,
                              color: Colors.white, size: 28),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('One More Step!',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleLarge),
                              const SizedBox(height: 2),
                              Text(
                                'Add emergency contacts so SafeRoute can protect you.',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 24),

                CustomTextField(
                  label: 'Your Full Name',
                  hint: 'e.g. Priya Sharma',
                  controller: _nameController,
                  textCapitalization: TextCapitalization.words,
                  prefixIcon: const Icon(Icons.person_outline_rounded),
                  validator: (v) =>
                      (v == null || v.isEmpty) ? 'Please enter your name' : null,
                ),

                const SizedBox(height: 28),

                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Emergency Contacts',
                            style: Theme.of(context).textTheme.titleMedium),
                        Text('Min 3, max 5 contacts',
                            style: Theme.of(context).textTheme.bodySmall),
                      ],
                    ),
                    if (_contactCount < 5)
                      FilledButton.icon(
                        onPressed: _addContact,
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Add'),
                        style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 8)),
                      ),
                  ],
                ),

                const SizedBox(height: 16),

                ...List.generate(_contactCount, (i) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: CustomTextField(
                            label:
                                'Contact ${i + 1}${i == 0 ? ' (Primary)' : ''}',
                            hint: '10-digit mobile number',
                            controller: _contactControllers[i],
                            keyboardType: TextInputType.phone,
                            maxLength: 10,
                            prefixIcon: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 12),
                              child: Text('+91',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: i == 0
                                        ? AppColors.primary
                                        : AppColors.textSecondary,
                                  )),
                            ),
                            validator: _validatePhone,
                          ),
                        ),
                        if (_contactCount > 3) ...[
                          const SizedBox(width: 8),
                          Padding(
                            padding: const EdgeInsets.only(top: 28),
                            child: IconButton.outlined(
                              onPressed: () => _removeContact(i),
                              icon: const Icon(Icons.remove_rounded),
                              color: AppColors.error,
                              style: IconButton.styleFrom(
                                  side: BorderSide(
                                      color: AppColors.error
                                          .withValues(alpha: 0.4))),
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                }),

                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.info.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                        color: AppColors.info.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.info_outline_rounded,
                          color: AppColors.info, size: 18),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'These contacts will be notified immediately if you trigger SOS or your journey is overdue.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 28),

                CustomButton.large(
                  label: 'Continue to SafeRoute',
                  onPressed: _saveProfile,
                  icon: Icons.arrow_forward_rounded,
                  isLoading: _isLoading,
                ),

                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}