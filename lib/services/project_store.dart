import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// One cut-out the user made: a copy of the original, the current cut-out
/// PNG and the editor state (JSON, see `EditState`).
class Project {
  final String id;
  final String? originalPath;
  final String cutoutPath;
  final Map<String, dynamic>? edit;
  final DateTime createdAt;
  final bool favorite;

  const Project({
    required this.id,
    required this.originalPath,
    required this.cutoutPath,
    required this.createdAt,
    this.edit,
    this.favorite = false,
  });

  bool get hasOriginal =>
      originalPath != null && File(originalPath!).existsSync();

  Project copyWith(
          {String? cutoutPath, Map<String, dynamic>? edit, bool? favorite}) =>
      Project(
        id: id,
        originalPath: originalPath,
        cutoutPath: cutoutPath ?? this.cutoutPath,
        createdAt: createdAt,
        edit: edit ?? this.edit,
        favorite: favorite ?? this.favorite,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'originalPath': originalPath,
        'cutoutPath': cutoutPath,
        'edit': edit,
        'createdAt': createdAt.toIso8601String(),
        'favorite': favorite,
      };

  factory Project.fromJson(Map<String, dynamic> j) => Project(
        id: j['id'] as String,
        originalPath: j['originalPath'] as String?,
        cutoutPath: j['cutoutPath'] as String,
        edit: (j['edit'] as Map?)?.cast<String, dynamic>(),
        createdAt: DateTime.parse(j['createdAt'] as String),
        favorite: j['favorite'] as bool? ?? false,
      );
}

/// Saved projects under `<app docs>/projects`, newest first.
///
/// Layout: `index.json`, `<id>/original.<ext>`, `<id>/cutout*.png`.
/// On first load it imports v1 history (`bg_history/index.json`) without
/// touching the old files.
class ProjectStore {
  ProjectStore._();
  static final ProjectStore instance = ProjectStore._();

  @visibleForTesting
  ProjectStore.forRoot(Directory root, {Directory? legacyHistoryDir})
      : _root = root,
        _legacy = legacyHistoryDir;

  /// Favourites are never pruned; this caps everything else.
  static const maxNonFavorites = 50;

  final ValueNotifier<List<Project>> projects = ValueNotifier(const []);

  Directory? _root;
  Directory? _legacy;
  Future<void>? _loading;

  File get _index => File('${_root!.path}/index.json');
  Directory _dirOf(String id) => Directory('${_root!.path}/$id');

  Project? byId(String id) {
    for (final p in projects.value) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// Loads once; later calls (and every write) wait for the same load, so a
  /// write that races startup can't drop existing projects.
  Future<void> load({Set<String> legacyFavorites = const {}}) =>
      _loading ??= _load(legacyFavorites);

  Future<void> _load(Set<String> legacyFavorites) async {
    if (_root == null) {
      final docs = await getApplicationDocumentsDirectory();
      _root = Directory('${docs.path}/projects');
      _legacy = Directory('${docs.path}/bg_history');
    }
    await _root!.create(recursive: true);
    var list = <Project>[];
    if (_index.existsSync()) {
      try {
        list = [
          for (final e in jsonDecode(await _index.readAsString()) as List)
            Project.fromJson((e as Map).cast<String, dynamic>())
        ];
      } catch (e) {
        debugPrint('Project index unreadable, starting empty: $e');
      }
    } else {
      list = await _migrateLegacy(legacyFavorites);
      if (list.isNotEmpty) await _write(list);
    }
    list.removeWhere((p) => !File(p.cutoutPath).existsSync());
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    projects.value = List.unmodifiable(list);
  }

  Future<List<Project>> _migrateLegacy(Set<String> favorites) async {
    final legacy = _legacy;
    if (legacy == null) return [];
    final legacyIndex = File('${legacy.path}/index.json');
    if (!legacyIndex.existsSync()) return [];
    try {
      final raw = jsonDecode(await legacyIndex.readAsString()) as List;
      return [
        for (final e in raw.cast<Map>())
          Project(
            id: e['id'] as String,
            originalPath: File(e['originalPath'] as String).existsSync()
                ? e['originalPath'] as String
                : null,
            cutoutPath: e['resultPath'] as String,
            createdAt: DateTime.parse(e['processedAt'] as String),
            favorite: favorites.contains(e['id']),
          )
      ];
    } catch (e) {
      debugPrint('v1 history migration skipped: $e');
      return [];
    }
  }

  Future<Project> add({
    required File original,
    required Uint8List cutoutPng,
    Map<String, dynamic>? edit,
  }) async {
    await load();
    var n = DateTime.now().microsecondsSinceEpoch;
    while (_dirOf('$n').existsSync() || byId('$n') != null) {
      n++;
    }
    final id = '$n';
    final dir = await _dirOf(id).create(recursive: true);
    final name = original.uri.pathSegments.last;
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : 'jpg';
    final orig = await original.copy('${dir.path}/original.$ext');
    final cut = File('${dir.path}/cutout.png');
    await cut.writeAsBytes(cutoutPng, flush: true);
    final project = Project(
      id: id,
      originalPath: orig.path,
      cutoutPath: cut.path,
      createdAt: DateTime.now(),
      edit: edit,
    );
    final list = [project, ...projects.value];
    var nonFav = list.where((p) => !p.favorite).length;
    for (var i = list.length - 1; i >= 0 && nonFav > maxNonFavorites; i--) {
      if (!list[i].favorite) {
        await _deleteFiles(list.removeAt(i));
        nonFav--;
      }
    }
    await _commit(list);
    return project;
  }

  /// Writes a new cut-out file for [id]; older versions stay for undo.
  Future<String> newCutoutVersion(String id, Uint8List png) async {
    await load();
    final dir = await _dirOf(id).create(recursive: true);
    final f = File(
        '${dir.path}/cutout_${DateTime.now().microsecondsSinceEpoch}.png');
    await f.writeAsBytes(png, flush: true);
    return f.path;
  }

  /// Copies [src] (e.g. a background photo) into the project folder.
  Future<String> importFile(String id, File src) async {
    await load();
    final dir = await _dirOf(id).create(recursive: true);
    final name = src.uri.pathSegments.last;
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : 'jpg';
    final f = await src.copy(
        '${dir.path}/import_${DateTime.now().microsecondsSinceEpoch}.$ext');
    return f.path;
  }

  /// Deletes cut-out versions in the project folder other than [keep]
  /// (called when the editor closes; undo history is gone by then).
  Future<void> pruneCutouts(String id, {required String keep}) async {
    await load();
    final dir = _dirOf(id);
    if (!dir.existsSync()) return;
    await for (final e in dir.list()) {
      final name = e.uri.pathSegments.last;
      if (e is File && name.startsWith('cutout') && e.path != keep) {
        await e.delete();
      }
    }
  }

  Future<void> saveEdit(String id,
          {required String cutoutPath, required Map<String, dynamic> edit}) =>
      _update(id, (p) => p.copyWith(cutoutPath: cutoutPath, edit: edit));

  Future<void> setFavorite(String id, bool favorite) =>
      _update(id, (p) => p.copyWith(favorite: favorite));

  Future<void> delete(Iterable<String> ids) async {
    await load();
    final remove = ids.toSet();
    final list = [...projects.value];
    for (final p in list.where((p) => remove.contains(p.id)).toList()) {
      await _deleteFiles(p);
      list.remove(p);
    }
    await _commit(list);
  }

  Future<void> clearAll() => delete(projects.value.map((p) => p.id).toList());

  Future<void> _update(String id, Project Function(Project) change) async {
    await load();
    await _commit([for (final p in projects.value) p.id == id ? change(p) : p]);
  }

  Future<void> _deleteFiles(Project p) async {
    try {
      final dir = _dirOf(p.id);
      if (dir.existsSync()) await dir.delete(recursive: true);
      // Migrated v1 projects keep their cut-out in the old folder.
      final cut = File(p.cutoutPath);
      if (cut.existsSync()) await cut.delete();
    } catch (e) {
      debugPrint('Could not delete project ${p.id}: $e');
    }
  }

  Future<void> _commit(List<Project> list) async {
    projects.value = List.unmodifiable(list);
    await _write(list);
  }

  Future<void> _writing = Future.value();

  /// Write-then-rename so a crash mid-write never corrupts the index.
  /// Writes are queued: overlapping saves would race on the temp file.
  Future<void> _write(List<Project> list) {
    final next = _writing.then((_) => _writeNow(list));
    _writing = next.catchError((Object e) => debugPrint('Index write: $e'));
    return next;
  }

  Future<void> _writeNow(List<Project> list) async {
    final tmp = File('${_index.path}.tmp');
    await tmp.writeAsString(jsonEncode([for (final p in list) p.toJson()]),
        flush: true);
    await tmp.rename(_index.path);
  }
}
