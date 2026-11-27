import 'package:flutter_test/flutter_test.dart';

/// Lets real async work (file IO, isolates) run inside a widget test.
/// With [until], keeps going until it holds (cap ~20 s) so tests don't depend
/// on machine speed; then pumps a few more frames to let the UI catch up.
Future<void> settle(WidgetTester tester,
    {int turns = 30, bool Function()? until}) async {
  final max = until == null ? turns : 2000;
  for (var i = 0; i < max; i++) {
    if (until != null && until()) break;
    await tester
        .runAsync(() => Future.delayed(const Duration(milliseconds: 10)));
    await tester.pump(const Duration(milliseconds: 50));
  }
  if (until != null) {
    for (var i = 0; i < 5; i++) {
      await tester
          .runAsync(() => Future.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 50));
    }
  }
}

bool shows(String text) => find.text(text).evaluate().isNotEmpty;
