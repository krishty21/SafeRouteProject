import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart'; // 1. Import this
import 'package:go_router/go_router.dart';
import 'router/app_router.dart';
import 'firebase_options.dart'; // 2. This import should work now!

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // 3. This is the critical part that fixes the Red Screen
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  runApp(const SafeRouteApp());
}

class SafeRouteApp extends StatelessWidget {
  const SafeRouteApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'SafeRoute',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
      ),
      routerConfig: AppRouter.router,
      debugShowCheckedModeBanner: false,
    );
  }
}