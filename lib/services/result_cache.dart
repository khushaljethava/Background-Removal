import 'dart:io';
import 'dart:typed_data';

/// In-memory LRU cache of processed results, keyed by [keyFor].
class ResultCache {
  static final ResultCache _instance = ResultCache._internal();
  factory ResultCache() => _instance;
  ResultCache._internal();

  final Map<String, Uint8List> _cache = {};
  static const int _maxSize = 10;

  /// Path + size + mtime: image_picker reuses temp paths, so path alone
  /// can return a stale result for a different photo.
  static String keyFor(File file) {
    try {
      final stat = file.statSync();
      return '${file.path}|${stat.size}|${stat.modified.millisecondsSinceEpoch}';
    } catch (_) {
      return file.path;
    }
  }

  Uint8List? get(String key) {
    final value = _cache.remove(key);
    if (value != null) _cache[key] = value; // mark most recently used
    return value;
  }

  void put(String key, Uint8List value) {
    _cache.remove(key);
    if (_cache.length >= _maxSize) _cache.remove(_cache.keys.first);
    _cache[key] = value;
  }
}
