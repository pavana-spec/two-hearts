import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/fx.dart';
import 'otp_screen.dart';

/// Step 1: enter the mobile number. A login code is sent to the member's email.
/// New members also enter their email once.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _phone = TextEditingController();
  final _email = TextEditingController();
  bool _needEmail = false;
  bool _busy = false;

  String get _e164 {
    final digits = _phone.text.replaceAll(RegExp(r'\D'), '');
    return '${AppConfig.defaultCountryCode}$digits';
  }

  Future<void> _sendOtp() async {
    final digits = _phone.text.replaceAll(RegExp(r'\D'), '');
    if (digits.length != 10) {
      showError(context, 'Please enter your 10-digit mobile number');
      return;
    }
    final email = _email.text.trim();
    if (_needEmail && !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      showError(context, 'Please enter a valid email address');
      return;
    }
    setState(() => _busy = true);
    final session = context.read<Session>();
    try {
      final r = await session.api
          .startEmailLogin(_e164, email: _needEmail ? email : null);
      if (!mounted) return;
      if (r.needEmail) {
        setState(() => _needEmail = true);
        showInfo(context,
            'New here? Enter your email. We send your login code there.');
        return;
      }
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => OtpScreen(
            phone: _e164,
            sentTo: r.sentTo,
            fixedCode: r.fixedCode,
            devCode: r.devCode),
      ));
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editServer() async {
    final ctrl = TextEditingController(text: AppConfig.apiBaseUrl);
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Server address'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.url,
          decoration:
              const InputDecoration(hintText: 'http://192.168.1.5:4000'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
              child: const Text('Save')),
        ],
      ),
    );
    if (value == null || value.isEmpty) return;
    final url =
        value.endsWith('/') ? value.substring(0, value.length - 1) : value;
    await (await SharedPreferences.getInstance())
        .setString(AppConfig.serverKey, url);
    setState(() => AppConfig.apiBaseUrl = url);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: RomanticBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 900),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, child) => Opacity(
                    opacity: v,
                    child: Transform.translate(
                        offset: Offset(0, 40 * (1 - v)), child: child),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(28),
                            boxShadow: const [
                              BoxShadow(
                                  color: Color(0x55000000),
                                  blurRadius: 24,
                                  offset: Offset(0, 10))
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(28),
                            child: Image.asset('assets/logo.png',
                                width: 96, height: 96),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text(AppConfig.appName,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 40,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.5,
                            shadows: [
                              Shadow(
                                  color: Color(0x44000000),
                                  blurRadius: 10,
                                  offset: Offset(0, 3))
                            ],
                          )),
                      const SizedBox(height: 4),
                      const Text('Where two hearts find their vibe',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white, fontSize: 16)),
                      const SizedBox(height: 32),
                      GlassCard(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(children: [
                                const PulsingHeart(size: 22),
                                const SizedBox(width: 8),
                                Text(
                                    _needEmail
                                        ? 'Welcome! One more step'
                                        : 'Log in or sign up',
                                    style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold)),
                              ]),
                              const SizedBox(height: 16),
                              TextField(
                                controller: _phone,
                                keyboardType: TextInputType.phone,
                                maxLength: 10,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly
                                ],
                                decoration: InputDecoration(
                                  labelText: 'Mobile number',
                                  prefixText:
                                      '${AppConfig.defaultCountryCode} ',
                                  prefixIcon: const Icon(
                                      Icons.phone_iphone_rounded,
                                      color: kRose),
                                  counterText: '',
                                  border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(16)),
                                ),
                                onChanged: (_) {
                                  if (_needEmail)
                                    setState(() => _needEmail = false);
                                },
                                onSubmitted: (_) => _sendOtp(),
                              ),
                              AnimatedSize(
                                duration: const Duration(milliseconds: 300),
                                curve: Curves.easeOut,
                                child: _needEmail
                                    ? Padding(
                                        padding: const EdgeInsets.only(top: 12),
                                        child: TextField(
                                          controller: _email,
                                          autofocus: true,
                                          keyboardType:
                                              TextInputType.emailAddress,
                                          autocorrect: false,
                                          decoration: InputDecoration(
                                            labelText: 'Email',
                                            helperText:
                                                'Your login code will be sent here every time',
                                            prefixIcon: const Icon(
                                                Icons.mail_outline_rounded,
                                                color: kRose),
                                            border: OutlineInputBorder(
                                                borderRadius:
                                                    BorderRadius.circular(16)),
                                          ),
                                          onSubmitted: (_) => _sendOtp(),
                                        ),
                                      )
                                    : const SizedBox(width: double.infinity),
                              ),
                              const SizedBox(height: 18),
                              _GradientButton(
                                busy: _busy,
                                label: _needEmail
                                    ? 'Send code to email'
                                    : 'Get login code',
                                onTap: _sendOtp,
                              ),
                              if (AppConfig.devAuth)
                                TextButton.icon(
                                  onPressed: _editServer,
                                  icon:
                                      const Icon(Icons.dns_outlined, size: 18),
                                  label: Text('Server: ${AppConfig.apiBaseUrl}',
                                      overflow: TextOverflow.ellipsis),
                                ),
                            ]),
                      ),
                      const SizedBox(height: 20),
                      const Text(
                          'By continuing you agree to our Terms and Privacy Policy.',
                          textAlign: TextAlign.center,
                          style:
                              TextStyle(fontSize: 12, color: Colors.white70)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Rose → coral gradient button with a little shine, used on the login screens.
class _GradientButton extends StatelessWidget {
  final bool busy;
  final String label;
  final VoidCallback onTap;
  const _GradientButton(
      {required this.busy, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Ink(
        height: 54,
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [kRose, Color(0xFFF2557A), kCoral]),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
                color: kRose.withValues(alpha: 0.35),
                blurRadius: 14,
                offset: const Offset(0, 6))
          ],
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: busy ? null : onTap,
          child: Center(
            child: busy
                ? const SizedBox(
                    height: 22,
                    width: 22,
                    child: CircularProgressIndicator(
                        strokeWidth: 2.5, color: Colors.white))
                : Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(label,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.bold)),
                    const SizedBox(width: 8),
                    const Icon(Icons.favorite_rounded,
                        color: Colors.white, size: 18),
                  ]),
          ),
        ),
      ),
    );
  }
}
