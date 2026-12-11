import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/avatar.dart';
import 'call_screen.dart';

/// Full-screen "X is calling you" with Answer / Decline.
class IncomingCallScreen extends StatefulWidget {
  final CallInfo call;
  const IncomingCallScreen({super.key, required this.call});

  @override
  State<IncomingCallScreen> createState() => _IncomingCallScreenState();
}

class _IncomingCallScreenState extends State<IncomingCallScreen> {
  Timer? _poll;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // Close if the caller gives up or the ring times out.
    _poll = Timer.periodic(const Duration(seconds: 2), (_) async {
      try {
        final c = await context.read<Session>().api.callStatus(widget.call.id);
        if (c.status != 'RINGING' && mounted && !_busy)
          Navigator.of(context).pop();
      } catch (_) {}
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _answer() async {
    setState(() => _busy = true);
    _poll?.cancel();
    try {
      final c = await context.read<Session>().api.acceptCall(widget.call.id);
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => CallScreen(call: c)));
    } catch (e) {
      if (mounted) {
        showError(context, e);
        Navigator.of(context).pop();
      }
    }
  }

  Future<void> _decline() async {
    setState(() => _busy = true);
    _poll?.cancel();
    try {
      await context.read<Session>().api.declineCall(widget.call.id);
    } catch (_) {}
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final other = widget.call.other;
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: const Color(0xFF2B0F1D),
        body: SafeArea(
          child: Column(
            children: [
              const SizedBox(height: 60),
              Avatar(
                  url: other?.photoUrl,
                  name: other?.fullName ?? '?',
                  radius: 64),
              const SizedBox(height: 18),
              Text(other?.fullName ?? 'Someone',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text(
                  widget.call.isVideo
                      ? 'Incoming video call…'
                      : 'Incoming voice call…',
                  style: const TextStyle(color: Colors.white70, fontSize: 18)),
              if (other != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                      '${other.age} yrs · ${other.occupation} · ${other.city}',
                      style: const TextStyle(color: Colors.white54)),
                ),
              const Spacer(),
              Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                _action(Icons.call_end, 'Decline', Colors.red,
                    _busy ? null : _decline),
                _action(widget.call.isVideo ? Icons.videocam : Icons.call,
                    'Answer', Colors.green, _busy ? null : _answer),
              ]),
              const SizedBox(height: 60),
            ],
          ),
        ),
      ),
    );
  }

  Widget _action(
          IconData icon, String label, Color color, VoidCallback? onTap) =>
      Column(children: [
        SizedBox(
          width: 72,
          height: 72,
          child: Material(
            color: color,
            shape: const CircleBorder(),
            child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onTap,
                child: Icon(icon, color: Colors.white, size: 32)),
          ),
        ),
        const SizedBox(height: 8),
        Text(label, style: const TextStyle(color: Colors.white)),
      ]);
}
