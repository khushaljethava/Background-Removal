import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset;
import 'package:image/image.dart' as img;

/// What to erase, one byte per pixel: 0 = erase (hole), 255 = keep —
/// the MI-GAN pipeline's convention.
class EraserMask {
  EraserMask(this.width, this.height)
      : bytes = Uint8List(width * height)..fillRange(0, width * height, 255);

  final int width, height;
  final Uint8List bytes;

  bool get isEmpty => !bytes.contains(0);

  void clear() => bytes.fillRange(0, bytes.length, 255);

  /// Paints discs of [radius] along [points] (image pixels), joined so fast
  /// strokes have no gaps. Anything outside the image is ignored.
  void addStroke(List<Offset> points, double radius) {
    if (points.isEmpty) return;
    final step = math.max(1.0, radius / 2);
    _disc(points.first, radius);
    for (var i = 1; i < points.length; i++) {
      final a = points[i - 1], b = points[i];
      final n = ((b - a).distance / step).ceil();
      for (var k = 1; k <= n; k++) {
        _disc(Offset.lerp(a, b, k / n)!, radius);
      }
    }
  }

  void _disc(Offset c, double r) {
    final r2 = r * r;
    final x0 = math.max(0, (c.dx - r).floor());
    final x1 = math.min(width - 1, (c.dx + r).ceil());
    final y0 = math.max(0, (c.dy - r).floor());
    final y1 = math.min(height - 1, (c.dy + r).ceil());
    for (var y = y0; y <= y1; y++) {
      final dy = y - c.dy;
      for (var x = x0; x <= x1; x++) {
        final dx = x - c.dx;
        if (dx * dx + dy * dy <= r2) bytes[y * width + x] = 0;
      }
    }
  }

  /// Copy with every hole grown by [px] (box dilation, done as two passes).
  Uint8List dilated(int px) {
    final w = width, h = height;
    final tmp = Uint8List(w * h);
    final out = Uint8List(w * h);
    // Horizontal pass: a pixel is a hole if any hole lies within px.
    for (var y = 0; y < h; y++) {
      var lastHole = -1 << 30;
      for (var x = 0; x < w; x++) {
        if (bytes[y * w + x] == 0) lastHole = x;
        tmp[y * w + x] = x - lastHole <= px ? 0 : 255;
      }
      lastHole = 1 << 30;
      for (var x = w - 1; x >= 0; x--) {
        if (bytes[y * w + x] == 0) lastHole = x;
        if (lastHole - x <= px) tmp[y * w + x] = 0;
      }
    }
    // Vertical pass on the horizontal result.
    for (var x = 0; x < w; x++) {
      var lastHole = -1 << 30;
      for (var y = 0; y < h; y++) {
        if (tmp[y * w + x] == 0) lastHole = y;
        out[y * w + x] = y - lastHole <= px ? 0 : 255;
      }
      lastHole = 1 << 30;
      for (var y = h - 1; y >= 0; y--) {
        if (tmp[y * w + x] == 0) lastHole = y;
        if (lastHole - y <= px) out[y * w + x] = 0;
      }
    }
    return out;
  }
}

/// Hole growth before inpainting, so object edges don't leave a halo.
int holeDilation(int w, int h) =>
    math.max(2, (0.01 * math.min(w, h)).round());

/// RGB image → planar bytes [R..., G..., B...] (CHW), as the model wants.
Uint8List rgbToChw(img.Image im) {
  final n = im.width * im.height;
  final out = Uint8List(3 * n);
  var i = 0;
  for (final p in im) {
    out[i] = p.r.toInt();
    out[n + i] = p.g.toInt();
    out[2 * n + i] = p.b.toInt();
    i++;
  }
  return out;
}

/// Planar CHW bytes → RGB image.
img.Image chwToImage(Uint8List chw, int w, int h) {
  final n = w * h;
  final im = img.Image(width: w, height: h);
  for (var i = 0; i < n; i++) {
    im.setPixelRgb(i % w, i ~/ w, chw[i], chw[n + i], chw[2 * n + i]);
  }
  return im;
}
