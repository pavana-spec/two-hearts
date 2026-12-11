import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../session.dart';
import '../theme.dart';

const _reasons = ['Fake profile', 'Rude or abusive', 'Asking for money', 'Inappropriate photos', 'Harassment', 'Underage', 'Other'];

/// ⋮ menu with Block and Report. Calls [onBlocked] after either, so the screen can close.
class SafetyMenuButton extends StatelessWidget {
  final Profile profile;
  final VoidCallback onBlocked;
  final Color? color;
  const SafetyMenuButton({super.key, required this.profile, required this.onBlocked, this.color});

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      icon: Icon(Icons.more_vert_rounded, color: color),
      onSelected: (v) => v == 'block' ? _block(context) : _report(context),
      itemBuilder: (_) => const [
        PopupMenuItem(value: 'block', child: ListTile(leading: Icon(Icons.block_rounded), title: Text('Block'), dense: true)),
        PopupMenuItem(
            value: 'report',
            child: ListTile(leading: Icon(Icons.flag_rounded, color: Colors.redAccent), title: Text('Report'), dense: true)),
      ],
    );
  }

  Future<void> _block(BuildContext context) async {
    final first = profile.fullName.split(' ').first;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Block $first?'),
        content: Text('$first won\'t be able to see you, message you or call you, and you won\'t see $first again. $first is not told.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Block')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await context.read<Session>().api.block(profile.userId);
      if (context.mounted) showInfo(context, '$first is blocked');
      onBlocked();
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  Future<void> _report(BuildContext context) async {
    final first = profile.fullName.split(' ').first;
    String? reason;
    final details = TextEditingController();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(ctx).viewInsets.bottom + 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Report $first', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            const Text('Our team reviews every report. Your report is private.', style: TextStyle(color: Colors.black54)),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final r in _reasons)
                ChoiceChip(
                  label: Text(r),
                  selected: reason == r,
                  selectedColor: kRose.withValues(alpha: 0.18),
                  onSelected: (_) => setS(() => reason = r),
                ),
            ]),
            const SizedBox(height: 12),
            TextField(
              controller: details,
              maxLines: 3,
              maxLength: 1000,
              decoration: const InputDecoration(hintText: 'What happened? (optional)'),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
              onPressed: reason == null ? null : () => Navigator.pop(ctx, true),
              icon: const Icon(Icons.flag_rounded),
              label: Text('Report and block $first'),
            ),
          ]),
        ),
      ),
    );
    if (ok != true || reason == null || !context.mounted) return;
    try {
      await context.read<Session>().api.report(profile.userId, reason!, details: details.text.trim());
      if (context.mounted) showInfo(context, 'Thanks for reporting. $first is blocked.');
      onBlocked();
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }
}
