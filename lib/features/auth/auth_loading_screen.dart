// lib/features/auth/auth_loading_screen.dart
// FIX: Removed invalid `const` before non-const Column children.
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import 'user_profile_service.dart';

class AuthLoadingScreen extends StatefulWidget {
  const AuthLoadingScreen({super.key});

  @override
  State<AuthLoadingScreen> createState() => _AuthLoadingScreenState();
}

class _AuthLoadingScreenState extends State<AuthLoadingScreen> {
  final UserProfileService _userProfileService = UserProfileService();

  @override
  void initState() {
    super.initState();
    _resolveInitialRoute();
  }

  Future<void> _resolveInitialRoute() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        if (mounted) context.go('/login');
        return;
      }
      final profileCompleted =
          await _userProfileService.hasCompletedProfile();
      if (!mounted) return;
      context.go(profileCompleted ? '/home' : '/profile-setup');
    } catch (e) {
      debugPrint('Auth bootstrap failed: $e');
      if (mounted) context.go('/profile-setup');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.heroGradient),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.shield_rounded,
                    size: 52, color: Colors.white),
              ),
              const SizedBox(height: 24),
              const CircularProgressIndicator(
                  color: Colors.white, strokeWidth: 2.5),
              const SizedBox(height: 16),
              Text(
                'Loading SafeRoute...',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Colors.white.withValues(alpha: 0.9),
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}