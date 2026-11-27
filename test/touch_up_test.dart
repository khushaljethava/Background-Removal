import 'dart:typed_data';
import 'package:bg_remover/core/theme/app_theme.dart';
import 'package:bg_remover/l10n/gen/app_localizations.dart';
import 'package:bg_remover/screens/touch_up_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  final opaque = Uint8List.fromList(img.encodePng(img.fill(
      img.Image(width: 100, height: 100, numChannels: 4),
      color: img.ColorRgba8(0, 0, 255, 255))));

  Future<void> settle(WidgetTester tester, {int turns = 30}) async {
    for (var i = 0; i < turns; i++) {
      await tester.runAsync(
          () => Future.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// Opens the touch-up screen and returns a getter for what it popped.
  Future<Object? Function()> open(WidgetTester tester) async {
    Object? result = 'not popped';
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            result = await Navigator.of(context).push<Uint8List>(
                MaterialPageRoute(
                    builder: (_) => TouchUpScreen(cutoutPng: opaque)));
          },
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await settle(tester);
    return () => result;
  }

  testWidgets('Done without changes pops null', (tester) async {
    final result = await open(tester);
    await tester.tap(find.text('Done'));
    await settle(tester);
    expect(result(), isNull);
  });

  testWidgets('one erase stroke then Done clears alpha under the stroke',
      (tester) async {
    final result = await open(tester);
    expect(find.text('Erase'), findsOneWidget);
    expect(find.text('Restore'), findsOneWidget);
    final canvas = tester.getCenter(find.byKey(const ValueKey('touch-up-canvas')));
    await tester.dragFrom(canvas - const Offset(40, 0), const Offset(80, 0));
    await settle(tester);
    await tester.tap(find.text('Done'));
    await settle(tester);
    final png = result();
    expect(png, isA<Uint8List>());
    final out = img.decodePng(png! as Uint8List)!;
    expect(out.getPixel(50, 50).a, 0);
    expect(out.getPixel(50, 5).a, 255);
  });
}
