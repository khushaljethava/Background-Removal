import 'dart:io';
import 'package:bg_remover/app/router.dart';
import 'package:bg_remover/core/routing/route_names.dart';
import 'package:bg_remover/core/theme/app_theme.dart';
import 'package:bg_remover/l10n/gen/app_localizations.dart';
import 'package:bg_remover/services/app_state_service.dart';
import 'package:bg_remover/services/incoming_share.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget page(String name) => Scaffold(body: Center(child: Text('page:$name')));

Future<void> pumpApp(WidgetTester tester, {required bool onboardingDone}) async {
  final router = buildRouter(onboardingDone: onboardingDone, testScreens: {
    RouteNames.home: (_) => page('home'),
    RouteNames.projects: (_) => page('projects'),
    RouteNames.settings: (_) => page('settings'),
    RouteNames.processing: (s) => page('process ${(s.extra as File).path}'),
    RouteNames.batch: (s) => page('batch ${(s.extra as List).length}'),
    RouteNames.eraser: (s) => page('eraser'),
  });
  await tester.pumpWidget(MaterialApp.router(
    theme: AppTheme.light,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    routerConfig: router,
  ));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() async {
    IncomingShare.instance.pending.value = const [];
  });

  Future<void> prefs({required bool onboardingDone}) async {
    SharedPreferences.setMockInitialValues(
        {'onboarding_done': onboardingDone});
    final s = AppStateService();
    await s.reloadForTest();
  }

  testWidgets('shell shows Home, Projects, Settings and no Tips',
      (tester) async {
    await prefs(onboardingDone: true);
    await pumpApp(tester, onboardingDone: true);
    final bar = find.byType(NavigationBar);
    expect(bar, findsOneWidget);
    for (final label in ['Home', 'Projects', 'Settings']) {
      expect(find.descendant(of: bar, matching: find.text(label)),
          findsOneWidget);
    }
    expect(find.text('Tips'), findsNothing);
    expect(find.text('page:home'), findsOneWidget);
  });

  testWidgets('bottom bar stays visible on Projects and highlights it',
      (tester) async {
    await prefs(onboardingDone: true);
    await pumpApp(tester, onboardingDone: true);
    await tester.tap(find.text('Projects'));
    await tester.pumpAndSettle();
    expect(find.text('page:projects'), findsOneWidget);
    final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(bar.selectedIndex, 1);
  });

  testWidgets('first launch shows onboarding; Skip lands on Home',
      (tester) async {
    await prefs(onboardingDone: false);
    await pumpApp(tester, onboardingDone: false);
    expect(find.text('Remove backgrounds. Privately.'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.text('page:home'), findsOneWidget);
    expect(AppStateService().isOnboardingDone, isTrue);
  });

  testWidgets('shared image queued before onboarding opens after Skip',
      (tester) async {
    await prefs(onboardingDone: false);
    IncomingShare.instance.pending.value = [File('/tmp/shared.jpg')];
    await pumpApp(tester, onboardingDone: false);
    expect(find.textContaining('page:process'), findsNothing);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.text('page:process /tmp/shared.jpg'), findsOneWidget);
    expect(IncomingShare.instance.pending.value, isEmpty);
  });

  testWidgets('several shared images open batch', (tester) async {
    await prefs(onboardingDone: true);
    IncomingShare.instance.pending.value = [File('/a.jpg'), File('/b.jpg')];
    await pumpApp(tester, onboardingDone: true);
    expect(find.text('page:batch 2'), findsOneWidget);
  });

  testWidgets('eraser route is full-screen (no bottom bar)', (tester) async {
    await prefs(onboardingDone: true);
    await pumpApp(tester, onboardingDone: true);
    final ctx = tester.element(find.text('page:home'));
    GoRouter.of(ctx).push(RouteNames.eraser, extra: File('/a.jpg'));
    await tester.pumpAndSettle();
    expect(find.text('page:eraser'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });
}
