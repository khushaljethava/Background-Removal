import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import '../services/image_processing_service.dart' show ExportPreset;
import 'backgrounds.dart';
import 'edit_state.dart';

/// Decoded images a composition needs.
class CompositionImages {
  final ui.Image cutout;
  final ui.Image? original; // for the blur background (downscaled)
  final ui.Image? backgroundPhoto;

  const CompositionImages(this.cutout, {this.original, this.backgroundPhoto});

  Size get cutoutSize =>
      Size(cutout.width.toDouble(), cutout.height.toDouble());
}

/// Draws background → shadow → outline → subject. Used for the editor
/// preview and for every export, so the saved file matches the screen.
///
/// Effect sizes are fractions of the canvas width, never fixed pixels, so a
/// 360 px preview and a 4000 px export look the same.
class CompositionPainter extends CustomPainter {
  final EditState state;
  final CompositionImages images;
  final ExportPreset? preset;

  /// Visible part of the cut-out in pixels; presets fit this box.
  final Rect? subjectBounds;

  const CompositionPainter(this.state, this.images,
      {this.preset, this.subjectBounds});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    _paintBackground(canvas, rect);

    final (src, dst) = _subjectRects(size);
    final s = state.subject;
    final unit = size.width;
    canvas.save();
    canvas.translate(
        size.width / 2 + s.dx * size.width, size.height / 2 + s.dy * size.height);
    canvas.scale(s.scale);
    canvas.translate(-size.width / 2, -size.height / 2);

    if (s.shadow) {
      canvas.drawImageRect(
        images.cutout,
        src,
        dst.shift(Offset(0.015 * unit, 0.02 * unit)),
        Paint()
          ..colorFilter =
              const ColorFilter.mode(Color(0x8A000000), BlendMode.srcIn)
          ..imageFilter =
              ui.ImageFilter.blur(sigmaX: 0.02 * unit, sigmaY: 0.02 * unit),
      );
    }
    if (s.outline) {
      // ponytail: 12 offset copies ≈ dilation; real morphology if thick
      // outlines are ever needed.
      final r = 0.008 * unit;
      final paint = Paint()
        ..colorFilter =
            ColorFilter.mode(Color(outlineColorFor(state)), BlendMode.srcIn);
      for (var i = 0; i < 12; i++) {
        canvas.drawImageRect(images.cutout, src,
            dst.shift(Offset.fromDirection(i * math.pi / 6, r)), paint);
      }
    }
    canvas.drawImageRect(
        images.cutout, src, dst, Paint()..filterQuality = FilterQuality.high);
    canvas.restore();
  }

  /// Source rect in the cut-out and where it lands on the canvas.
  (Rect, Rect) _subjectRects(Size size) {
    final full = Offset.zero & images.cutoutSize;
    final p = preset;
    if (p == null) return (full, Offset.zero & size);
    final b = (subjectBounds == null || subjectBounds!.isEmpty)
        ? full
        : subjectBounds!;
    final boxW = size.width * (1 - 2 * p.padding);
    final boxH = size.height * (1 - (p.bottomAlign ? 1 : 2) * p.padding);
    final k = math.min(boxW / b.width, boxH / b.height);
    final sw = b.width * k, sh = b.height * k;
    final x = (size.width - sw) / 2;
    final y = p.bottomAlign ? size.height - sh : (size.height - sh) / 2;
    return (b, Rect.fromLTWH(x, y, sw, sh));
  }

  void _paintBackground(Canvas canvas, Rect rect) {
    final bg = state.background;
    switch (bg.kind) {
      case BackgroundKind.none:
        if (preset?.whiteBackground ?? false) {
          canvas.drawRect(rect, Paint()..color = const Color(0xFFFFFFFF));
        }
      case BackgroundKind.color:
        canvas.drawRect(rect, Paint()..color = Color(bg.color));
      case BackgroundKind.gradient:
        final g = kBackgroundGradients[
                bg.gradientIndex.clamp(0, kBackgroundGradients.length - 1)]
            .$2;
        canvas.drawRect(rect, Paint()..shader = g.createShader(rect));
      case BackgroundKind.blur:
        _cover(canvas, rect, images.original,
            blurSigma: 0.04 * rect.width);
      case BackgroundKind.photo:
        _cover(canvas, rect, images.backgroundPhoto);
    }
  }

  /// Draws [image] cropped to fill [rect]; grey when missing.
  void _cover(Canvas canvas, Rect rect, ui.Image? image, {double? blurSigma}) {
    if (image == null) {
      canvas.drawRect(rect, Paint()..color = const Color(0xFF9E9E9E));
      return;
    }
    final iw = image.width.toDouble(), ih = image.height.toDouble();
    final k = math.max(rect.width / iw, rect.height / ih);
    final sw = rect.width / k, sh = rect.height / k;
    final src = Rect.fromLTWH((iw - sw) / 2, (ih - sh) / 2, sw, sh);
    final paint = Paint()..filterQuality = FilterQuality.medium;
    if (blurSigma != null) {
      paint.imageFilter = ui.ImageFilter.blur(
          sigmaX: blurSigma, sigmaY: blurSigma, tileMode: TileMode.clamp);
    }
    canvas.save();
    canvas.clipRect(rect);
    canvas.drawImageRect(image, src, rect, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(CompositionPainter old) =>
      old.state != state ||
      old.images != images ||
      old.preset != preset ||
      old.subjectBounds != subjectBounds;
}
