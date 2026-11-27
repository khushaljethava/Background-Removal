import 'dart:io';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../core/routing/app_router.dart' show ProcessingArgs, ResultScreenArgs;
import '../core/routing/route_names.dart';
import '../screens/batch_processing_screen.dart';
import '../screens/history_screen.dart';
import '../screens/home_screen.dart';
import '../screens/onboarding_screen.dart';
import '../screens/processing_screen.dart';
import '../screens/result_screen.dart';
import '../screens/settings_screen.dart';
import '../services/app_state_service.dart';
import '../services/photo_picker.dart';
import '../services/project_store.dart';
import 'shell.dart';

typedef ScreenBuilder = Widget Function(GoRouterState state);

/// App routes: onboarding, a bottom-bar shell (Home · Projects · Settings)
/// and full-screen flows pushed on top of it.
///
/// [testScreens] replaces a route's screen by path (tests only).
GoRouter buildRouter({
  required bool onboardingDone,
  Map<String, ScreenBuilder> testScreens = const {},
}) {
  Widget screen(String path, GoRouterState s, ScreenBuilder real) =>
      (testScreens[path] ?? real)(s);

  GoRoute tab(String path, ScreenBuilder real) => GoRoute(
      path: path,
      pageBuilder: (c, s) => NoTransitionPage(child: screen(path, s, real)));

  return GoRouter(
    initialLocation: onboardingDone ? RouteNames.home : RouteNames.onboarding,
    redirect: (context, state) {
      final done = AppStateService().isOnboardingDone;
      final atOnboarding = state.matchedLocation == RouteNames.onboarding;
      if (!done && !atOnboarding) return RouteNames.onboarding;
      if (done && atOnboarding) return RouteNames.home;
      return null;
    },
    routes: [
      GoRoute(
        path: RouteNames.onboarding,
        builder: (context, state) => OnboardingScreen(
          onSkip: () async {
            await AppStateService().setOnboardingDone();
            if (context.mounted) context.go(RouteNames.home);
          },
          onChoosePhoto: () async {
            await AppStateService().setOnboardingDone();
            final file =
                await const PhotoPicker().pickPhoto(ImageSource.gallery);
            if (!context.mounted) return;
            context.go(RouteNames.home);
            if (file != null) {
              GoRouter.of(context).push(RouteNames.processing, extra: file);
            }
          },
        ),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(routes: [
            tab(RouteNames.home, (_) => const HomeScreen()),
          ]),
          StatefulShellBranch(routes: [
            tab(RouteNames.projects, (_) => const HistoryScreen()),
          ]),
          StatefulShellBranch(routes: [
            tab(RouteNames.settings, (_) => const SettingsScreen()),
          ]),
        ],
      ),
      GoRoute(
        path: RouteNames.processing,
        builder: (c, s) => screen(RouteNames.processing, s, (s) {
          final extra = s.extra;
          final args =
              extra is ProcessingArgs ? extra : ProcessingArgs(extra as File);
          return ProcessingScreen(
              imageFile: args.imageFile, maxDimension: args.maxDimension);
        }),
      ),
      GoRoute(
        path: '${RouteNames.editor}/:projectId',
        builder: (c, s) => screen(RouteNames.editor, s, (s) {
          // Interim: v1 result screen until the layered editor lands.
          final p = ProjectStore.instance.byId(s.pathParameters['projectId']!);
          if (p == null) return const Scaffold(body: SizedBox.shrink());
          return ResultScreen(
            originalFile: File(p.originalPath ?? ''),
            resultPngBytes: File(p.cutoutPath).readAsBytesSync(),
          );
        }),
      ),
      GoRoute(
        path: RouteNames.result,
        builder: (c, s) => screen(RouteNames.result, s, (s) {
          final args = s.extra as ResultScreenArgs;
          return ResultScreen(
            originalFile: args.originalFile,
            resultPngBytes: args.resultPngBytes,
            processingTimeMs: args.processingTimeMs,
          );
        }),
      ),
      GoRoute(
        path: RouteNames.batch,
        builder: (c, s) => screen(RouteNames.batch, s,
            (s) => BatchProcessingScreen(imageFiles: s.extra as List<File>)),
      ),
    ],
  );
}
