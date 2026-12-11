import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../session.dart';
import '../theme.dart';
import '../widgets/avatar.dart';
import '../widgets/fx.dart';
import 'my_photos_screen.dart';
import 'premium_screen.dart';
import 'rewards_screen.dart';
import 'verify_screen.dart';
import 'profile_form_screen.dart';
import 'work_email_screen.dart';
import 'wallet_screen.dart';

class MyProfileScreen extends StatelessWidget {
  const MyProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final me = s.me!;
    final p = me.profile;
    return Scaffold(
      appBar: AppBar(title: const Text('My profile')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (p != null) ...[
                Center(
                  child: GestureDetector(
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MyPhotosScreen())),
                    child: Avatar(url: p.photoUrl, name: p.fullName, radius: 56),
                  ),
                ),
                const SizedBox(height: 12),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Flexible(
                    child: Text(p.fullName,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                  ),
                  if (me.verified) ...[const SizedBox(width: 6), const VerifiedBadge(size: 22)],
                ]),
                Text('${p.age} yrs · ${p.occupation} · ${p.location}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.black54)),
              ] else
                const Text('No profile yet', textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Text(me.phone, textAlign: TextAlign.center),
              const SizedBox(height: 4),
              Center(
                child: Chip(
                  label: Text(me.isAdmin
                      ? 'Admin'
                      : me.status[0] + me.status.substring(1).toLowerCase()),
                  backgroundColor: kCoin.withValues(alpha: 0.2),
                  side: BorderSide.none,
                ),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                icon: const Icon(Icons.edit),
                label:
                    Text(p == null ? 'Create profile' : 'Edit profile'),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const ProfileFormScreen(isSignUp: false))),
              ),
              const SizedBox(height: 12),
              if (p != null) ...[
                OutlinedButton.icon(
                  icon: const Icon(Icons.photo_library_rounded, color: kRose),
                  label: Text('My photos (${p.photos.length}/6)'),
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MyPhotosScreen())),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  icon: Icon(me.workEmail != null ? Icons.verified_rounded : Icons.business_center_rounded,
                      color: me.workEmail != null ? const Color(0xFF2E7D32) : kRose),
                  label: Text(me.workEmail != null ? 'Work email confirmed' : 'Confirm work email'),
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WorkEmailScreen())),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  icon: const Icon(Icons.verified_rounded, color: Color(0xFF1D9BF0)),
                  label: Text(me.verified ? 'Photo verified ✓' : 'Get verified (blue badge)'),
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const VerifyScreen())),
                ),
                const SizedBox(height: 12),
                if (p.gender == 'FEMALE') ...[
                  OutlinedButton.icon(
                    icon: const Icon(Icons.stars_rounded, color: kGold),
                    label: Text('My rewards: ${me.rewardPoints} points'),
                    onPressed: () => Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => const RewardsScreen()))
                        .then((_) => context.read<Session>().refresh()),
                  ),
                  const SizedBox(height: 12),
                ],
              ],
              if (!me.isAdmin && me.profileComplete && me.isApproved) ...[
                if (me.profile?.gender != 'FEMALE' || me.isPremium) ...[
                  SizedBox(
                    height: 50,
                    child: DecoratedBox(
                      decoration: BoxDecoration(gradient: kGoldGradient, borderRadius: BorderRadius.circular(16)),
                      child: TextButton.icon(
                        style: TextButton.styleFrom(foregroundColor: Colors.white),
                        icon: const Icon(Icons.workspace_premium_rounded),
                        label: Text(me.isPremium ? 'Premium active 👑' : 'Get Premium',
                            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                        onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PremiumScreen())),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                OutlinedButton.icon(
                  icon: const Icon(Icons.monetization_on, color: kCoin),
                  label: Text('My coins: ${me.coinBalance}'),
                  onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const WalletScreen())),
                ),
                const SizedBox(height: 12),
              ],
              OutlinedButton.icon(
                icon: const Icon(Icons.logout),
                label: const Text('Log out'),
                onPressed: s.logout,
              ),
              if (!me.isAdmin) ...[
                const SizedBox(height: 28),
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
                  icon: const Icon(Icons.delete_forever_rounded),
                  label: const Text('Delete my account'),
                  onPressed: () => _confirmDelete(context),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Two-step confirmation: explain what is lost, then type DELETE.
Future<void> _confirmDelete(BuildContext context) async {
  final typed = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: const Text('Delete your account?'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('This deletes right away and cannot be undone:'),
            const SizedBox(height: 8),
            const Text('• Your profile, photos and selfie verification\n'
                '• Your chats, likes, matches, gifts and calls\n'
                '• Your coins and reward points (no refund)'),
            const SizedBox(height: 14),
            const Text('Type DELETE to confirm', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            TextField(
              controller: typed,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(hintText: 'DELETE'),
              onChanged: (_) => setState(() {}),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep my account')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: typed.text.trim().toUpperCase() == 'DELETE' ? () => Navigator.pop(ctx, true) : null,
            child: const Text('Delete forever'),
          ),
        ],
      ),
    ),
  );
  if (ok != true || !context.mounted) return;
  final session = context.read<Session>();
  try {
    await session.api.deleteMyAccount();
    if (context.mounted) showInfo(context, 'Your account has been deleted');
    await session.logout();
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}
