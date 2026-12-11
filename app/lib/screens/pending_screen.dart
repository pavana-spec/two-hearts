import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../session.dart';
import '../theme.dart';
import 'profile_form_screen.dart';

/// Shown after sign-up until an admin approves the profile.
class PendingScreen extends StatelessWidget {
  const PendingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.read<Session>();
    return Scaffold(
      appBar: AppBar(title: const Text('Profile under review'), actions: [
        IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Log out',
            onPressed: s.logout),
      ]),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.hourglass_top, size: 64, color: kCoral),
              const SizedBox(height: 16),
              const Text('Thank you for registering!',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              const Text(
                  'Our team is checking your profile. You can search and send interests once it is approved.',
                  textAlign: TextAlign.center),
              const SizedBox(height: 24),
              OutlinedButton.icon(
                icon: const Icon(Icons.refresh),
                label: const Text('Check again'),
                onPressed: () async {
                  try {
                    await s.refresh();
                  } catch (e) {
                    if (context.mounted) showError(context, e);
                  }
                },
              ),
              TextButton(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const ProfileFormScreen(isSignUp: false))),
                child: const Text('Edit my profile'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
