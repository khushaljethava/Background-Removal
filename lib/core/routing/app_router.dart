import 'dart:io';
import 'dart:typed_data';

/// Extra data passed to the result screen via navigation.
class ResultScreenArgs {
  final File originalFile;
  final Uint8List resultPngBytes;
  final int processingTimeMs;

  const ResultScreenArgs({
    required this.originalFile,
    required this.resultPngBytes,
    this.processingTimeMs = 0,
  });
}

/// Processing route extra: plain [File], or this to override resolution
/// (e.g. HD re-process after a rewarded ad).
class ProcessingArgs {
  final File imageFile;
  final int? maxDimension;
  const ProcessingArgs(this.imageFile, {this.maxDimension});
}
