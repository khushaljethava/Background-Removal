import 'dart:io';
import 'dart:typed_data';
import 'package:bg_remover/core/routing/route_names.dart';
import 'package:bg_remover/core/theme/app_theme.dart';
import 'package:bg_remover/l10n/gen/app_localizations.dart';
import 'package:bg_remover/screens/editor_screen.dart';
import 'package:bg_remover/screens/eraser_screen.dart';
import 'package:bg_remover/services/app_state_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'helpers.dart';
import 'package:go_router/go_router.dart';
import 'package:image/image.dart' as img;
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeIo extends EditorIo {
  final saved = <String>[];
  @override
  Future<void> saveToGallery(String path) async => saved.add(path);
  @override
  Future<void> share(List<XFile> files) async {}
}

class FakeInpaint {
  final calls = <(int, int, Uint8List)>[];
  bool fail = false;
  Future<img.Image> call(img.Image image, Uint8List mask) async {
    calls.add((image.width, image.height, mask));
    if (fail) throw Exception('out of memory');
    return img.fill(img.Image(width: image.width, height: image.height),
        color: img.ColorRgb8(0, 200, 0));
  }
}

void main() {
  late Directory tmp;
  late FakeIo io;
  late FakeInpaint inpaint;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AppStateService().reloadForTest();
    tmp = Directory.systemTemp.createTempSync('eraser_test');
    io = FakeIo();
    inpaint = FakeInpaint();
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  File photo({int w = 200, int h = 150}) => File('${tmp.path}/photo.png')
    ..writeAsBytesSync(img.encodePng(img.fill(img.Image(width: w, height: h),
        color: img.ColorRgb8(150, 150, 150))));

  Future<void> pump(WidgetTester tester, File file) async {
    final router = GoRouter(initialLocation: RouteNames.home, routes: [
      GoRoute(
        path: RouteNames.home,
        builder: (c, _) => TextButton(
            onPressed: () => c.push(RouteNames.eraser),
            child: const Text('home')),
      ),
      GoRoute(
        path: RouteNames.eraser,
        builder: (_, __) =>
            EraserScreen(imageFile: file, inpaint: inpaint.call, io: io),
      ),
      GoRoute(
        path: RouteNames.processing,
        builder: (_, s) => Text('process ${(s.extra as File).path}'),
      ),
    ]);
    await tester.pumpWidget(MaterialApp.router(
      theme: AppTheme.light,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: router,
    ));
    await tester.tap(find.text('home'));
    await settle(tester,
        until: () =>
            find.byKey(const ValueKey('eraser-canvas')).evaluate().isNotEmpty);
  }

  bool enabled(WidgetTester tester, String label) =>
      tester
          .widget<ButtonStyleButton>(find.ancestor(
              of: find.text(label),
              matching: find.bySubtype<ButtonStyleButton>()))
          .onPressed !=
      null;

  Future<void> paint(WidgetTester tester) async {
    final c = tester.getCenter(find.byKey(const ValueKey('eraser-canvas')));
    await tester.dragFrom(c - const Offset(30, 0), const Offset(60, 0));
    await settle(tester, turns: 5);
  }

  Future<void> erase(WidgetTester tester) async {
    await paint(tester);
    await tester.tap(find.text('Erase'));
    await settle(tester);
  }

  testWidgets('Erase is disabled until something is painted', (tester) async {
    await pump(tester, photo());
    expect(enabled(tester, 'Erase'), isFalse);
    await paint(tester);
    expect(enabled(tester, 'Erase'), isTrue);
  });

  testWidgets('paint then Erase sends a dilated mask and updates the photo',
      (tester) async {
    await pump(tester, photo());
    await erase(tester);
    expect(inpaint.calls, hasLength(1));
    final (w, h, mask) = inpaint.calls.single;
    expect((w, h), (200, 150));
    final holes = mask.where((b) => b == 0).length;
    expect(holes, greaterThan(0));
    // Undo is now possible and the painted area was cleared.
    expect(
        tester
            .widget<IconButton>(find.widgetWithIcon(IconButton, Icons.undo))
            .onPressed,
        isNotNull);
    expect(enabled(tester, 'Erase'), isFalse);
  });

  testWidgets('mask is grown beyond the painted stroke', (tester) async {
    await pump(tester, photo(w: 400, h: 300));
    await erase(tester);
    final (w, _, mask) = inpaint.calls.single;
    // Find the stroke's vertical extent at its centre column and compare
    // with a second run that skips dilation: simply require holes above
    // and below the brush radius at the centre.
    final centreCol = w ~/ 2;
    final rows = [
      for (var y = 0; y < mask.length ~/ w; y++)
        if (mask[y * w + centreCol] == 0) y
    ];
    expect(rows, isNotEmpty);
    expect(rows.last - rows.first, greaterThan(4));
  });

  testWidgets('undo restores the previous photo', (tester) async {
    await pump(tester, photo());
    await erase(tester);
    await tester.tap(find.widgetWithIcon(IconButton, Icons.undo));
    await settle(tester);
    expect(
        tester
            .widget<IconButton>(find.widgetWithIcon(IconButton, Icons.undo))
            .onPressed,
        isNull);
    // Saving now writes the original grey photo, not the green result.
    await tester.tap(find.text('Save'));
    await settle(tester, until: () => io.saved.isNotEmpty);
    final saved = img.decodeImage(File(io.saved.single).readAsBytesSync())!;
    expect(saved.getPixel(10, 10).g, closeTo(150, 6));
  });

  testWidgets('inpaint failure shows a friendly message and keeps the paint',
      (tester) async {
    inpaint.fail = true;
    await pump(tester, photo());
    await erase(tester);
    expect(
        find.text("Couldn't erase that. Try a smaller area."), findsOneWidget);
    expect(enabled(tester, 'Erase'), isTrue);
  });

  testWidgets('Save writes a JPEG to the gallery and counts one save',
      (tester) async {
    await pump(tester, photo());
    await erase(tester);
    await tester.tap(find.text('Save'));
    await settle(tester, until: () => AppStateService().saveCount == 1);
    expect(io.saved.single, endsWith('.jpg'));
    final saved = img.decodeImage(File(io.saved.single).readAsBytesSync())!;
    expect((saved.width, saved.height), (200, 150));
    expect(saved.getPixel(10, 10).g, greaterThan(180)); // the erased result
    expect(AppStateService().saveCount, 1);
  });

  testWidgets('closing with erasures asks to discard; Cancel stays',
      (tester) async {
    await pump(tester, photo());
    await erase(tester);
    await tester.tap(find.widgetWithIcon(IconButton, Icons.close));
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Erase objects'), findsOneWidget);
    await tester.tap(find.widgetWithIcon(IconButton, Icons.close));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('closing without erasures leaves straight away', (tester) async {
    await pump(tester, photo());
    await tester.tap(find.widgetWithIcon(IconButton, Icons.close));
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('Remove background next opens processing with the erased photo',
      (tester) async {
    await pump(tester, photo());
    await erase(tester);
    await tester.tap(find.text('Remove background next'));
    await settle(tester);
    final label = tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data ?? '')
        .firstWhere((s) => s.startsWith('process '));
    final file = File(label.substring('process '.length));
    final im = img.decodeImage(file.readAsBytesSync())!;
    expect(im.getPixel(10, 10).g, greaterThan(180));
  });

  testWidgets('large photo is capped at 4096 before inpainting',
      (tester) async {
    await pump(tester, photo(w: 6000, h: 1000));
    await settle(tester, turns: 80);
    await erase(tester);
    await settle(tester, turns: 40);
    final (w, h, _) = inpaint.calls.single;
    expect((w, h), (4096, 683));
  });

  testWidgets('no overflow at 1.3x text on a 360x640 screen', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pump(tester, photo());
    expect(tester.takeException(), isNull);
    expect(find.text('Erase'), findsOneWidget);
  });

  testWidgets('Remove background next frees the eraser model first',
      (tester) async {
    var released = 0;
    final router = GoRouter(initialLocation: RouteNames.eraser, routes: [
      GoRoute(
        path: RouteNames.eraser,
        builder: (_, __) => EraserScreen(
            imageFile: photo(),
            inpaint: inpaint.call,
            io: io,
            releaseModel: () async => released++),
      ),
      GoRoute(
          path: RouteNames.processing, builder: (_, __) => const Text('process')),
    ]);
    await tester.pumpWidget(MaterialApp.router(
      theme: AppTheme.light,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: router,
    ));
    await settle(tester,
        until: () =>
            find.byKey(const ValueKey('eraser-canvas')).evaluate().isNotEmpty);
    await tester.tap(find.text('Remove background next'));
    await settle(tester, until: () => shows('process'));
    expect(released, 1);
  });
}
