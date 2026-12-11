import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../session.dart';
import '../theme.dart';
import '../widgets/avatar.dart';
import '../widgets/fx.dart';
import '../widgets/photo_source.dart';

/// Profile picture plus up to 6 gallery photos that other members see on the
/// swipe cards and the profile page.
class MyPhotosScreen extends StatefulWidget {
  /// Shown as a required sign-up step: no back button, a Continue button once a picture is added.
  final bool signUp;
  const MyPhotosScreen({super.key, this.signUp = false});

  @override
  State<MyPhotosScreen> createState() => _MyPhotosScreenState();
}

class _MyPhotosScreenState extends State<MyPhotosScreen> {
  static const maxPhotos = 6;
  bool _busy = false;

  Future<void> _run(Future<void> Function() job, String done) async {
    setState(() => _busy = true);
    try {
      await job();
      if (mounted) showInfo(context, done);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _changeProfilePicture() async {
    final file = await pickPhoto(context, title: 'Profile picture');
    if (file == null || !mounted) return;
    final s = context.read<Session>();
    await _run(() async => s.setMe(await s.api.uploadPhoto(await file.readAsBytes(), file.name)), 'Profile picture updated');
  }

  Future<void> _addPhoto() async {
    final file = await pickPhoto(context, faces: FaceRule.any);
    if (file == null || !mounted) return;
    final s = context.read<Session>();
    await _run(() async => s.setMe(await s.api.addPhoto(await file.readAsBytes(), file.name)), 'Photo added');
  }

  Future<void> _photoMenu(String url, bool isMain) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Image.network(url, height: 220, fit: BoxFit.cover),
          ),
          const SizedBox(height: 8),
          if (!isMain)
            ListTile(
              leading: const Icon(Icons.account_circle_rounded, color: kRose),
              title: const Text('Make profile picture'),
              onTap: () => Navigator.pop(ctx, 'main'),
            ),
          ListTile(
            leading: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
            title: const Text('Delete photo'),
            onTap: () => Navigator.pop(ctx, 'delete'),
          ),
        ]),
      ),
    );
    if (action == null || !mounted) return;
    final s = context.read<Session>();
    if (action == 'main') {
      await _run(() async => s.setMe(await s.api.setMainPhoto(url)), 'Profile picture updated');
    } else if (action == 'delete') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Delete this photo?'),
          content: const Text('Other members will no longer see it.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
          ],
        ),
      );
      if (ok == true) await _run(() async => s.setMe(await s.api.deletePhoto(url)), 'Photo deleted');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<Session>().me?.profile;
    final photos = p?.photos ?? const <String>[];
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.signUp ? 'Add your photos' : 'My photos'),
        automaticallyImplyLeading: !widget.signUp,
        actions: [
          if (widget.signUp)
            IconButton(
              icon: const Icon(Icons.logout),
              tooltip: 'Log out',
              onPressed: () => context.read<Session>().logout(),
            ),
        ],
      ),
      bottomNavigationBar: !widget.signUp
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: FilledButton(
                  // The app moves on by itself once a profile picture exists.
                  onPressed: _busy ? null : _changeProfilePicture,
                  child: Text(p?.photoUrl == null ? 'Add profile picture to continue' : 'Continue'),
                ),
              ),
            ),
      body: p == null
          ? const Center(child: Text('Create your profile first'))
          : Stack(children: [
              ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  if (widget.signUp) ...[
                    const Text('One last step 📸', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text('Add a profile picture so people can see you. You can add more photos now or later.',
                        style: TextStyle(color: Colors.grey.shade700)),
                    const SizedBox(height: 16),
                  ],
                  // Profile picture
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(gradient: kRomanceGradient, borderRadius: BorderRadius.circular(28)),
                    child: Row(children: [
                      GestureDetector(
                        onTap: _busy ? null : _changeProfilePicture,
                        child: Stack(children: [
                          Container(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white,
                              border: Border.all(color: Colors.white, width: 3),
                            ),
                            child: Avatar(url: p.photoUrl, name: p.fullName, radius: 46),
                          ),
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                              child: const Icon(Icons.photo_camera_rounded, size: 18, color: kRose),
                            ),
                          ),
                        ]),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          const Text('Profile picture',
                              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 4),
                          const Text('This is the first photo people see. A clear, smiling face works best.',
                              style: TextStyle(color: Colors.white, fontSize: 13)),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: const BorderSide(color: Colors.white),
                            ),
                            onPressed: _busy ? null : _changeProfilePicture,
                            icon: const Icon(Icons.edit_rounded, size: 18),
                            label: Text(p.photoUrl == null ? 'Add picture' : 'Change'),
                          ),
                        ]),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: SwitchListTile(
                      secondary: Icon(p.photosPrivate ? Icons.lock_rounded : Icons.lock_open_rounded, color: kRose),
                      title: const Text('Blur my photos until we match', style: TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: const Text("People you haven't matched with see only a blurred picture."),
                      value: p.photosPrivate,
                      onChanged: _busy
                          ? null
                          : (v) {
                              final s = context.read<Session>();
                              _run(() async => s.setMe(await s.api.setPhotoPrivacy(v)),
                                  v ? 'Your photos are now private 🔒' : 'Your photos are visible to everyone');
                            },
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(children: [
                    const Text('My photos', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const Spacer(),
                    Text('${photos.length}/$maxPhotos', style: const TextStyle(color: Colors.black54)),
                  ]),
                  const SizedBox(height: 4),
                  Text('Show your hobbies, travels and smile. People you match with see these on your card.',
                      style: TextStyle(color: Colors.grey.shade700, fontSize: 13)),
                  const SizedBox(height: 14),
                  GridView.count(
                    crossAxisCount: 3,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 0.78,
                    children: [
                      for (final url in photos) _photoTile(url, url == p.photoUrl),
                      if (photos.length < maxPhotos) _addTile(),
                      for (var i = photos.length + 1; i < maxPhotos; i++) _emptyTile(),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(children: [
                    const Icon(Icons.touch_app_rounded, size: 18, color: Colors.black45),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text('Tap a photo to make it your profile picture or delete it.',
                          style: TextStyle(color: Colors.grey.shade700, fontSize: 13)),
                    ),
                  ]),
                ],
              ),
              if (_busy)
                Positioned.fill(
                  child: ColoredBox(
                    color: Colors.white.withValues(alpha: 0.6),
                    child: const Center(child: PulsingHeart(size: 48)),
                  ),
                ),
            ]),
    );
  }

  Widget _photoTile(String url, bool isMain) => GestureDetector(
        onTap: _busy ? null : () => _photoMenu(url, isMain),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Stack(fit: StackFit.expand, children: [
            Image.network(url, fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const ColoredBox(color: kBlush, child: Icon(Icons.broken_image_outlined))),
            if (isMain)
              Positioned(
                left: 6,
                top: 6,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: kRose, borderRadius: BorderRadius.circular(10)),
                  child: const Text('Profile', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                ),
              ),
          ]),
        ),
      );

  Widget _addTile() => GestureDetector(
        onTap: _busy ? null : _addPhoto,
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [kRose.withValues(alpha: 0.12), kCoral.withValues(alpha: 0.16)]),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: kRose.withValues(alpha: 0.4), width: 1.5),
          ),
          child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.add_a_photo_rounded, color: kRose, size: 30),
            SizedBox(height: 6),
            Text('Add photo', style: TextStyle(color: kRose, fontWeight: FontWeight.bold, fontSize: 13)),
          ]),
        ),
      );

  Widget _emptyTile() => Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.black12),
        ),
        child: const Icon(Icons.image_outlined, color: Colors.black12, size: 30),
      );
}
