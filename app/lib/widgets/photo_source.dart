import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';

import '../theme.dart';

/// What a photo must show. Profile pictures and selfies: exactly one clear face.
/// Gallery photos: at least one person (no memes, scenery or objects).
enum FaceRule { single, any, none }

/// Asks "Take a photo" or "Choose from gallery" and returns the picked picture
/// (resized so uploads stay small), or null if the member cancels or the
/// photo doesn't show a clear face. The server also refuses blurry or tiny photos.
Future<XFile?> pickPhoto(BuildContext context, {String title = 'Add a photo', FaceRule faces = FaceRule.single}) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: _SourceTile(icon: Icons.photo_camera_rounded, label: 'Camera', onTap: () => Navigator.pop(ctx, ImageSource.camera))),
            const SizedBox(width: 12),
            Expanded(child: _SourceTile(icon: Icons.photo_library_rounded, label: 'Gallery', onTap: () => Navigator.pop(ctx, ImageSource.gallery))),
          ]),
        ]),
      ),
    ),
  );
  if (source == null) return null;
  if (source == ImageSource.camera && !kIsWeb) {
    final status = await Permission.camera.request();
    if (!status.isGranted) {
      if (context.mounted) {
        showError(context, status.isPermanentlyDenied
            ? 'Camera is blocked. Allow it in Settings → Apps → Two Hearts → Permissions.'
            : 'Allow the camera to take a photo');
      }
      if (status.isPermanentlyDenied) await openAppSettings();
      return null;
    }
  }
  XFile? file;
  try {
    file = await ImagePicker().pickImage(source: source, maxWidth: 1280, maxHeight: 1600, imageQuality: 88);
  } catch (e) {
    if (context.mounted) showError(context, 'Could not open the ${source == ImageSource.camera ? 'camera' : 'gallery'}');
    return null;
  }
  if (file == null || !context.mounted) return null;
  final problem = await checkFaces(file, faces);
  if (problem != null) {
    if (context.mounted) await showPhotoProblem(context, problem);
    return null;
  }
  return file;
}

/// Looks for faces on the phone (Google ML Kit, works offline). Returns a
/// friendly problem message, or null when the photo is fine.
Future<String?> checkFaces(XFile file, FaceRule rule) async {
  if (rule == FaceRule.none || kIsWeb) return null;
  final detector = FaceDetector(
    options: FaceDetectorOptions(performanceMode: FaceDetectorMode.accurate, minFaceSize: 0.08),
  );
  try {
    final faces = await detector.processImage(InputImage.fromFilePath(file.path));
    final decoded = await decodeImageFromList(await file.readAsBytes());
    final width = decoded.width.toDouble();
    // Ignore tiny faces far in the background
    final big = faces.where((f) => f.boundingBox.width >= width * 0.12).toList();
    if (big.isEmpty) {
      return rule == FaceRule.single
          ? "We couldn't see your face. Please use a clear photo of yourself, facing the camera."
          : "We couldn't see a person in this photo. Please add photos of yourself (no memes, scenery or objects).";
    }
    if (rule == FaceRule.single) {
      if (big.length > 1) return 'This photo has more than one person. Your profile picture should show only you.';
      if (big.first.boundingBox.width < width * 0.2) {
        return 'Your face is too small in this photo. Please use a closer photo where your face is clearly visible.';
      }
    }
    return null;
  } catch (_) {
    return null; // if detection itself fails, let the server checks decide
  } finally {
    detector.close();
  }
}

Future<void> showPhotoProblem(BuildContext context, String problem) => showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.face_retouching_off_rounded, color: kRose, size: 40),
        title: const Text('Please choose another photo'),
        content: Text(problem),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
      ),
    );

class _SourceTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _SourceTile({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          padding: const EdgeInsets.symmetric(vertical: 20),
          decoration: BoxDecoration(color: kRose.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(20)),
          child: Column(children: [
            Icon(icon, color: kRose, size: 34),
            const SizedBox(height: 8),
            Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
          ]),
        ),
      );
}
