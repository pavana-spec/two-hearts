import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../session.dart';
import '../theme.dart';
import '../widgets/fx.dart';

/// Confirm a company email with a 6-digit code. Other members then see a
/// "verified work email" badge with the company name (never the address).
class WorkEmailScreen extends StatefulWidget {
  const WorkEmailScreen({super.key});

  @override
  State<WorkEmailScreen> createState() => _WorkEmailScreenState();
}

class _WorkEmailScreenState extends State<WorkEmailScreen> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  String? _sentTo;
  bool _testMode = false;
  bool _busy = false;

  Future<void> _send() async {
    final email = _email.text.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      showError(context, 'Enter your company email, e.g. name@company.com');
      return;
    }
    setState(() => _busy = true);
    try {
      final r = await context.read<Session>().api.startWorkEmail(email);
      setState(() {
        _sentTo = r.sentTo;
        _testMode = r.testMode;
        _code.clear();
      });
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify() async {
    if (_code.text.length != 6) return showError(context, 'Enter the 6-digit code');
    setState(() => _busy = true);
    final s = context.read<Session>();
    try {
      s.setMe(await s.api.verifyWorkEmail(_code.text));
      if (mounted) {
        setState(() => _sentTo = null);
        showInfo(context, 'Work email confirmed ✓');
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove() async {
    setState(() => _busy = true);
    final s = context.read<Session>();
    try {
      s.setMe(await s.api.removeWorkEmail());
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<Session>().me!;
    final verified = me.workEmail;
    return Scaffold(
      appBar: AppBar(title: const Text('Work email')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(gradient: kRomanceGradient, borderRadius: BorderRadius.circular(28)),
          child: const Row(children: [
            Icon(Icons.verified_rounded, color: Colors.white, size: 44),
            SizedBox(width: 14),
            Expanded(
              child: Text(
                'Confirm where you work. People see a "Verified work email" badge with your company name. Your email address stays private.',
                style: TextStyle(color: Colors.white, fontSize: 14),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 20),
        if (verified != null && _sentTo == null) ...[
          Card(
            child: ListTile(
              leading: const Icon(Icons.verified_rounded, color: Color(0xFF2E7D32), size: 32),
              title: Text(verified, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text('Confirmed'),
              trailing: TextButton(onPressed: _busy ? null : _remove, child: const Text('Remove')),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: _busy ? null : () => setState(() => _sentTo = ''),
            child: const Text('Change work email'),
          ),
        ] else if (_sentTo == null || _sentTo!.isEmpty) ...[
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: 'Company email',
              hintText: 'name@company.com',
              helperText: 'Personal emails like Gmail or Yahoo are not accepted',
              prefixIcon: Icon(Icons.business_center_rounded, color: kRose),
            ),
            onSubmitted: (_) => _send(),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _busy ? null : _send, child: Text(_busy ? 'Sending…' : 'Send confirmation code')),
        ] else ...[
          Text('Enter the 6-digit code we sent to\n$_sentTo', textAlign: TextAlign.center, style: const TextStyle(fontSize: 15)),
          if (_testMode) ...[
            const SizedBox(height: 6),
            const Text('Test mode: email sending is not set up yet. Use the test code 011011.',
                textAlign: TextAlign.center, style: TextStyle(color: Colors.orange)),
          ],
          const SizedBox(height: 16),
          TextField(
            controller: _code,
            autofocus: true,
            keyboardType: TextInputType.number,
            maxLength: 6,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 26, letterSpacing: 10),
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(counterText: '', hintText: '------'),
            onChanged: (v) {
              if (v.length == 6) _verify();
            },
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _busy ? null : _verify, child: Text(_busy ? 'Checking…' : 'Confirm')),
          TextButton(
            onPressed: _busy ? null : () => setState(() => _sentTo = ''),
            child: const Text('Use a different email'),
          ),
        ],
        if (_busy) const Padding(padding: EdgeInsets.only(top: 20), child: Center(child: PulsingHeart(size: 36))),
      ]),
    );
  }
}
