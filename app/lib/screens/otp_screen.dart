import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../session.dart';
import '../theme.dart';
import '../widgets/fx.dart';

/// Step 2: enter the 6-digit code that was emailed.
class OtpScreen extends StatefulWidget {
  final String phone;
  final String? sentTo;
  final bool
      fixedCode; // server uses one fixed login code for now; nothing is sent
  final String? devCode; // only from a test server with no email set up
  const OtpScreen(
      {super.key,
      required this.phone,
      this.sentTo,
      this.fixedCode = false,
      this.devCode});

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  final _code = TextEditingController();
  bool _busy = false;
  late String _sentTo = widget.sentTo ?? 'your email';
  late String? _devCode = widget.devCode;

  Future<void> _verify() async {
    if (_code.text.length != 6) {
      showError(context, 'Enter the 6-digit code');
      return;
    }
    setState(() => _busy = true);
    try {
      await context.read<Session>().verifyEmailCode(widget.phone, _code.text);
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    try {
      final r = await context.read<Session>().api.startEmailLogin(widget.phone);
      if (!mounted) return;
      setState(() {
        _sentTo = r.sentTo ?? _sentTo;
        _devCode = r.devCode;
      });
      showInfo(context, 'New code sent');
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          foregroundColor: Colors.white),
      body: RomanticBackground(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    widget.fixedCode
                        ? const PulsingHeart(size: 56)
                        : const Icon(Icons.mark_email_read_outlined,
                            size: 56, color: kRose),
                    const SizedBox(height: 12),
                    if (widget.fixedCode)
                      Text('Enter the 6-digit login code for\n${widget.phone}',
                          textAlign: TextAlign.center)
                    else ...[
                      Text('We emailed a 6-digit code to\n$_sentTo',
                          textAlign: TextAlign.center),
                      const SizedBox(height: 4),
                      const Text(
                          "Can't find it? Check your Spam or Promotions folder.",
                          textAlign: TextAlign.center,
                          style:
                              TextStyle(fontSize: 12, color: Colors.black54)),
                    ],
                    if (_devCode != null) ...[
                      const SizedBox(height: 8),
                      Text('Test server code: $_devCode',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.orange)),
                    ],
                    const SizedBox(height: 20),
                    TextField(
                      controller: _code,
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 26, letterSpacing: 10),
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: InputDecoration(
                        counterText: '',
                        hintText: '------',
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16)),
                      ),
                      onChanged: (v) {
                        if (v.length == 6) _verify();
                      },
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                        onPressed: _busy ? null : _verify,
                        child: Text(_busy ? 'Checking…' : 'Log in')),
                    if (!widget.fixedCode)
                      TextButton(
                          onPressed: _busy ? null : _resend,
                          child: const Text('Send a new code')),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
