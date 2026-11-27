import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import '../services/image_processing_service.dart';
import 'composition_painter.dart';
import 'edit_state.dart';

export 'composition_painter.dart' show CompositionImages, CompositionPainter;

/// Blur hides detail, so the original is decoded small for it.
const int _blurSourceWidth = 1024;

Future<ui.Image> _decode(File f, {int? maxWidth}) async {
  final bytes = await f.readAsBytes();
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  final desc = await ui.ImageDescriptor.encoded(buffer);
  final codec = await desc.instantiateCodec(
      targetWidth:
          maxWidth != null && desc.width > maxWidth ? maxWidth : null);
  final frame = await codec.getNextFrame();
  codec.dispose();
  desc.dispose();
  buffer.dispose();
  return frame.image;
}

/// Decodes what [s] needs: the cut-out, the original (for blur, if it still
/// exists) and the background photo (if any).
Future<CompositionImages> loadCompositionImages(EditState s,
    {File? original}) async {
  final cutout = await _decode(File(s.cutoutPath));
  final ui.Image? orig = original != null && original.existsSync()
      ? await _decode(original, maxWidth: _blurSourceWidth)
      : null;
  final photoPath = s.background.photoPath;
  final ui.Image? photo = s.background.kind == BackgroundKind.photo &&
          photoPath != null &&
          File(photoPath).existsSync()
      ? await _decode(File(photoPath), maxWidth: cutout.width)
      : null;
  return CompositionImages(cutout, original: orig, backgroundPhoto: photo);
}

/// Renders the composition to file bytes: preset size, or the cut-out's own
/// pixel size. JPEG is flattened on white.
Future<Uint8List> exportComposition(
  EditState s,
  CompositionImages images, {
  ExportPreset? preset,
  required bool asJpeg,
  int jpegQuality = 95,
}) async {
  final w = preset?.width ?? images.cutout.width;
  final h = preset?.height ?? images.cutout.height;
  final bounds = preset == null
      ? null
      : await ImageProcessingService.subjectBounds(
          await File(s.cutoutPath).readAsBytes());

  final recorder = ui.PictureRecorder();
  CompositionPainter(s, images, preset: preset, subjectBounds: bounds)
      .paint(ui.Canvas(recorder), ui.Size(w.toDouble(), h.toDouble()));
  final picture = recorder.endRecording();
  final image = await picture.toImage(w, h);
  picture.dispose();
  final data =
      await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
  image.dispose();
  final rgba = data!.buffer.asUint8List();
  return asJpeg
      ? ImageProcessingService.rgbaToJpeg(rgba, w, h, quality: jpegQuality)
      : ImageProcessingService.rgbaToPng(rgba, w, h);
}
