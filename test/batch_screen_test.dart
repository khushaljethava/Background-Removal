import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:bg_remover/core/theme/app_theme.dart';
import 'package:bg_remover/l10n/gen/app_localizations.dart';
import 'package:bg_remover/screens/batch_screen.dart';
import 'package:bg_remover/screens/editor_screen.dart';
import 'package:bg_remover/screens/processing_screen.dart';
import 'package:bg_remover/services/app_state_service.dart';
import 'package:bg_remover/services/image_processing_service.dart';
import 'package:bg_remover/services/project_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'helpers.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeIo extends EditorIo {
  final saved = <String>[];
  final shared = <List<XFile>>[];
  @override
  Future<void> saveToGallery(String path) async => saved.add(path);
  @override
  Future<void> share(List<XFile> files) async => shared.add(files);
}

void main() {
  late Directory tmp;
  late ProjectStore store;
  late List<File> files;
  late FakeIo io;
  final png = Uint8List.fromList([1, 2, 3]);

  Future<void> setup({bool autoSave = false}) async {
    SharedPreferences.setMockInitialValues({'auto_save_gallery': autoSave});
    await AppStateService().reloadForTest();
  }

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('batch_test');
    store = ProjectStore.forRoot(Directory('${tmp.path}/projects'));
    await store.load();
    files = [
      for (var i = 0; i < 3; i++)
        File('${tmp.path}/p$i.jpg')..writeAsBytesSync([i])
    ];
    io = FakeIo();
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<void> pump(WidgetTester tester, RemoveBg removeBg) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: BatchScreen(files: files, removeBg: removeBg, io: io, store: store),
    ));
  }

  testWidgets('auto-save off: gallery untouched until Save all',
      (tester) async {
    await setup();
    await pump(tester, (f, {required maxDimension}) async => png);
    await settle(tester, until: () => shows('Save all'));
    expect(store.projects.value, hasLength(3));
    expect(io.saved, isEmpty);
    await tester.tap(find.text('Save all'));
    await settle(tester, until: () => io.saved.length == 3);
    await settle(tester, turns: 10);
    expect(io.saved, hasLength(3));
    expect(AppStateService().saveCount, 1); // one action, one count
  });

  testWidgets('auto-save on: gallery called per image', (tester) async {
    await setup(autoSave: true);
    await pump(tester, (f, {required maxDimension}) async => png);
    await settle(tester, until: () => shows('Saved'));
    expect(io.saved, hasLength(3));
    expect(find.text('Save all'), findsNothing);
    expect(find.text('Saved'), findsOneWidget);
  });

  testWidgets('cancel stops after the current item', (tester) async {
    await setup();
    final gate = Completer<Uint8List>();
    var calls = 0;
    await pump(tester, (f, {required maxDimension}) {
      calls++;
      return calls == 1 ? gate.future : Future.value(png);
    });
    await tester.pump();
    await tester.tap(find.text('Stop'));
    gate.complete(png);
    await settle(tester, until: () => shows('Save all'));
    expect(calls, 1);
    expect(store.projects.value, hasLength(1));
  });

  testWidgets('a failed item is shown and the others continue', (tester) async {
    await setup();
    var calls = 0;
    await pump(tester, (f, {required maxDimension}) async {
      calls++;
      if (calls == 2) throw NoSubjectException();
      return png;
    });
    await settle(tester, until: () => shows('Save all'));
    expect(store.projects.value, hasLength(2));
    expect(find.text('No clear subject'), findsOneWidget);
  });

  testWidgets('Share all sends files with distinct names', (tester) async {
    await setup();
    await pump(tester, (f, {required maxDimension}) async => png);
    await settle(tester, until: () => shows('Share all'));
    await tester.tap(find.text('Share all'));
    await settle(tester, until: () => io.shared.isNotEmpty);
    final names = io.shared.single.map((x) => x.name).toList();
    expect(names, hasLength(3));
    expect(names.toSet(), hasLength(3));
  });
}
