import 'dart:io';

/// Deletes this app's leftover temp files in [dir]: export/camera files
/// older than [maxAge] and v1's per-run temp folders. Returns how many
/// entries were removed. Never touches anything else.
Future<int> cleanOldTempFiles(Directory dir,
    {Duration maxAge = const Duration(days: 1)}) async {
  if (!dir.existsSync()) return 0;
  final cutoff = DateTime.now().subtract(maxAge);
  var removed = 0;
  await for (final e in dir.list(followLinks: false)) {
    final name = e.uri.pathSegments.where((s) => s.isNotEmpty).last;
    try {
      if (e is File &&
          (name.startsWith('bg_removed_') || name.startsWith('camera_')) &&
          e.lastModifiedSync().isBefore(cutoff)) {
        await e.delete();
        removed++;
      } else if (e is Directory &&
          (name.startsWith('bg_batch') || name.startsWith('bg_remover'))) {
        await e.delete(recursive: true);
        removed++;
      }
    } catch (_) {
      // In use or already gone: try again next launch.
    }
  }
  return removed;
}
