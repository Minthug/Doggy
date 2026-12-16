import 'dart:ui' as ui;
import 'package:flutter/material.dart';

String pixelFxSeasonAsset(int month) {
  final season = month == 12 || month <= 2
      ? 'winter'
      : month <= 5
      ? 'spring'
      : month <= 8
      ? 'summer'
      : 'autumn';
  return 'assets/effects/pixelfx/$season.png';
}

class PixelFxSeasonEffect extends StatefulWidget {
  final int month;
  final double progress;
  const PixelFxSeasonEffect({
    super.key,
    required this.month,
    required this.progress,
  });

  @override
  State<PixelFxSeasonEffect> createState() => _PixelFxSeasonEffectState();
}

class _PixelFxSeasonEffectState extends State<PixelFxSeasonEffect> {
  ImageStream? _stream;
  ImageInfo? _image;
  late final _listener = ImageStreamListener(_handleImage);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(PixelFxSeasonEffect oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (pixelFxSeasonAsset(oldWidget.month) !=
        pixelFxSeasonAsset(widget.month)) {
      _resolve();
    }
  }

  void _resolve() {
    final stream = AssetImage(
      pixelFxSeasonAsset(widget.month),
    ).resolve(createLocalImageConfiguration(context));
    if (_stream?.key == stream.key) return;
    _stream?.removeListener(_listener);
    _image?.dispose();
    _image = null;
    _stream = stream;
    stream.addListener(_listener);
  }

  void _handleImage(ImageInfo image, bool synchronous) {
    assert(
      image.image.width == 784 && image.image.height == 784,
      'Regenerate PixelFX sheets with tool/generate_medal_pixelfx.mjs',
    );
    _image?.dispose();
    _image = image;
    if (!synchronous) setState(() {});
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _image == null
        ? null
        : _PixelFxFramePainter(_image!.image, widget.progress),
  );
}

class _PixelFxFramePainter extends CustomPainter {
  final ui.Image sheet;
  final double progress;
  const _PixelFxFramePainter(this.sheet, this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    // PixelFX export: 48 frames at 24 fps, 112px per frame, seven columns.
    final frame = (progress * 48).floor().clamp(0, 47);
    final source = Rect.fromLTWH(
      (frame % 7) * 112.0,
      (frame ~/ 7) * 112.0,
      112,
      112,
    );
    final opacity =
        (progress / 0.1).clamp(0.0, 1.0) *
        ((1 - progress) / 0.2).clamp(0.0, 1.0);
    canvas.drawImageRect(
      sheet,
      source,
      Offset.zero & size,
      Paint()
        ..filterQuality = FilterQuality.none
        ..isAntiAlias = false
        ..color = Colors.white.withValues(alpha: opacity),
    );
  }

  @override
  bool shouldRepaint(_PixelFxFramePainter oldDelegate) =>
      oldDelegate.sheet != sheet || oldDelegate.progress != progress;
}
