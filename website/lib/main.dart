import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:go_router/go_router.dart';

import 'pages/login_page.dart';
import 'pages/register_page.dart';
import 'pages/dashboard_page.dart';
import 'pages/settings_page.dart';
import 'pages/batch_detail_page.dart';
import 'pages/fermentation_input_page.dart';
import 'pages/live_monitoring_page.dart';
import 'pages/ai_prediction_page.dart';
import 'pages/recommendations_page.dart';
import 'pages/reports_page.dart';
import 'pages/notifications_page.dart';
import 'firebase_options.dart';

/// Off by default: the app uses the REAL Firebase project (smart-tuba).
/// To use the local emulators instead, run with:
///   --dart-define=USE_EMULATOR=true
const bool _useEmulator =
    bool.fromEnvironment('USE_EMULATOR', defaultValue: false);

/// Address of the computer running the emulators (only used when
/// USE_EMULATOR=true). For a phone on the same Wi-Fi:
///   --dart-define=EMU_HOST=192.168.1.20
const String _emuHost =
    String.fromEnvironment('EMU_HOST', defaultValue: '127.0.0.1');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // Emulators are opt-in only.
  if (kIsWeb && _useEmulator) {
    FirebaseFirestore.instance.useFirestoreEmulator(
      _emuHost,
      8080,
    );
    FirebaseStorage.instance.useStorageEmulator(
      _emuHost,
      9199,
    );
  }

  runApp(const SmartTubaApp());
}

final GoRouter _router = GoRouter(
  initialLocation: '/login',
  routes: [
    GoRoute(
      path: '/login',
      builder: (context, state) => const LoginPage(),
    ),
    GoRoute(
      path: '/register',
      builder: (context, state) => const RegisterPage(),
    ),
    GoRoute(
      path: '/dashboard',
      builder: (context, state) => const DashboardPage(),
    ),
    GoRoute(
      path: '/settings',
      builder: (context, state) => const SettingsPage(),
    ),
    GoRoute(
      path: '/batch/:id',
      builder: (context, state) => BatchDetailPage(
        batchId: state.pathParameters['id']!,
      ),
    ),
    GoRoute(
      path: '/fermentation-input',
      builder: (context, state) => const FermentationInputPage(),
    ),
    GoRoute(
      path: '/live-monitoring',
      builder: (context, state) => const LiveMonitoringPage(),
    ),
    GoRoute(
      path: '/ai-prediction',
      builder: (context, state) => const AiPredictionPage(),
    ),
    GoRoute(
      path: '/recommendations',
      builder: (context, state) => const RecommendationsPage(),
    ),
    GoRoute(
      path: '/reports',
      builder: (context, state) => const ReportsPage(),
    ),
    GoRoute(
      path: '/notifications',
      builder: (context, state) => const NotificationsPage(),
    ),
  ],
);

class SmartTubaApp extends StatelessWidget {
  const SmartTubaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'SmartTuba',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: Colors.teal,
        useMaterial3: true,
        inputDecorationTheme: const InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
        ),
      ),
      routerConfig: _router,
    );
  }
}
