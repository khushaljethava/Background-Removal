import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';
import 'package:path_provider/path_provider.dart';

/// Loads the bundled ormbg ONNX model and runs background-removal inference.
class OnnxInferenceService {
  static final OnnxInferenceService _instance = OnnxInferenceService._internal();
  factory OnnxInferenceService() => _instance;
  OnnxInferenceService._internal();

  static const String _modelFileName = 'ormbg_model.onnx';
  static const String _modelAssetPath = 'assets/models/ormbg_model.onnx';

  // ponytail: fixed thread count; read Platform.numberOfProcessors if tuning.
  static const int _threads = 4;

  final OnnxRuntime _ort = OnnxRuntime();
  OrtSession? _session;
  Future<void>? _initFuture;
  int? _bundledModelSizeBytes;

  bool get isModelReady => _session != null;

  Future<File> get _modelFile async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/$_modelFileName');
  }

  Future<int> _getBundledModelSizeBytes() async {
    if (_bundledModelSizeBytes != null) return _bundledModelSizeBytes!;
    final data = await rootBundle.load(_modelAssetPath);
    return _bundledModelSizeBytes = data.lengthInBytes;
  }

  /// Copies the bundled model to app documents (ORT needs a file path).
  Future<File> _ensureModelAvailableLocallyFromAsset() async {
    final file = await _modelFile;
    final int bundledSize;
    try {
      bundledSize = await _getBundledModelSizeBytes();
    } on FlutterError {
      throw Exception(
        'Bundled ONNX model not found at $_modelAssetPath. Add the file to your assets and rebuild the app.',
      );
    }

    if (file.existsSync() && await file.length() == bundledSize) return file;

    final data = await rootBundle.load(_modelAssetPath);
    await file.writeAsBytes(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        flush: true);
    return file;
  }

  /// True if the local model copy matches the bundled asset.
  Future<bool> isModelDownloaded() async {
    final file = await _modelFile;
    if (!file.existsSync()) return false;
    try {
      return await file.length() == await _getBundledModelSizeBytes();
    } catch (_) {
      return false;
    }
  }

  /// Initializes the ONNX Runtime session. Safe to call concurrently.
  Future<void> initSession() {
    if (_session != null) return Future.value();
    return _initFuture ??= _createSession().whenComplete(() => _initFuture = null);
  }

  Future<void> _createSession() async {
    var file = await _ensureModelAvailableLocallyFromAsset();
    try {
      _session = await _openWithBestProvider(file.path);
    } catch (e) {
      final msg = e.toString().toLowerCase();
      if (!msg.contains('invalid_protobuf') && !msg.contains('invalid protobuf')) {
        rethrow;
      }
      // Corrupt local copy: restore from the bundled asset and retry once.
      try {
        file.deleteSync();
      } catch (_) {}
      file = await _ensureModelAvailableLocallyFromAsset();
      _session = await _openWithBestProvider(file.path);
    }

    debugPrint('ONNX Model Input: ${await _session!.getInputInfo()}');
    debugPrint('ONNX Model Output: ${await _session!.getOutputInfo()}');
  }

  /// Tries the platform accelerator first, falls back to plain CPU.
  /// CoreML on iOS; XNNPACK (optimized CPU) on Android. NNAPI is skipped:
  /// deprecated since Android 15 and unreliable across vendors.
  Future<OrtSession> _openWithBestProvider(String path) async {
    OrtSessionOptions options(List<OrtProvider> providers) => OrtSessionOptions(
          intraOpNumThreads: _threads,
          interOpNumThreads: 1,
          providers: providers,
          useArena: true,
        );

    final accel = Platform.isIOS
        ? OrtProvider.CORE_ML
        : Platform.isAndroid
            ? OrtProvider.XNNPACK
            : null;
    if (accel != null) {
      try {
        return await _ort.createSession(path,
            options: options([accel, OrtProvider.CPU]));
      } catch (e) {
        if (e.toString().toLowerCase().contains('protobuf')) rethrow;
        debugPrint('ONNX: $accel unavailable ($e), using CPU');
      }
    }
    return _ort.createSession(path, options: options([OrtProvider.CPU]));
  }

  /// Runs inference on a [1, 3, 1024, 1024] CHW float tensor.
  /// Returns the [1, 1, 1024, 1024] mask, flattened.
  Future<Float32List> runInference(Float32List inputData) async {
    final session = _session;
    if (session == null) {
      throw Exception('Session not initialized. Call initSession() first.');
    }

    final inputTensor = await OrtValue.fromList(inputData, [1, 3, 1024, 1024]);
    Map<String, OrtValue>? outputs;
    try {
      outputs = await session.run({session.inputNames.first: inputTensor});
      final data =
          await outputs[session.outputNames.first]!.asFlattenedList();
      if (data is Float32List) return data;
      return Float32List.fromList([for (final v in data) (v as num).toDouble()]);
    } finally {
      await inputTensor.dispose();
      for (final t in outputs?.values ?? const <OrtValue>[]) {
        await t.dispose();
      }
    }
  }

  /// Releases ONNX Runtime resources.
  Future<void> dispose() async {
    await _session?.close();
    _session = null;
  }
}
