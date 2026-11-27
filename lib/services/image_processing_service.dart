import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Rect;
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import '../core/constants/app_constants.dart';
import 'onnx_inference_service.dart';

/// Thrown when the model finds (almost) no foreground in the photo.
class NoSubjectException implements Exception {
  @override
  String toString() => 'NoSubjectException';
}

/// Pipeline steps reported by [ImageProcessingService.removeBackground].
enum PipelineStep { loadModel, preprocess, inference, postprocess }

/// Image preprocessing (before inference), postprocessing (mask → transparent
/// PNG) and background compositing. Heavy work runs in isolates via [compute].
class ImageProcessingService {
  /// ormbg expects a 1024×1024 input.
  static const int modelInputSize = 1024;

  /// Full pipeline: load → preprocess → infer → postprocess.
  /// Returns a transparent PNG. [onStep] fires before each stage (for UI).
  static Future<Uint8List> removeBackground(
    File file, {
    int maxDimension = AppConstants.maxOutputDimension,
    void Function(PipelineStep step)? onStep,
  }) async {
    final onnx = OnnxInferenceService();
    onStep?.call(PipelineStep.loadModel);
    await onnx.initSession();

    onStep?.call(PipelineStep.preprocess);
    final original = await loadImage(file, maxDimension: maxDimension);
    final input = await preprocessImage(original);

    onStep?.call(PipelineStep.inference);
    final mask = normalizeMask(await onnx.runInference(input));
    if (foregroundFraction(mask) < minForegroundFraction) {
      throw NoSubjectException();
    }

    onStep?.call(PipelineStep.postprocess);
    return postprocessMask(
      originalImage: original,
      maskData: mask,
      edgeFeatherRadius: AppConstants.edgeFeatherRadius,
    );
  }

  /// Below this share of foreground pixels the photo has no clear subject.
  static const double minForegroundFraction = 0.005;

  /// Model output → alpha in [0,1]. Values already in range are kept as-is
  /// (no min-max stretching, which turned noise into blotches); logits get a
  /// sigmoid first.
  static Float32List normalizeMask(Float32List raw) {
    var inRange = true;
    for (final v in raw) {
      if (v < 0 || v > 1) {
        inRange = false;
        break;
      }
    }
    final out = Float32List(raw.length);
    for (var i = 0; i < raw.length; i++) {
      final v = inRange ? raw[i] : 1 / (1 + math.exp(-raw[i]));
      out[i] = v.clamp(0.0, 1.0);
    }
    return out;
  }

  /// Share of mask values at or above [threshold].
  static double foregroundFraction(Float32List mask, {double threshold = 0.5}) {
    if (mask.isEmpty) return 0;
    var count = 0;
    for (final v in mask) {
      if (v >= threshold) count++;
    }
    return count / mask.length;
  }

  /// Pixel bounds of the visible (alpha > 8) part of a PNG.
  static Future<Rect> subjectBounds(Uint8List png) =>
      compute(_subjectBoundsIsolate, png);

  static Rect _subjectBoundsIsolate(Uint8List png) {
    final im = img.decodePng(png);
    if (im == null) throw Exception('Failed to decode result');
    var minX = im.width, minY = im.height, maxX = -1, maxY = -1;
    for (final p in im) {
      if (p.a > 8) {
        if (p.x < minX) minX = p.x;
        if (p.x > maxX) maxX = p.x;
        if (p.y < minY) minY = p.y;
        if (p.y > maxY) maxY = p.y;
      }
    }
    if (maxX < 0) return Rect.zero;
    return Rect.fromLTRB(minX.toDouble(), minY.toDouble(), maxX + 1.0, maxY + 1.0);
  }

  /// Decodes [file] upright (EXIF baked); [maxDimension] caps the longest side.
  static Future<img.Image> loadImage(File file, {int? maxDimension}) async {
    final bytes = await file.readAsBytes();
    return compute(
        _decodeAndOptionallyResize, _DecodeParams(bytes, maxDimension));
  }

  static img.Image _decodeAndOptionallyResize(_DecodeParams params) {
    final raw = img.decodeImage(params.bytes);
    if (raw == null) throw Exception('Failed to decode image');
    final decoded = img.bakeOrientation(raw);
    final m = params.maxDimension;
    if (m == null) return decoded;
    final w = decoded.width;
    final h = decoded.height;
    if (w <= m && h <= m) return decoded;
    return w >= h
        ? img.copyResize(decoded,
            width: m,
            height: (h * m / w).round(),
            interpolation: img.Interpolation.linear)
        : img.copyResize(decoded,
            width: (w * m / h).round(),
            height: m,
            interpolation: img.Interpolation.linear);
  }

  /// Preprocesses for ormbg, matching its reference inference script:
  /// bilinear resize to 1024×1024 (aspect not preserved), scale to [0,1]
  /// (no mean/std normalization), CHW float32 [1, 3, 1024, 1024].
  static Future<Float32List> preprocessImage(img.Image image) =>
      compute(_preprocessInIsolate, image);

  static Float32List _preprocessInIsolate(img.Image image) {
    final resized = img.copyResize(
      image,
      width: modelInputSize,
      height: modelInputSize,
      interpolation: img.Interpolation.linear,
    );

    const pixelCount = modelInputSize * modelInputSize;
    final tensor = Float32List(3 * pixelCount);
    for (int y = 0; y < modelInputSize; y++) {
      for (int x = 0; x < modelInputSize; x++) {
        final p = resized.getPixel(x, y);
        final idx = y * modelInputSize + x;
        tensor[idx] = p.r / 255.0;
        tensor[pixelCount + idx] = p.g / 255.0;
        tensor[2 * pixelCount + idx] = p.b / 255.0;
      }
    }
    return tensor;
  }

  /// Min-max normalizes the 1024² mask, optionally feathers it, bilinearly
  /// upsamples it to the original size and applies it as alpha → PNG bytes.
  static Future<Uint8List> postprocessMask({
    required img.Image originalImage,
    required Float32List maskData,
    int edgeFeatherRadius = 0,
  }) =>
      compute(
        _postprocessInIsolate,
        _PostprocessParams(originalImage, maskData, edgeFeatherRadius),
      );

  static Uint8List _postprocessInIsolate(_PostprocessParams params) {
    final original = params.image;
    final mask = params.maskData;
    const size = modelInputSize;
    final origW = original.width;
    final origH = original.height;

    final m = normalizeMask(mask);

    if (params.edgeFeatherRadius > 0) {
      _featherMask(m, size, params.edgeFeatherRadius);
    }

    // Precompute bilinear sample columns (pixel-center aligned).
    final x0s = Int32List(origW);
    final x1s = Int32List(origW);
    final wxs = Float32List(origW);
    for (int x = 0; x < origW; x++) {
      final fx = ((x + 0.5) * size / origW - 0.5).clamp(0.0, size - 1.0);
      x0s[x] = fx.floor();
      x1s[x] = (x0s[x] + 1).clamp(0, size - 1);
      wxs[x] = fx - x0s[x];
    }

    final result = img.Image(width: origW, height: origH, numChannels: 4);
    for (int y = 0; y < origH; y++) {
      final fy = ((y + 0.5) * size / origH - 0.5).clamp(0.0, size - 1.0);
      final y0 = fy.floor();
      final row0 = y0 * size;
      final row1 = (y0 + 1).clamp(0, size - 1) * size;
      final wy = fy - y0;
      for (int x = 0; x < origW; x++) {
        final wx = wxs[x];
        final top = m[row0 + x0s[x]] * (1 - wx) + m[row0 + x1s[x]] * wx;
        final bottom = m[row1 + x0s[x]] * (1 - wx) + m[row1 + x1s[x]] * wx;
        final alpha = top * (1 - wy) + bottom * wy;
        final p = original.getPixel(x, y);
        result.setPixelRgba(x, y, p.r.toInt(), p.g.toInt(), p.b.toInt(),
            (alpha * 255).round().clamp(0, 255));
      }
    }
    return Uint8List.fromList(img.encodePng(result));
  }

  // ponytail: naive 3×3 box blur, O(radius·N); separable blur if radius grows.
  static void _featherMask(Float32List mask, int size, int radius) {
    final tmp = Float32List(mask.length);
    for (int r = 0; r < radius; r++) {
      for (int y = 0; y < size; y++) {
        for (int x = 0; x < size; x++) {
          double sum = 0;
          for (int dy = -1; dy <= 1; dy++) {
            final ny = (y + dy).clamp(0, size - 1);
            for (int dx = -1; dx <= 1; dx++) {
              sum += mask[ny * size + (x + dx).clamp(0, size - 1)];
            }
          }
          tmp[y * size + x] = sum / 9;
        }
      }
      mask.setRange(0, mask.length, tmp);
    }
  }

  /// Straight-alpha RGBA (e.g. a rendered preview) → JPEG flattened on white.
  static Future<Uint8List> rgbaToJpeg(Uint8List rgba, int width, int height,
          {int quality = 95}) =>
      compute(_rgbaToJpegIsolate, (rgba, width, height, quality));

  static Uint8List _rgbaToJpegIsolate((Uint8List, int, int, int) a) {
    final (rgba, w, h, quality) = a;
    final src = img.Image.fromBytes(
        width: w, height: h, bytes: rgba.buffer, numChannels: 4);
    final out = img.compositeImage(
        img.fill(img.Image(width: w, height: h),
            color: img.ColorRgb8(255, 255, 255)),
        src);
    return Uint8List.fromList(img.encodeJpg(out, quality: quality));
  }

  /// Straight-alpha RGBA → PNG.
  static Future<Uint8List> rgbaToPng(Uint8List rgba, int width, int height) =>
      compute(_rgbaToPngIsolate, (rgba, width, height));

  static Uint8List _rgbaToPngIsolate((Uint8List, int, int) a) {
    final (rgba, w, h) = a;
    return Uint8List.fromList(img.encodePng(img.Image.fromBytes(
        width: w, height: h, bytes: rgba.buffer, numChannels: 4)));
  }

  /// Places the trimmed subject on a fixed-size canvas (passport, square…).
  /// Returns JPEG when [ExportPreset.whiteBackground], else transparent PNG.
  static Future<Uint8List> fitToCanvas(Uint8List fgPng, ExportPreset preset) =>
      compute(_fitToCanvasIsolate, (fgPng, preset));

  static Uint8List _fitToCanvasIsolate((Uint8List, ExportPreset) a) {
    final (png, p) = a;
    final decoded = img.decodePng(png);
    if (decoded == null) throw Exception('Failed to decode result');
    final subject = img.trim(decoded, mode: img.TrimMode.transparent);

    final boxW = p.width * (1 - 2 * p.padding);
    final boxH = p.height * (1 - (p.bottomAlign ? 1 : 2) * p.padding);
    final scale = (boxW / subject.width) < (boxH / subject.height)
        ? boxW / subject.width
        : boxH / subject.height;
    final sw = (subject.width * scale).round().clamp(1, p.width);
    final sh = (subject.height * scale).round().clamp(1, p.height);
    final scaled = img.copyResize(subject,
        width: sw, height: sh, interpolation: img.Interpolation.cubic);

    final canvas = img.Image(width: p.width, height: p.height, numChannels: 4);
    if (p.whiteBackground) {
      img.fill(canvas, color: img.ColorRgba8(255, 255, 255, 255));
    }
    img.compositeImage(canvas, scaled,
        dstX: (p.width - sw) ~/ 2,
        dstY: p.bottomAlign ? p.height - sh : (p.height - sh) ~/ 2);
    return Uint8List.fromList(p.whiteBackground
        ? img.encodeJpg(canvas, quality: 95)
        : img.encodePng(canvas));
  }

  /// Softens edges: box-blurs only the alpha channel (2 passes ≈ gaussian).
  /// [alpha] is one byte per pixel, row-major, [width]×[height].
  static Future<Uint8List> blurAlpha(
          Uint8List alpha, int width, int height, int radius) =>
      compute(_blurAlphaIsolate, (alpha, width, height, radius));

  static Uint8List _blurAlphaIsolate((Uint8List, int, int, int) a) {
    final (src, w, h, r) = a;
    if (r <= 0) return src;
    var cur = Uint8List.fromList(src);
    final tmp = Uint8List(src.length);
    // Running-sum box blur: horizontal then vertical, twice.
    for (int pass = 0; pass < 2; pass++) {
      for (int y = 0; y < h; y++) {
        final row = y * w;
        int sum = 0;
        for (int x = -r; x <= r; x++) {
          sum += cur[row + x.clamp(0, w - 1)];
        }
        for (int x = 0; x < w; x++) {
          tmp[row + x] = sum ~/ (2 * r + 1);
          sum += cur[row + (x + r + 1).clamp(0, w - 1)] -
              cur[row + (x - r).clamp(0, w - 1)];
        }
      }
      for (int x = 0; x < w; x++) {
        int sum = 0;
        for (int y = -r; y <= r; y++) {
          sum += tmp[y.clamp(0, h - 1) * w + x];
        }
        for (int y = 0; y < h; y++) {
          cur[y * w + x] = sum ~/ (2 * r + 1);
          sum += tmp[(y + r + 1).clamp(0, h - 1) * w + x] -
              tmp[(y - r).clamp(0, h - 1) * w + x];
        }
      }
    }
    return cur;
  }

  /// Crops a transparent PNG to the bounding box of its visible pixels.
  static Future<Uint8List> cropToSubject(Uint8List png) =>
      compute(_cropInIsolate, png);

  static Uint8List _cropInIsolate(Uint8List png) {
    final image = img.decodePng(png);
    if (image == null) return png;
    return Uint8List.fromList(
        img.encodePng(img.trim(image, mode: img.TrimMode.transparent)));
  }
}

class _DecodeParams {
  final Uint8List bytes;
  final int? maxDimension;
  _DecodeParams(this.bytes, this.maxDimension);
}

class _PostprocessParams {
  final img.Image image;
  final Float32List maskData;
  final int edgeFeatherRadius;
  const _PostprocessParams(this.image, this.maskData, this.edgeFeatherRadius);
}

/// Fixed-size export target (passport photo, Instagram square, …).
class ExportPreset {
  final String label;
  final String description;
  final int width;
  final int height;
  final bool whiteBackground;
  final double padding; // fraction of canvas on each side
  final bool bottomAlign; // passport: shoulders touch the bottom edge

  const ExportPreset(this.label, this.description, this.width, this.height,
      {this.whiteBackground = true, this.padding = 0.1, this.bottomAlign = false});

  static const all = [
    ExportPreset('Passport', '35×45 mm · 300 dpi · white', 413, 531,
        padding: 0.08, bottomAlign: true),
    ExportPreset('Marketplace', '2000×2000 · white · centered', 2000, 2000),
    ExportPreset('Instagram', '1080×1080 · white', 1080, 1080, padding: 0.06),
    ExportPreset('Sticker', '512×512 · transparent PNG', 512, 512,
        whiteBackground: false, padding: 0.03),
  ];
}
