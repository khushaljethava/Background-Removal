import 'dart:io';
import 'dart:typed_data';
import 'package:bg_remover/core/routing/route_names.dart';
import 'package:bg_remover/core/theme/app_theme.dart';
import 'package:bg_remover/l10n/gen/app_localizations.dart';
import 'package:bg_remover/screens/projects_screen.dart';
import 'package:bg_remover/services/project_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  late Directory tmp;
  late ProjectStore store;

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('projects_test');
    store = ProjectStore.forRoot(Directory('${tmp.path}/projects'));
    await store.load();
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<List<Project>> addProjects(WidgetTester tester, int n) async {
    final out = <Project>[];
    await tester.runAsync(() async {
      for (var i = 0; i < n; i++) {
        final src = File('${tmp.path}/p$i.jpg')..writeAsBytesSync([i]);
        out.add(await store.add(
            original: src, cutoutPng: Uint8List.fromList([1, 2, 3])));
      }
    });
    return out;
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(
          () => Future.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> pump(WidgetTester tester) async {
    final router = GoRouter(initialLocation: RouteNames.projects, routes: [
      GoRoute(
          path: RouteNames.projects,
          builder: (_, __) => ProjectsScreen(store: store)),
      GoRoute(
          path: '${RouteNames.editor}/:id',
          builder: (_, s) => Text('editor ${s.pathParameters['id']}')),
    ]);
    await tester.pumpWidget(MaterialApp.router(
      theme: AppTheme.light,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: router,
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('empty state', (tester) async {
    await pump(tester);
    expect(find.text('No projects yet. Your cut-outs will show up here.'),
        findsOneWidget);
  });

  testWidgets('Favourites filter shows only favourites', (tester) async {
    final ps = await addProjects(tester, 3);
    await tester.runAsync(() => store.setFavorite(ps[1].id, true));
    await pump(tester);
    expect(find.byKey(ValueKey('project-${ps[0].id}')), findsOneWidget);
    await tester.tap(find.text('Favourites'));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('project-${ps[1].id}')), findsOneWidget);
    expect(find.byKey(ValueKey('project-${ps[0].id}')), findsNothing);
  });

  testWidgets('favourites filter has its own empty state', (tester) async {
    await addProjects(tester, 1);
    await pump(tester);
    await tester.tap(find.text('Favourites'));
    await tester.pumpAndSettle();
    expect(find.text('No favourites yet'), findsOneWidget);
  });

  testWidgets('multi-select delete removes two after confirming',
      (tester) async {
    final ps = await addProjects(tester, 3);
    await pump(tester);
    await tester.longPress(find.byKey(ValueKey('project-${ps[0].id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('project-${ps[1].id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete (2)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await settle(tester);
    expect(store.projects.value.map((p) => p.id), [ps[2].id]);
  });

  testWidgets('tap opens the editor', (tester) async {
    final ps = await addProjects(tester, 1);
    await pump(tester);
    await tester.tap(find.byKey(ValueKey('project-${ps[0].id}')));
    await tester.pumpAndSettle();
    expect(find.text('editor ${ps[0].id}'), findsOneWidget);
  });
}
