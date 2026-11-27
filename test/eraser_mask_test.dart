import 'dart:ui';
import 'package:bg_remover/services/eraser_mask.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  int at(EraserMask m, int x, int y) => m.bytes[y * m.width + x];

  test('new mask is empty and all 255', () {
    final m = EraserMask(10, 5);
    expect(m.isEmpty, isTrue);
    expect(m.bytes.every((b) => b == 255), isTrue);
    expect(m.bytes.length, 50);
  });

  test('stroke clears a disc', () {
    final m = EraserMask(100, 100)..addStroke([const Offset(50, 50)], 5);
    expect(at(m, 50, 50), 0);
    expect(at(m, 50, 60), 255);
    expect(m.isEmpty, isFalse);
  });

  test('stroke between two points is continuous', () {
    final m = EraserMask(100, 100)
      ..addStroke([const Offset(10, 50), const Offset(90, 50)], 3);
    for (var x = 10; x <= 90; x++) {
      expect(at(m, x, 50), 0, reason: 'x=$x');
    }
  });

  test('strokes off the edge are clamped', () {
    final m = EraserMask(100, 100)
      ..addStroke([const Offset(-20, -20), const Offset(120, 120)], 10);
    expect(at(m, 0, 0), 0);
    expect(at(m, 99, 99), 0);
  });

  test('dilated grows the hole by px', () {
    final m = EraserMask(100, 100)..addStroke([const Offset(50, 50)], 1);
    final d = m.dilated(3);
    expect(d[50 * 100 + 53], 0);
    expect(d[50 * 100 + 55], 255);
    expect(at(m, 53, 50), 255); // original untouched
  });

  test('holeDilation', () {
    expect(holeDilation(4000, 3000), 30);
    expect(holeDilation(100, 50), 2);
  });

  test('rgb layout round-trips, R plane first', () {
    final im = img.Image(width: 3, height: 2);
    for (var y = 0; y < 2; y++) {
      for (var x = 0; x < 3; x++) {
        im.setPixelRgb(x, y, x * 10 + y, 100 + x, 200 - y);
      }
    }
    final chw = rgbToChw(im);
    expect(chw.length, 18);
    expect(chw[0], 0); // R of (0,0)
    expect(chw[6], 100); // G plane starts at 6
    final back = chwToImage(chw, 3, 2);
    for (var y = 0; y < 2; y++) {
      for (var x = 0; x < 3; x++) {
        expect(back.getPixel(x, y), im.getPixel(x, y));
      }
    }
  });
}
