import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'core/app_info.dart';
import 'l10n/gen/app_localizations.dart';
import 'core/theme/app_theme.dart';
import 'app/router.dart';
import 'services/admob_service.dart';
import 'services/app_state_service.dart';
import 'services/history_service.dart';
import 'services/incoming_share.dart';
import 'services/onnx_inference_service.dart';
import 'services/pro_service.dart';
import 'services/project_store.dart';

/// AdMob App ID: ca-app-pub-1875938045281064~1329775291
///
/// IMPORTANT: You must add this App ID to your platform configurations:
///
/// Android - android/app/src/main/AndroidManifest.xml:
/// <meta-data
///   android:name="com.google.android.gms.ads.APPLICATION_ID"
///   android:value="ca-app-pub-1875938045281064~1329775291" />
///
/// iOS - ios/Runner/Info.plist:
/// <key>GADApplicationIdentifier</key>
/// <string>ca-app-pub-1875938045281064~1329775291</string>

void main() async {
  final widgetsBinding = WidgetsFlutterBinding.ensureInitialized();

  // Keep native splash visible until we're ready
  FlutterNativeSplash.preserve(widgetsBinding: widgetsBinding);

  // Initialize persistent state (fast, ~50ms)
  await AppStateService().init();

  // Initialize AdMob in background — don't block app startup
  AdMobService().initialize();

  // Load history index in background
  HistoryService().load();

  // Projects (imports v1 history + favourites on first run)
  ProjectStore.instance.load(legacyFavorites: AppStateService().favoriteIds);

  // Warm up the on-device remover so the first photo is quick
  OnnxInferenceService().initSession().catchError(
      (Object e) => debugPrint('Remover warm-up failed: $e'));

  // Images shared into the app wait here until the user is past onboarding
  IncomingShare.instance.start();

  // Store connection for the "Remove ads" purchase (background)
  ProService().init();

  // Set preferred orientations
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  // System UI overlay style — will be updated per-theme by AppBar's systemOverlayStyle

  runApp(const BackgroundRemoverApp());
}

/// App root: theme mode, localization, router.
class BackgroundRemoverApp extends StatefulWidget {
  const BackgroundRemoverApp({super.key});

  @override
  State<BackgroundRemoverApp> createState() => _BackgroundRemoverAppState();
}

class _BackgroundRemoverAppState extends State<BackgroundRemoverApp> {
  final _router =
      buildRouter(onboardingDone: AppStateService().isOnboardingDone);

  @override
  void initState() {
    super.initState();
    FlutterNativeSplash.remove();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppStateService.themeModeNotifier,
      builder: (_, themeMode, __) {
        final mode = themeMode == 'light'
            ? ThemeMode.light
            : themeMode == 'dark'
                ? ThemeMode.dark
                : ThemeMode.system;
        return MaterialApp.router(
          title: kAppName,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: mode,
          routerConfig: _router,
        );
      },
    );
  }
}
