import 'package:flutter/material.dart';

/// A photo that fills its box without looking blurry.
///
/// Filling a tall card with a small or wide (landscape) photo zooms it a lot,
/// which looks soft on sharp phone screens. When the photo would be enlarged
/// too much, it is shown whole and sharp at the top, on a plain background.
class SmartPhoto extends StatefulWidget {
  final String url;
  final Alignment alignment;
  const SmartPhoto(this.url, {super.key, this.alignment = Alignment.center});

  @override
  State<SmartPhoto> createState() => _SmartPhotoState();
}

class _SmartPhotoState extends State<SmartPhoto> {
  Size? _size; // the photo's own size in pixels
  ImageStream? _stream;
  late final ImageStreamListener _listener =
      ImageStreamListener((info, _) {
    if (mounted) {
      setState(() => _size = Size(info.image.width.toDouble(), info.image.height.toDouble()));
    }
  }, onError: (_, __) {});

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(SmartPhoto old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) {
      _size = null;
      _resolve();
    }
  }

  void _resolve() {
    _stream?.removeListener(_listener);
    _stream = NetworkImage(widget.url).resolve(createLocalImageConfiguration(context));
    _stream!.addListener(_listener);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = NetworkImage(widget.url);
    return LayoutBuilder(builder: (context, box) {
      final dpr = MediaQuery.of(context).devicePixelRatio;
      final s = _size;
      var zoom = 1.0; // how much "cover" would enlarge the photo on screen
      if (s != null && box.hasBoundedWidth && box.hasBoundedHeight && s.width > 0 && s.height > 0) {
        final cover = (box.maxWidth / s.width) > (box.maxHeight / s.height)
            ? box.maxWidth / s.width
            : box.maxHeight / s.height;
        zoom = cover * dpr;
      }
      // a wide photo in a tall box would lose most of the picture (and faces) to cropping
      final cropped = s != null && (s.width / s.height) > 1.6 * (box.maxWidth / box.maxHeight);
      if (s == null || (zoom <= 1.4 && !cropped)) {
        return Image(image: image, fit: BoxFit.cover, alignment: widget.alignment, filterQuality: FilterQuality.high, gaplessPlayback: true);
      }
      // No blur anywhere: the whole photo, sharp, at the top, on a plain deep-rose background
      return DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF4A1426), Color(0xFF2A0A16)],
          ),
        ),
        child: Image(image: image, fit: BoxFit.contain, alignment: Alignment.topCenter, filterQuality: FilterQuality.high, gaplessPlayback: true),
      );
    });
  }
}
