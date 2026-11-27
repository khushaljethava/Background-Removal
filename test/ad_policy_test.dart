import 'package:bg_remover/services/ad_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  bool show(int n, {bool first = false, bool pro = false}) =>
      shouldShowInterstitial(saveCount: n, isFirstSession: first, isPro: pro);

  test('every 3rd save', () {
    expect(show(0), isFalse);
    expect(show(2), isFalse);
    expect(show(3), isTrue);
    expect(show(4), isFalse);
    expect(show(6), isTrue);
  });
  test('never for Pro', () => expect(show(3, pro: true), isFalse));
  test('never in the first session',
      () => expect(show(3, first: true), isFalse));
}
