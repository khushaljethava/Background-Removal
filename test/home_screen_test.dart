import 'dart:io';
import 'dart:typed_data';
import 'package:bg_remover/core/routing/route_names.dart';
import 'package:bg_remover/core/theme/app_theme.dart';
import 'package:bg_remover/l10n/gen/app_localizations.dart';
import 'package:bg_remover/screens/home_screen.dart';
import 'package:bg_remover/services/photo_picker.dart';
import 'package:bg_remover/services/project_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

class FakePicker extends PhotoPicker {
  final List<File> files;
  const FakePicker(this.files);
  @override
  Future<File?> pickPhoto(ImageSource source) async =>
      files.isEmpty ? null : files.first;
  @override
  Future<List<File>> pickPhotos() async => files;
  @override
  Future<File?> retrieveLostPhoto() async => null;
}

void main() {
  late Directory tmp;
  late ProjectStore store;

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('home_test');
    store = ProjectStore.forRoot(Directory('${tmp.path}/projects'));
    await store.load();
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<void> pump(WidgetTester tester,
      {List<File> picked = const [], double textScale = 1}) async {
    final router = GoRouter(initialLocation: RouteNames.home, routes: [
      GoRoute(
          path: RouteNames.home,
          builder: (_, __) => HomeScreen(
              picker: FakePicker(picked),
              store: store,
              banner: const SizedBox.shrink())),
      GoRoute(
          path: RouteNames.processing,
          builder: (_, s) => Text('process ${(s.extra as File).path}')),
      GoRoute(
          path: RouteNames.batch,
          builder: (_, s) => Text('batch ${(s.extra as List).length}')),
      GoRoute(
          path: RouteNames.eraser,
          builder: (_, s) => Text('eraser ${(s.extra as File).path}')),
      GoRoute(
          path: '${RouteNames.editor}/:id',
          builder: (_, s) => Text('editor ${s.pathParameters['id']}')),
    ]);
    await tester.pumpWidget(MaterialApp.router(
      theme: AppTheme.light,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<Project> addProject() async {
    final src = File('${tmp.path}/p.jpg')..writeAsBytesSync([1]);
    final png = Uint8List.fromList(
        img.encodePng(img.Image(width: 4, height: 4, numChannels: 4)));
    return store.add(original: src, cutoutPng: png);
  }

  testWidgets('shows headline and privacy line', (tester) async {
    await pump(tester);
    expect(find.text('Remove backgrounds. Privately.'), findsOneWidget);
    expect(find.text('Photos never leave your phone · works offline'),
        findsOneWidget);
  });

  testWidgets('Choose a photo opens processing', (tester) async {
    await pump(tester, picked: [File('/x/one.jpg')]);
    await tester.tap(find.text('Choose a photo'));
    await tester.pumpAndSettle();
    expect(find.text('process /x/one.jpg'), findsOneWidget);
  });

  testWidgets('Several with two photos opens batch', (tester) async {
    await pump(tester, picked: [File('/a.jpg'), File('/b.jpg')]);
    await tester.tap(find.text('Several'));
    await tester.pumpAndSettle();
    expect(find.text('batch 2'), findsOneWidget);
  });

  testWidgets('Recent hides when empty and shows saved projects',
      (tester) async {
    await pump(tester);
    expect(find.text('Recent'), findsNothing);
    late Project p;
    await tester.runAsync(() async => p = await addProject());
    await tester.pumpAndSettle();
    expect(find.text('Recent'), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('recent-${p.id}')));
    await tester.pumpAndSettle();
    expect(find.text('editor ${p.id}'), findsOneWidget);
  });

  testWidgets('no overflow at 1.3x text on a small phone', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pump(tester, textScale: 1.3);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no technical words on screen', (tester) async {
    await pump(tester);
    expect(
        find.textContaining(
            RegExp('ONNX|model|inference|neural', caseSensitive: false)),
        findsNothing);
  });

  testWidgets('Erase objects opens the eraser with the picked photo',
      (tester) async {
    await pump(tester, picked: [File('/x/messy.jpg')]);
    await tester.tap(find.text('Erase objects'));
    await tester.pumpAndSettle();
    expect(find.text('eraser /x/messy.jpg'), findsOneWidget);
  });
}
