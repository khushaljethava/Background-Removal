import 'dart:io';
import 'dart:typed_data';
import 'package:bg_remover/services/image_processing_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  const n = ImageProcessingService.modelInputSize;

  test('postprocessMask: left half background, right half subject', () async {
    final original = img.fill(img.Image(width: 8, height: 4),
        color: img.ColorRgb8(10, 20, 30));
    final mask = Float32List(n * n);
    for (int y = 0; y < n; y++) {
      for (int x = n ~/ 2; x < n; x++) {
        mask[y * n + x] = 1.0; // model output is a probability in [0,1]
      }
    }

    final png = await ImageProcessingService.postprocessMask(
        originalImage: original, maskData: mask);
    final out = img.decodePng(png)!;

    expect(out.width, 8);
    expect(out.getPixel(0, 0).a, 0);
    expect(out.getPixel(7, 3).a, 255);
    expect(out.getPixel(7, 3).r, 10); // colour preserved
    // Bilinear: alpha is monotonic across the edge (no nearest-neighbour jump
    // to a wrong side).
    final row = [for (int x = 0; x < 8; x++) out.getPixel(x, 1).a];
    for (int i = 1; i < 8; i++) {
      expect(row[i], greaterThanOrEqualTo(row[i - 1]));
    }
  });

  test('rgbaToJpeg flattens transparent pixels onto white', () async {
    final rgba = Uint8List(2 * 2 * 4); // all zero → transparent black
    final jpg = await ImageProcessingService.rgbaToJpeg(rgba, 2, 2);
    expect(img.decodeJpg(jpg)!.getPixel(0, 0).r, greaterThan(245));
  });

  test('fitToCanvas: passport is white, exact size, subject bottom-aligned',
      () async {
    final fg = img.Image(width: 20, height: 40, numChannels: 4);
    img.fillRect(fg, x1: 5, y1: 5, x2: 14, y2: 34,
        color: img.ColorRgba8(200, 0, 0, 255));
    final out = img.decodeJpg(await ImageProcessingService.fitToCanvas(
        Uint8List.fromList(img.encodePng(fg)), ExportPreset.all.first))!;
    expect([out.width, out.height], [413, 531]);
    expect(out.getPixel(2, 2).g, greaterThan(245)); // white corner
    expect(out.getPixel(206, 528).r, greaterThan(150)); // subject at bottom
    expect(out.getPixel(206, 528).g, lessThan(80));
  });

  test('blurAlpha softens a hard edge and keeps far pixels', () async {
    const w = 20, h = 4;
    final alpha = Uint8List(w * h);
    for (int y = 0; y < h; y++) {
      for (int x = 10; x < w; x++) {
        alpha[y * w + x] = 255;
      }
    }
    final out = await ImageProcessingService.blurAlpha(alpha, w, h, 2);
    expect(out[0], 0);
    expect(out[w - 1], 255);
    expect(out[10], inExclusiveRange(0, 255)); // edge became soft
  });

  test('cropToSubject trims transparent border', () async {
    final im = img.Image(width: 10, height: 10, numChannels: 4);
    im.setPixelRgba(4, 5, 255, 0, 0, 255);
    im.setPixelRgba(6, 7, 255, 0, 0, 255);
    final out = img.decodePng(await ImageProcessingService.cropToSubject(
        Uint8List.fromList(img.encodePng(im))))!;
    expect([out.width, out.height], [3, 3]);
  });

  group('engine v2', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('engine_test'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('normalizeMask keeps [0,1] values, no stretching', () {
      final m = ImageProcessingService.normalizeMask(
          Float32List.fromList([0.0, 0.1, 0.2]));
      expect(m, [0.0, closeTo(0.1, 1e-6), closeTo(0.2, 1e-6)]);
    });

    test('normalizeMask applies sigmoid to logits', () {
      final m = ImageProcessingService.normalizeMask(
          Float32List.fromList([-10, 0, 10]));
      expect(m[0], lessThan(0.001));
      expect(m[1], closeTo(0.5, 1e-6));
      expect(m[2], greaterThan(0.999));
    });

    test('foregroundFraction of a faint mask is ~0', () {
      final m = Float32List(n * n)..fillRange(0, n * n, 0.1);
      expect(ImageProcessingService.foregroundFraction(m), 0);
    });

    test('loadImage caps longest side at 4096 and keeps aspect', () async {
      final f = File('${dir.path}/wide.png')
        ..writeAsBytesSync(img.encodePng(img.Image(width: 6000, height: 1000)));
      final im = await ImageProcessingService.loadImage(f, maxDimension: 4096);
      expect((im.width, im.height), (4096, 683));
    });

    test('loadImage bakes EXIF orientation even without resizing', () async {
      final src = img.Image(width: 40, height: 20);
      src.exif.imageIfd.orientation = 6;
      final f = File('${dir.path}/rot.jpg')
        ..writeAsBytesSync(img.encodeJpg(src));
      final im = await ImageProcessingService.loadImage(f, maxDimension: 4096);
      expect((im.width, im.height), (20, 40));
    });

    test('subjectBounds finds the opaque region', () async {
      final im = img.Image(width: 10, height: 10, numChannels: 4);
      for (var y = 2; y < 5; y++) {
        for (var x = 3; x < 7; x++) {
          im.setPixelRgba(x, y, 1, 2, 3, 255);
        }
      }
      final r = await ImageProcessingService.subjectBounds(
          Uint8List.fromList(img.encodePng(im)));
      expect((r.left, r.top, r.right, r.bottom), (3.0, 2.0, 7.0, 5.0));
    });
  });
}
