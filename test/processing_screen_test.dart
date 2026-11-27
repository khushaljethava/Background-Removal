import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:bg_remover/core/routing/route_names.dart';
import 'package:bg_remover/core/theme/app_theme.dart';
import 'package:bg_remover/l10n/gen/app_localizations.dart';
import 'package:bg_remover/screens/processing_screen.dart';
import 'package:bg_remover/services/app_state_service.dart';
import 'package:bg_remover/services/image_processing_service.dart';
import 'package:bg_remover/services/project_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Directory tmp;
  late ProjectStore store;
  late File photo;
  final cutout = Uint8List.fromList([1, 2, 3]);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AppStateService().reloadForTest();
    tmp = Directory.systemTemp.createTempSync('proc_test');
    store = ProjectStore.forRoot(Directory('${tmp.path}/projects'));
    await store.load();
    photo = File('${tmp.path}/photo.jpg')..writeAsBytesSync([9]);
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  /// Home → push processing, so Cancel has somewhere to go back to.
  Future<void> pump(WidgetTester tester, RemoveBg removeBg) async {
    final router = GoRouter(initialLocation: RouteNames.home, routes: [
      GoRoute(
        path: RouteNames.home,
        builder: (c, _) => TextButton(
            onPressed: () => c.push(RouteNames.processing),
            child: const Text('home')),
      ),
      GoRoute(
        path: RouteNames.processing,
        builder: (_, __) => ProcessingScreen(
            imageFile: photo, removeBg: removeBg, store: store),
      ),
      GoRoute(
        path: '${RouteNames.editor}/:id',
        builder: (_, s) => Text('editor ${s.pathParameters['id']}'),
      ),
    ]);
    await tester.pumpWidget(MaterialApp.router(
      theme: AppTheme.light,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: router,
    ));
    await tester.tap(find.text('home'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  /// Lets real file IO in the store finish, then settles frames.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('success saves a project and opens the editor', (tester) async {
    await pump(tester, (f, {required maxDimension}) async => cutout);
    await settle(tester);
    expect(store.projects.value, hasLength(1));
    expect(find.text('editor ${store.projects.value.single.id}'),
        findsOneWidget);
  });

  testWidgets('no subject shows friendly message and saves nothing',
      (tester) async {
    await pump(tester,
        (f, {required maxDimension}) async => throw NoSubjectException());
    await settle(tester);
    expect(find.text("We couldn't find a clear subject"), findsOneWidget);
    expect(find.text('Try another photo'), findsOneWidget);
    expect(store.projects.value, isEmpty);
  });

  testWidgets('error offers Try a smaller version which retries at 2048',
      (tester) async {
    final dims = <int>[];
    await pump(tester, (f, {required maxDimension}) async {
      dims.add(maxDimension);
      if (dims.length == 1) throw Exception('out of memory');
      return cutout;
    });
    await settle(tester);
    expect(dims, [4096]);
    expect(find.text('Try again'), findsOneWidget);
    await tester.tap(find.text('Try a smaller version'));
    await settle(tester);
    expect(dims, [4096, 2048]);
    expect(store.projects.value, hasLength(1));
  });

  testWidgets('cancel before completion saves nothing and does not navigate',
      (tester) async {
    final gate = Completer<Uint8List>();
    await pump(tester, (f, {required maxDimension}) => gate.future);
    await tester.tap(find.text('Cancel'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('home'), findsOneWidget);
    gate.complete(cutout);
    await settle(tester);
    expect(store.projects.value, isEmpty);
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('no technical words on screen', (tester) async {
    final gate = Completer<Uint8List>();
    await pump(tester, (f, {required maxDimension}) => gate.future);
    expect(find.text('Removing background…'), findsOneWidget);
    expect(find.text('Happening on your phone'), findsOneWidget);
    expect(
        find.textContaining(RegExp('ONNX|model|inference|neural|latency',
            caseSensitive: false)),
        findsNothing);
    gate.complete(cutout);
    await settle(tester);
  });
}
