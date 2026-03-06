import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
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

      final profileCompleted = await _userProfileService.hasCompletedProfile();
      if (!mounted) return;

      context.go(profileCompleted ? '/home' : '/profile-setup');
    } catch (e) {
      debugPrint('Auth bootstrap failed, routing to profile setup: $e');
      if (mounted) {
        context.go('/profile-setup');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Loading your SafeRoute profile...'),
            ],
          ),
        ),
      ),
    );
  }
}
