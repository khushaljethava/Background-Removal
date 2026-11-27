import 'dart:io';
import 'package:bg_remover/core/theme/app_theme.dart';
import 'package:bg_remover/l10n/gen/app_localizations.dart';
import 'package:bg_remover/screens/home_screen.dart';
import 'package:bg_remover/screens/settings_screen.dart';
import 'package:bg_remover/services/app_state_service.dart';
import 'package:bg_remover/services/project_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<PackageInfo> fakeInfo() async => PackageInfo(
    appName: 'x',
    packageName: 'com.app.bg_remover',
    version: '2.0.0',
    buildNumber: '12');

Widget app(Widget home) => MaterialApp(
      theme: AppTheme.light,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: home,
    );

void main() {
  Future<void> prefs([Map<String, Object> values = const {}]) async {
    SharedPreferences.setMockInitialValues(values);
    await AppStateService().reloadForTest();
  }

  testWidgets('shows the version from package info', (tester) async {
    await prefs();
    await tester.pumpWidget(app(const SettingsScreen(packageInfo: fakeInfo)));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('2.0.0 (12)'), 200);
    expect(find.text('2.0.0 (12)'), findsOneWidget);
  });

  testWidgets('no technical rows', (tester) async {
    await prefs();
    await tester.pumpWidget(app(const SettingsScreen(packageInfo: fakeInfo)));
    await tester.pumpAndSettle();
    expect(
        find.textContaining(
            RegExp('ONNX|model|runtime|input shape', caseSensitive: false)),
        findsNothing);
  });

  testWidgets('store unavailable shows a message, not a dead button',
      (tester) async {
    await prefs();
    await tester.pumpWidget(app(const SettingsScreen(packageInfo: fakeInfo)));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
        find.text("The store isn't available right now. Try again later."),
        200);
    expect(find.text("The store isn't available right now. Try again later."),
        findsOneWidget);
  });

  testWidgets('privacy section is honest about ads', (tester) async {
    await prefs();
    await tester.pumpWidget(app(const SettingsScreen(packageInfo: fakeInfo)));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
        find.text('Ads by Google AdMob in the free version'), 200);
    expect(find.text('Your photos never leave your phone'), findsOneWidget);
  });

  testWidgets('an updated v1 Pro user sees ads removed and no Home banner',
      (tester) async {
    await prefs({'is_pro': true});
    await tester.pumpWidget(app(const SettingsScreen(packageInfo: fakeInfo)));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Ads removed. Thank you!'), 200);
    expect(find.text('Ads removed. Thank you!'), findsOneWidget);

    final tmp = Directory.systemTemp.createTempSync('settings_home');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final store = ProjectStore.forRoot(Directory('${tmp.path}/p'));
    await tester.runAsync(store.load);
    await tester.pumpWidget(app(HomeScreen(store: store)));
    await tester.pumpAndSettle();
    expect(find.byType(AdWidget), findsNothing);
  });
}
