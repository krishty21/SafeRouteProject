import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:provider/provider.dart';
import 'router/app_router.dart';
import 'firebase_options.dart';
import 'features/emergency/shake_detector_service.dart';
import 'features/emergency/voice_emergency_service.dart';
import 'core/theme/app_theme.dart';
import 'core/services/notification_service.dart';
import 'core/services/background_service_manager.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Firebase
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // Initialize notification channels first (creates Android channels)
  await NotificationService.instance.initialize();

  // Initialize background services — wrapped in try-catch so a foreground-
  // service permission error on first launch doesn't crash the whole app.
  try {
    await BackgroundServiceManager.initializeBackgroundServices();
  } catch (e) {
    debugPrint('[main] Background service init failed (non-fatal): $e');
  }

  runApp(const SafeRouteApp());
}

class SafeRouteApp extends StatelessWidget {
  const SafeRouteApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ShakeDetectorService()),
        ChangeNotifierProvider(create: (_) => VoiceEmergencyService()),
      ],
      child: MaterialApp.router(
        title: 'SafeRoute',
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: ThemeMode.light,
        routerConfig: AppRouter.router,
        debugShowCheckedModeBanner: false,
      ),
    );
  }
}
