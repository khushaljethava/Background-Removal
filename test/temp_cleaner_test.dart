import 'dart:io';
import 'package:bg_remover/services/temp_cleaner.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('removes only our old temp files and dirs', () async {
    final dir = Directory.systemTemp.createTempSync('cleaner_test');
    addTearDown(() => dir.deleteSync(recursive: true));
    final old = DateTime.now().subtract(const Duration(days: 2));
    File mk(String name, {DateTime? at}) {
      final f = File('${dir.path}/$name')..writeAsStringSync('x');
      if (at != null) f.setLastModifiedSync(at);
      return f;
    }

    final oldExport = mk('bg_removed_1.png', at: old);
    final oldCamera = mk('camera_1.jpg', at: old);
    final freshExport = mk('bg_removed_2.png');
    final otherOld = mk('someone_else.png', at: old);
    final v1Batch = Directory('${dir.path}/bg_batchABC')..createSync();
    File('${v1Batch.path}/a.png').writeAsStringSync('x');
    v1Batch.statSync(); // dir age isn't checked: v1 dirs are always stale

    final removed = await cleanOldTempFiles(dir);
    expect(removed, 3);
    expect(oldExport.existsSync(), isFalse);
    expect(oldCamera.existsSync(), isFalse);
    expect(v1Batch.existsSync(), isFalse);
    expect(freshExport.existsSync(), isTrue);
    expect(otherOld.existsSync(), isTrue);
  });
}
