import 'dart:io';
import 'dart:typed_data';
import 'package:bg_remover/core/routing/route_names.dart';
import 'package:bg_remover/core/theme/app_theme.dart';
import 'package:bg_remover/editor/composition_painter.dart';
import 'package:bg_remover/editor/edit_state.dart';
import 'package:bg_remover/l10n/gen/app_localizations.dart';
import 'package:bg_remover/screens/editor_screen.dart';
import 'package:bg_remover/services/app_state_service.dart';
import 'package:bg_remover/services/project_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'helpers.dart';
import 'package:go_router/go_router.dart';
import 'package:image/image.dart' as img;
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeIo extends EditorIo {
  final saved = <String>[];
  final shared = <List<XFile>>[];
  bool failSave = false;

  @override
  Future<void> saveToGallery(String path) async {
    if (failSave) throw Exception('permission denied');
    saved.add(path);
  }

  @override
  Future<void> share(List<XFile> files) async => shared.add(files);

  @override
  Future<void> copyPng(Uint8List png) async {}

  @override
  Future<File?> pickBackgroundPhoto() async => null;
}

void main() {
  late Directory tmp;
  late ProjectStore store;
  late Project project;
  late FakeIo io;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AppStateService().reloadForTest();
    tmp = Directory.systemTemp.createTempSync('editor_test');
    store = ProjectStore.forRoot(Directory('${tmp.path}/projects'));
    await store.load();
    final cut = img.Image(width: 100, height: 50, numChannels: 4);
    img.fillRect(cut,
        x1: 40, y1: 15, x2: 59, y2: 34, color: img.ColorRgba8(255, 0, 0, 255));
    final orig = File('${tmp.path}/orig.png')
      ..writeAsBytesSync(img.encodePng(img.Image(width: 100, height: 50)));
    project = await store.add(
        original: orig, cutoutPng: Uint8List.fromList(img.encodePng(cut)));
    io = FakeIo();
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<void> pump(WidgetTester tester) async {
    final router = GoRouter(
      initialLocation: RouteNames.editorFor(project.id),
      routes: [
        GoRoute(path: RouteNames.home, builder: (_, __) => const Text('home')),
        GoRoute(
          path: '${RouteNames.editor}/:id',
          builder: (_, s) => EditorScreen(
              projectId: s.pathParameters['id']!, io: io, store: store),
        ),
      ],
    );
    await tester.pumpWidget(MaterialApp.router(
      theme: AppTheme.light,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: router,
    ));
    await settle(tester,
        until: () => find
            .byWidgetPredicate(
                (w) => w is CustomPaint && w.painter is CompositionPainter)
            .evaluate()
            .isNotEmpty);
  }

  EditState shown(WidgetTester tester) {
    final paint = tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .firstWhere((c) => c.painter is CompositionPainter);
    return (paint.painter! as CompositionPainter).state;
  }

  bool undoEnabled(WidgetTester tester) =>
      tester
          .widget<IconButton>(find.widgetWithIcon(IconButton, Icons.undo))
          .onPressed !=
      null;

  Future<void> chooseBackground(WidgetTester tester, String key) async {
    await tester.tap(find.text('Background'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey(key)));
    await settle(tester);
  }

  img.Image decodeSaved() =>
      img.decodeImage(File(io.saved.last).readAsBytesSync())!;

  testWidgets('tapping the preview does not enable undo', (tester) async {
    await pump(tester);
    expect(undoEnabled(tester), isFalse);
    await tester.tap(find.byKey(const ValueKey('editor-preview')));
    await settle(tester, turns: 5);
    expect(undoEnabled(tester), isFalse);
  });

  testWidgets('choosing Black background then undo returns to transparent',
      (tester) async {
    await pump(tester);
    await chooseBackground(tester, 'bg-black');
    expect(shown(tester).background.kind, BackgroundKind.color);
    expect(undoEnabled(tester), isTrue);
    await tester.tap(find.widgetWithIcon(IconButton, Icons.undo));
    await settle(tester, turns: 5);
    expect(shown(tester).background.kind, BackgroundKind.none);
  });

  testWidgets('Save writes PNG by default and calls the gallery once',
      (tester) async {
    await pump(tester);
    await tester.tap(find.text('Save'));
    await settle(tester, until: () => AppStateService().saveCount == 1);
    expect(io.saved, hasLength(1));
    expect(io.saved.single, endsWith('.png'));
    final out = decodeSaved();
    expect((out.width, out.height), (100, 50));
    expect(out.getPixel(0, 0).a, 0);
    expect(AppStateService().saveCount, 1);
  });

  testWidgets('Sizes → Instagram saves a 1080x1080 image with the background',
      (tester) async {
    await pump(tester);
    await chooseBackground(tester, 'bg-black');
    await tester.tap(find.text('Sizes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Instagram'));
    await settle(tester, until: () => io.saved.isNotEmpty);
    final out = decodeSaved();
    expect((out.width, out.height), (1080, 1080));
    expect(out.getPixel(3, 3).r, lessThan(10)); // black, not white
  });

  testWidgets('save failure shows friendly message and does not count a save',
      (tester) async {
    io.failSave = true;
    await pump(tester);
    await tester.tap(find.text('Save'));
    await settle(tester,
        until: () => shows(
            "Couldn't save to Photos. Check the app's Photos permission."));
    expect(
        find.text(
            "Couldn't save to Photos. Check the app's Photos permission."),
        findsOneWidget);
    expect(AppStateService().saveCount, 0);
  });

  testWidgets('project without original: Blur disabled, no hold-to-compare',
      (tester) async {
    File(project.originalPath!).deleteSync();
    await pump(tester);
    expect(find.text('Hold to see original'), findsNothing);
    await tester.tap(find.text('Background'));
    await tester.pumpAndSettle();
    final blur =
        tester.widget<ChoiceChip>(find.byKey(const ValueKey('bg-blur')));
    expect(blur.onSelected, isNull);
  });

  testWidgets('hold-to-compare hint shows when the original exists',
      (tester) async {
    await pump(tester);
    expect(find.text('Hold to see original'), findsOneWidget);
  });

  testWidgets('edits survive reopening the project', (tester) async {
    await pump(tester);
    await chooseBackground(tester, 'bg-black');
    await tester.pumpWidget(const SizedBox()); // leave the editor
    await settle(tester, until: () => store.byId(project.id)!.edit != null);
    final edit = store.byId(project.id)!.edit!;
    expect(EditState.fromJson(edit).background.color, 0xFF000000);
    await pump(tester);
    expect(shown(tester).background.kind, BackgroundKind.color);
    expect(shown(tester).background.color, 0xFF000000);
  });

  testWidgets('no overflow at 1.3x text on a small phone', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pump(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('Save'), findsOneWidget);
  });
}
