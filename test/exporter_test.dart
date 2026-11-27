import 'dart:io';
import 'package:bg_remover/editor/edit_state.dart';
import 'package:bg_remover/editor/exporter.dart';
import 'package:bg_remover/services/image_processing_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late EditState base;

  /// 100×50 transparent cut-out with an opaque red 20×20 square in the middle.
  setUp(() {
    dir = Directory.systemTemp.createTempSync('exporter_test');
    final im = img.Image(width: 100, height: 50, numChannels: 4);
    img.fillRect(im,
        x1: 40, y1: 15, x2: 59, y2: 34, color: img.ColorRgba8(255, 0, 0, 255));
    final f = File('${dir.path}/cutout.png')
      ..writeAsBytesSync(img.encodePng(im));
    base = EditState(cutoutPath: f.path);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Future<img.Image> export(EditState s,
      {ExportPreset? preset, bool asJpeg = false}) async {
    final images = await loadCompositionImages(s);
    final bytes =
        await exportComposition(s, images, preset: preset, asJpeg: asJpeg);
    return img.decodeImage(bytes)!;
  }

  ExportPreset preset(String label) =>
      ExportPreset.all.firstWhere((p) => p.label == label);

  test('plain export keeps cutout size and transparency', () async {
    final out = await export(base);
    expect((out.width, out.height), (100, 50));
    expect(out.getPixel(0, 0).a, 0);
    expect(out.getPixel(50, 25).a, 255);
    expect(out.getPixel(50, 25).r, 255);
  });

  test('colour background fills canvas', () async {
    final out = await export(base.copyWith(
        background: const BackgroundLayer(
            kind: BackgroundKind.color, color: 0xFF00FF00)));
    final c = out.getPixel(0, 0);
    expect((c.r, c.g, c.b, c.a), (0, 255, 0, 255));
  });

  test('scale is applied around the centre (WYSIWYG transform)', () async {
    final out =
        await export(base.copyWith(subject: const SubjectLayer(scale: 2)));
    expect(out.getPixel(33, 25).a, 255); // square now spans ~30..70
    expect(out.getPixel(25, 25).a, 0);
  });

  test('Instagram preset renders 1080x1080 with background colour, not white',
      () async {
    final out = await export(
        base.copyWith(
            background: const BackgroundLayer(
                kind: BackgroundKind.color, color: 0xFF336699)),
        preset: preset('Instagram'),
        asJpeg: true);
    expect((out.width, out.height), (1080, 1080));
    final c = out.getPixel(3, 3);
    expect(c.r, closeTo(0x33, 3));
    expect(c.g, closeTo(0x66, 3));
    expect(c.b, closeTo(0x99, 3));
  });

  test('Sticker preset is transparent PNG 512x512', () async {
    final out = await export(base, preset: preset('Sticker'));
    expect((out.width, out.height), (512, 512));
    expect(out.getPixel(2, 2).a, 0);
    expect(out.getPixel(256, 256).a, 255);
  });

  test('Passport preset is white with the subject touching the bottom',
      () async {
    final out =
        await export(base, preset: preset('Passport'), asJpeg: true);
    expect((out.width, out.height), (413, 531));
    expect(out.getPixel(2, 2).g, greaterThan(245));
    // JPEG chroma noise at the red/white edge: assert red clearly dominates.
    final bottom = out.getPixel(206, 528);
    expect(bottom.r - bottom.g, greaterThan(100));
  });

  test('JPEG export is opaque on white', () async {
    final out = await export(base, asJpeg: true);
    final c = out.getPixel(0, 0);
    expect((c.r > 250, c.g > 250, c.b > 250), (true, true, true));
  });

  test('shadow draws dark pixels beside the subject', () async {
    final out = await export(base.copyWith(
        background: const BackgroundLayer(
            kind: BackgroundKind.color, color: 0xFFFFFFFF),
        subject: const SubjectLayer(shadow: true)));
    // just below-right of the square
    expect(out.getPixel(61, 36).r, lessThan(240));
  });

}
