import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'config.dart';
import 'screens/home_shell.dart';
import 'screens/login_screen.dart';
import 'screens/my_photos_screen.dart';
import 'screens/pending_screen.dart';
import 'screens/profile_form_screen.dart';
import 'session.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (AppConfig.devAuth) {
    final saved =
        (await SharedPreferences.getInstance()).getString(AppConfig.serverKey);
    if (saved != null && saved.isNotEmpty) AppConfig.apiBaseUrl = saved;
  }
  final session = Session();
  session.restore();
  runApp(ChangeNotifierProvider.value(
      value: session, child: const MatrimonyApp()));
}

class MatrimonyApp extends StatelessWidget {
  const MatrimonyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      // Phones set to large text (common on OnePlus) made labels spill into each other.
      // Keep the phone's text size, but cap it so layouts stay intact.
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        final forced = double.tryParse(const String.fromEnvironment('FORCE_TEXT_SCALE')) ?? 0; // preview testing only
        final scaler = forced > 0 ? TextScaler.linear(forced) : mq.textScaler;
        return MediaQuery(
          data: mq.copyWith(textScaler: scaler.clamp(minScaleFactor: 0.9, maxScaleFactor: 1.15)),
          child: child!,
        );
      },
      home: const _Gate(),
    );
  }
}

/// Sends the user to the right place: login, sign-up details, waiting for approval, or the app.
class _Gate extends StatelessWidget {
  const _Gate();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    if (s.loading)
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final me = s.me;
    if (me == null) return const LoginScreen();
    if (me.isAdmin) return const HomeShell();
    if (!me.profileComplete) return const ProfileFormScreen(isSignUp: true);
    // Step 2 of sign-up: at least a profile picture before going further
    if (me.profile?.photoUrl == null) return const MyPhotosScreen(signUp: true);
    if (!me.isApproved) return const PendingScreen();
    return const HomeShell();
  }
}
