import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:stress_free/models/auth_service.dart';
import 'package:stress_free/views/auth_gate.dart';
import 'package:stress_free/presenters/notification_service.dart';
import 'package:stress_free/models/theme_manager.dart';

import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  await NotificationService().initialize();

  // Load the user's saved theme before displaying the application.
  await ThemeManager.instance.initialize();

  runApp(const StressFreeApp());
}

class StressFreeApp extends StatelessWidget {
  const StressFreeApp({super.key, this.authService});

  final AuthService? authService;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: ThemeManager.instance,
      builder: (context, child) {
        return MaterialApp(
          title: 'Stress-Free',
          theme: ThemeManager.instance.currentTheme,
          home: AuthGate(authService: authService),
        );
      },
    );
  }
}