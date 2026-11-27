import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:bg_remover/services/project_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tmp;
  late Directory root;
  late Directory legacy;
  final png = Uint8List.fromList([1, 2, 3]);

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('store_test');
    root = Directory('${tmp.path}/projects');
    legacy = Directory('${tmp.path}/bg_history');
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  File source(String name) =>
      File('${tmp.path}/$name')..writeAsBytesSync([9, 9, 9]);

  ProjectStore newStore() =>
      ProjectStore.forRoot(root, legacyHistoryDir: legacy);

  test('add copies the original into the project folder', () async {
    final store = newStore();
    await store.load();
    final src = source('photo.jpg');
    final p = await store.add(original: src, cutoutPng: png);
    src.deleteSync();
    expect(p.originalPath, startsWith(root.path));
    expect(p.hasOriginal, isTrue);
    expect(File(p.cutoutPath).readAsBytesSync(), png);
  });

  test('pruning keeps favourites', () async {
    final store = newStore();
    await store.load();
    final fav = await store.add(original: source('f.jpg'), cutoutPng: png);
    await store.setFavorite(fav.id, true);
    final first = await store.add(original: source('a.jpg'), cutoutPng: png);
    for (var i = 0; i < 50; i++) {
      await store.add(original: source('b$i.jpg'), cutoutPng: png);
    }
    final ids = store.projects.value.map((p) => p.id).toSet();
    expect(store.projects.value.length, 51);
    expect(ids, contains(fav.id));
    expect(ids, isNot(contains(first.id)));
    expect(Directory('${root.path}/${first.id}').existsSync(), isFalse);
  });

  test('clearAll empties store and disk', () async {
    final store = newStore();
    await store.load();
    final p = await store.add(original: source('a.jpg'), cutoutPng: png);
    await store.clearAll();
    expect(store.projects.value, isEmpty);
    expect(Directory('${root.path}/${p.id}').existsSync(), isFalse);
    final reloaded = newStore();
    await reloaded.load();
    expect(reloaded.projects.value, isEmpty);
  });

  test('migrates v1 history with favourites', () async {
    legacy.createSync(recursive: true);
    final orig = source('orig.jpg');
    File('${legacy.path}/result_a.png').writeAsBytesSync(png);
    File('${legacy.path}/result_b.png').writeAsBytesSync(png);
    File('${legacy.path}/index.json').writeAsStringSync(jsonEncode([
      {
        'id': 'a',
        'originalPath': orig.path,
        'resultPath': '${legacy.path}/result_a.png',
        'processedAt': '2026-11-01T10:00:00.000',
        'processingTimeMs': 900,
      },
      {
        'id': 'b',
        'originalPath': '${tmp.path}/gone.jpg',
        'resultPath': '${legacy.path}/result_b.png',
        'processedAt': '2026-11-02T10:00:00.000',
      },
    ]));
    final store = newStore();
    await store.load(legacyFavorites: {'a'});
    final byId = {for (final p in store.projects.value) p.id: p};
    expect(byId.keys, unorderedEquals(['a', 'b']));
    expect(byId['a']!.favorite, isTrue);
    expect(byId['a']!.hasOriginal, isTrue);
    expect(byId['b']!.hasOriginal, isFalse);
    expect(store.projects.value.first.id, 'b'); // newest first
    expect(File('${root.path}/index.json').existsSync(), isTrue);
    expect(File('${legacy.path}/result_a.png').existsSync(), isTrue);
  });

  test('corrupt index loads as empty without throwing', () async {
    root.createSync(recursive: true);
    File('${root.path}/index.json').writeAsStringSync('{not json');
    final store = newStore();
    await store.load();
    expect(store.projects.value, isEmpty);
  });

  test('saveEdit persists across reload', () async {
    final store = newStore();
    await store.load();
    final p = await store.add(original: source('a.jpg'), cutoutPng: png);
    final v2 = await store.newCutoutVersion(p.id, Uint8List.fromList([7]));
    await store.saveEdit(p.id, cutoutPath: v2, edit: {'k': 1});
    final reloaded = newStore();
    await reloaded.load();
    final r = reloaded.projects.value.single;
    expect(r.edit, {'k': 1});
    expect(r.cutoutPath, v2);
    expect(File(v2).readAsBytesSync(), [7]);
  });

  test('ids are unique when created back to back', () async {
    final store = newStore();
    await store.load();
    final a = await store.add(original: source('a.jpg'), cutoutPng: png);
    final b = await store.add(original: source('b.jpg'), cutoutPng: png);
    expect(a.id, isNot(b.id));
  });

  test('importFile copies into the project folder', () async {
    final store = newStore();
    await store.load();
    final p = await store.add(original: source('a.jpg'), cutoutPng: png);
    final path = await store.importFile(p.id, source('bg.jpg'));
    expect(path, startsWith('${root.path}/${p.id}/'));
    expect(File(path).existsSync(), isTrue);
  });

  test('pruneCutouts keeps only the current cut-out version', () async {
    final store = newStore();
    await store.load();
    final p = await store.add(original: source('a.jpg'), cutoutPng: png);
    final v2 = await store.newCutoutVersion(p.id, png);
    await store.pruneCutouts(p.id, keep: v2);
    expect(File(v2).existsSync(), isTrue);
    expect(File(p.cutoutPath).existsSync(), isFalse);
    expect(File(p.originalPath!).existsSync(), isTrue);
  });

  test('overlapping writes do not race on the index file', () async {
    final store = newStore();
    await store.load();
    final p = await store.add(original: source('a.jpg'), cutoutPng: png);
    await Future.wait([
      for (var i = 0; i < 10; i++) ...[
        store.saveEdit(p.id, cutoutPath: p.cutoutPath, edit: {'i': i}),
        store.setFavorite(p.id, i.isEven),
      ]
    ]);
    final reloaded = newStore();
    await reloaded.load();
    expect(reloaded.projects.value.single.edit, {'i': 9});
    expect(reloaded.projects.value.single.favorite, isFalse);
  });

  test('add before load keeps existing projects', () async {
    // Startup loads in the background; a shared photo can finish first.
    final first = newStore();
    await first.load();
    await first.add(original: source('old.jpg'), cutoutPng: png);

    final store = newStore(); // load() not called yet
    final p = await store.add(original: source('new.jpg'), cutoutPng: png);
    await store.load();
    final ids = store.projects.value.map((e) => e.id);
    expect(ids, contains(p.id));
    expect(ids.length, 2);
  });
}
