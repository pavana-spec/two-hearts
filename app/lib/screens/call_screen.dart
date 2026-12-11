import 'dart:async';

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/avatar.dart';

/// Voice or video call. The caller sees it ring first; billing runs on the
/// server from the moment the other person answers.
class CallScreen extends StatefulWidget {
  final CallInfo call;
  const CallScreen({super.key, required this.call});

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  late CallInfo _call = widget.call;
  RtcEngine? _engine;
  int? _remoteUid;
  bool _muted = false;
  bool _cameraOff = false;
  bool _ending = false;
  Timer? _poll;
  Timer? _tick;
  int _elapsed = 0;

  bool get _realCall => !_call.devMode && !kIsWeb && _call.agora?.appId != null;

  @override
  void initState() {
    super.initState();
    _joinMedia();
    if (_call.status == 'ACTIVE') _startTimer();
    // Watch the call: ringing → answered, or the other side hung up.
    _poll = Timer.periodic(const Duration(seconds: 2), (_) => _refresh());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _tick?.cancel();
    _leaveMedia();
    super.dispose();
  }

  Future<void> _joinMedia() async {
    if (!_realCall) return;
    final perms = [Permission.microphone, if (_call.isVideo) Permission.camera];
    final results = await perms.request();
    if (results.values.any((s) => !s.isGranted)) {
      if (mounted)
        showError(context,
            'Allow microphone${_call.isVideo ? ' and camera' : ''} to make calls');
      _hangUp();
      return;
    }
    final a = _call.agora!;
    final engine = createAgoraRtcEngine();
    await engine.initialize(RtcEngineContext(
        appId: a.appId!,
        channelProfile: ChannelProfileType.channelProfileCommunication));
    engine.registerEventHandler(RtcEngineEventHandler(
      onUserJoined: (_, uid, __) => setState(() => _remoteUid = uid),
      onUserOffline: (_, __, ___) => _hangUp(),
    ));
    await engine.enableAudio();
    if (_call.isVideo) {
      await engine.enableVideo();
      await engine.startPreview();
    }
    await engine.joinChannel(
      token: a.token ?? '',
      channelId: a.channel,
      uid: a.uid,
      options: const ChannelMediaOptions(
          clientRoleType: ClientRoleType.clientRoleBroadcaster),
    );
    if (mounted) setState(() => _engine = engine);
  }

  Future<void> _leaveMedia() async {
    final e = _engine;
    _engine = null;
    if (e != null) {
      await e.leaveChannel();
      await e.release();
    }
  }

  void _startTimer() {
    _tick?.cancel();
    final started = _call.startedAt ?? DateTime.now();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      setState(() => _elapsed = DateTime.now().difference(started).inSeconds);
      if (_elapsed >= _call.maxSeconds) _hangUp(reason: 'Call time limit reached');
    });
  }

  Future<void> _refresh() async {
    if (_ending) return;
    try {
      final c = await context.read<Session>().api.callStatus(_call.id);
      if (!mounted) return;
      final wasRinging = _call.status == 'RINGING';
      setState(() => _call = CallInfo(
            id: c.id,
            type: c.type,
            status: c.status,
            role: c.role,
            ratePerMin: c.ratePerMin,
            price: c.price,
            maxSeconds: c.maxSeconds,
            startedAt: c.startedAt,
            durationSeconds: c.durationSeconds,
            coinsCharged: c.coinsCharged,
            devMode: _call.devMode,
            agora: _call.agora,
            other: c.other ?? _call.other,
          ));
      if (wasRinging && c.status == 'ACTIVE') _startTimer();
      if (c.isOver) {
        const msgs = {
          'DECLINED': 'Call declined',
          'MISSED': 'No answer',
          'CANCELLED': 'Call cancelled',
          'ENDED': 'Call ended',
        };
        _finish(c, msgs[c.status]);
      }
    } catch (_) {}
  }

  Future<void> _hangUp({String? reason}) async {
    if (_ending) return;
    _ending = true;
    _poll?.cancel();
    _tick?.cancel();
    try {
      final c = await context.read<Session>().api.endCall(_call.id);
      _finish(c, reason);
    } catch (e) {
      if (mounted) {
        showError(context, e);
        Navigator.of(context).pop();
      }
    }
  }

  void _finish(CallInfo c, String? reason) {
    _ending = true;
    _poll?.cancel();
    _tick?.cancel();
    _leaveMedia();
    if (!mounted) return;
    final session = context.read<Session>();
    session.refresh().catchError((_) {});
    final parts = <String>[
      if (reason != null) reason,
      if (c.durationSeconds != null && c.durationSeconds! > 0)
        'Duration ${_fmt(c.durationSeconds!)}',
      if (c.isCaller && (c.coinsCharged ?? 0) > 0)
        '${c.coinsCharged} coins used',
    ];
    if (parts.isNotEmpty) showInfo(context, parts.join(' · '));
    Navigator.of(context).pop();
  }

  String _fmt(int s) =>
      '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final other = _call.other;
    final ringing = _call.status == 'RINGING';
    final engine = _engine;
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: const Color(0xFF2B0F1D),
        body: Stack(
          children: [
            if (_call.isVideo && engine != null && _remoteUid != null)
              Positioned.fill(
                child: AgoraVideoView(
                  controller: VideoViewController.remote(
                    rtcEngine: engine,
                    canvas: VideoCanvas(uid: _remoteUid),
                    connection: RtcConnection(channelId: _call.agora!.channel),
                  ),
                ),
              ),
            if (_call.isVideo && engine != null && !_cameraOff)
              Positioned(
                right: 16,
                top: 60,
                width: 110,
                height: 160,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: AgoraVideoView(
                      controller: VideoViewController(
                          rtcEngine: engine,
                          canvas: const VideoCanvas(uid: 0))),
                ),
              ),
            SafeArea(
              child: Column(
                children: [
                  const SizedBox(height: 40),
                  if (!(_call.isVideo && _remoteUid != null)) ...[
                    Avatar(
                        url: other?.photoUrl,
                        name: other?.fullName ?? '?',
                        radius: 60),
                    const SizedBox(height: 16),
                  ],
                  Text(other?.fullName ?? '',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 26,
                          fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Text(
                    ringing
                        ? (_call.isCaller ? 'Ringing…' : 'Connecting…')
                        : _fmt(_elapsed),
                    style: const TextStyle(color: Colors.white70, fontSize: 18),
                  ),
                  if (_call.isCaller && _call.price > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        ringing
                            ? '${_call.price} coins if answered · talk as long as you like'
                            : '${_call.price} coins paid · unlimited time',
                        style: const TextStyle(color: kCoin),
                      ),
                    ),
                  if (_call.devMode || kIsWeb && !_call.devMode)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        _call.devMode
                            ? 'Test mode: no real audio/video'
                            : 'Calls work in the Android and iOS app',
                        style: const TextStyle(color: Colors.white38),
                      ),
                    ),
                  const Spacer(),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _roundButton(
                          _muted ? Icons.mic_off : Icons.mic, Colors.white24,
                          () {
                        setState(() => _muted = !_muted);
                        _engine?.muteLocalAudioStream(_muted);
                      }),
                      _roundButton(Icons.call_end, Colors.red, () => _hangUp(),
                          size: 72),
                      if (_call.isVideo)
                        _roundButton(
                            _cameraOff ? Icons.videocam_off : Icons.videocam,
                            Colors.white24, () {
                          setState(() => _cameraOff = !_cameraOff);
                          _engine?.muteLocalVideoStream(_cameraOff);
                        })
                      else
                        _roundButton(Icons.volume_up, Colors.white24,
                            () => _engine?.setEnableSpeakerphone(true)),
                    ],
                  ),
                  const SizedBox(height: 40),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _roundButton(IconData icon, Color bg, VoidCallback onTap,
          {double size = 60}) =>
      SizedBox(
        width: size,
        height: size,
        child: Material(
          color: bg,
          shape: const CircleBorder(),
          child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: Icon(icon, color: Colors.white, size: size * 0.45)),
        ),
      );
}
