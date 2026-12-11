import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../session.dart';
import '../theme.dart';
import '../widgets/fx.dart';
import '../widgets/photo_source.dart';

/// Selfie verification: copy a random pose in a live selfie; the team checks it
/// against the profile photos and adds the blue ✓ badge.
class VerifyScreen extends StatefulWidget {
  const VerifyScreen({super.key});

  @override
  State<VerifyScreen> createState() => _VerifyScreenState();
}

class _VerifyScreenState extends State<VerifyScreen> {
  Map<String, dynamic>? _v;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final v = await context.read<Session>().api.verification();
      if (mounted) setState(() => _v = v);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _takeSelfie() async {
    if (!kIsWeb) {
      final st = await Permission.camera.request();
      if (!st.isGranted) {
        if (mounted) showError(context, 'Allow the camera to take your selfie');
        if (st.isPermanentlyDenied) await openAppSettings();
        return;
      }
    }
    // Camera only (no gallery) so it's a live selfie
    final file = await ImagePicker().pickImage(
        source: ImageSource.camera, preferredCameraDevice: CameraDevice.front, maxWidth: 1080, imageQuality: 85);
    if (file == null || !mounted) return;
    final problem = await checkFaces(file, FaceRule.single);
    if (problem != null) {
      if (mounted) await showPhotoProblem(context, problem);
      return;
    }
    if (!mounted) return;
    setState(() => _busy = true);
    final s = context.read<Session>();
    try {
      await s.api.submitVerification(await file.readAsBytes(), 'selfie.jpg', _v!['pose']);
      await _load();
      if (mounted) showInfo(context, 'Selfie sent! We usually check within a day.');
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = _v;
    final status = v?['status'] as String?;
    return Scaffold(
      appBar: AppBar(
        flexibleSpace: const DecoratedBox(decoration: BoxDecoration(gradient: kRomanceGradient)),
        title: const Text('Get verified'),
      ),
      body: v == null
          ? const Center(child: PulsingHeart(size: 44))
          : ListView(padding: const EdgeInsets.all(24), children: [
              Center(
                child: Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(color: const Color(0xFF1D9BF0).withValues(alpha: 0.12), shape: BoxShape.circle),
                  child: const Icon(Icons.verified_rounded, color: Color(0xFF1D9BF0), size: 64),
                ),
              ),
              const SizedBox(height: 16),
              if (status == 'APPROVED') ...[
                const Text("You're verified ✓", textAlign: TextAlign.center, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
                const SizedBox(height: 8),
                const Text('Your profile shows the blue badge, so people know you are real.',
                    textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)),
              ] else if (status == 'PENDING') ...[
                const Text('Checking your selfie…', textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                const SizedBox(height: 8),
                const Text("Our team compares it with your profile photos. You'll get the blue badge once approved, usually within a day.",
                    textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)),
              ] else ...[
                const Text('Show people you are real', textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                const SizedBox(height: 8),
                const Text('Verified profiles get more likes. Women can choose to see only verified members.',
                    textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)),
                if (status == 'REJECTED') ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(14)),
                    child: Text('Your last selfie was not approved${v['note'] != null ? ': ${v['note']}' : ''}. Please try again.',
                        style: TextStyle(color: Colors.red.shade800)),
                  ),
                ],
                const SizedBox(height: 22),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(gradient: kRomanceGradient, borderRadius: BorderRadius.circular(22)),
                  child: Column(children: [
                    const Text('Copy this pose in your selfie', style: TextStyle(color: Colors.white70)),
                    const SizedBox(height: 8),
                    Text(v['pose'], textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
                  ]),
                ),
                const SizedBox(height: 10),
                const Text('Make sure your face is clear and well lit. Only our team sees this selfie.',
                    textAlign: TextAlign.center, style: TextStyle(color: Colors.black45, fontSize: 12)),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: _busy ? null : _takeSelfie,
                  icon: const Icon(Icons.camera_front_rounded),
                  label: Text(_busy ? 'Sending…' : 'Take selfie'),
                ),
              ],
            ]),
    );
  }
}
