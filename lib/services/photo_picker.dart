import 'dart:io';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

/// Picks photos as-is: no quality or size arguments, so image_picker never
/// re-encodes them (we downscale ourselves when decoding).
class PhotoPicker {
  const PhotoPicker();

  Future<File?> pickPhoto(ImageSource source) async {
    final x = await ImagePicker().pickImage(source: source);
    if (x == null) return null;
    return source == ImageSource.camera ? _copyToTemp(x) : File(x.path);
  }

  Future<List<File>> pickPhotos() async {
    final xs = await ImagePicker().pickMultiImage();
    return [for (final x in xs) File(x.path)];
  }

  /// Camera captures can live at a path Android cleans up; keep our own copy.
  static Future<File> _copyToTemp(XFile x) async {
    final dir = await getTemporaryDirectory();
    final ext = x.name.contains('.') ? x.name.split('.').last : 'jpg';
    final file =
        File('${dir.path}/camera_${DateTime.now().millisecondsSinceEpoch}.$ext');
    await file.writeAsBytes(await x.readAsBytes());
    return file;
  }
}
