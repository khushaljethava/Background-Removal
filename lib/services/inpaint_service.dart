import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'eraser_mask.dart';

/// Fills erased areas of a photo with the bundled MI-GAN model (MIT).
/// Opened when the eraser screen opens and closed when it closes, so it
/// doesn't sit in memory next to the background model.
class InpaintService {
  static final InpaintService _instance = InpaintService._();
  factory InpaintService() => _instance;
  InpaintService._();

  static const String _asset = 'assets/models/migan_pipeline_v2.onnx';
  static const String _fileName = 'migan_pipeline_v2.onnx';

  final OnnxRuntime _ort = OnnxRuntime();
  OrtSession? _session;
  Future<OrtSession>? _opening;

  Future<OrtSession> _open() async {
    final data = await rootBundle.load(_asset);
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/$_fileName');
    if (!file.existsSync() || file.lengthSync() != data.lengthInBytes) {
      await file.writeAsBytes(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          flush: true);
    }
    OrtSessionOptions options(List<OrtProvider> p) => OrtSessionOptions(
        intraOpNumThreads: 4, interOpNumThreads: 1, providers: p);
    if (Platform.isAndroid) {
      try {
        return await _ort.createSession(file.path,
            options: options([OrtProvider.XNNPACK, OrtProvider.CPU]));
      } catch (e) {
        debugPrint('Inpaint: XNNPACK unavailable ($e), using CPU');
      }
    }
    return _ort.createSession(file.path, options: options([OrtProvider.CPU]));
  }

  /// [mask] is one byte per pixel, 0 = erase, 255 = keep (see EraserMask).
  Future<img.Image> inpaint(img.Image image, Uint8List mask) async {
    final session = _session ??= await (_opening ??= _open());
    final w = image.width, h = image.height;
    final imageT = await OrtValue.fromList(rgbToChw(image), [1, 3, h, w]);
    final maskT = await OrtValue.fromList(mask, [1, 1, h, w]);
    Map<String, OrtValue>? out;
    try {
      out = await session.run({'image': imageT, 'mask': maskT});
      final flat = await out['result']!.asFlattenedList();
      final bytes = flat is Uint8List
          ? flat
          : Uint8List.fromList([for (final v in flat) (v as num).toInt()]);
      return chwToImage(bytes, w, h);
    } finally {
      await imageT.dispose();
      await maskT.dispose();
      for (final t in out?.values ?? const <OrtValue>[]) {
        await t.dispose();
      }
    }
  }

  Future<void> close() async {
    final s = _session;
    _session = null;
    _opening = null;
    await s?.close();
  }
}

/// Signature the eraser screen uses (swapped out in tests).
typedef Inpaint = Future<img.Image> Function(img.Image image, Uint8List mask);
