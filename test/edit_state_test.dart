import 'package:bg_remover/editor/edit_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const base = EditState(cutoutPath: '/p/cutout.png');

  test('JSON round-trip keeps every field, including extra layers', () {
    const s = EditState(
      cutoutPath: '/p/cutout_2.png',
      background: BackgroundLayer(
          kind: BackgroundKind.photo,
          color: 0xFF112233,
          gradientIndex: 3,
          photoPath: '/p/bg.jpg'),
      subject: SubjectLayer(
          scale: 1.5,
          dx: 0.1,
          dy: -0.2,
          shadow: true,
          outline: true,
          outlineColor: 0xFFFF0000),
      extraLayers: [
        {'type': 'text', 'value': 'Hi'}
      ],
    );
    expect(EditState.fromJson(s.toJson()), s);
  });

  test('pushing an equal state adds no undo step', () {
    final h = EditHistory(base);
    h.push(base.copyWith());
    expect(h.canUndo, isFalse);
  });

  test('undo walks back through pushed states', () {
    final h = EditHistory(base);
    final b = base.copyWith(
        background: const BackgroundLayer(kind: BackgroundKind.color));
    final c = b.copyWith(subject: const SubjectLayer(shadow: true));
    h.push(b);
    h.push(c);
    h.undo();
    expect(h.current, b);
    h.undo();
    expect(h.current, base);
    expect(h.canUndo, isFalse);
  });

  test('replaceCurrent changes state without an undo step', () {
    final h = EditHistory(base);
    h.replaceCurrent(base.copyWith(subject: const SubjectLayer(scale: 2)));
    expect(h.current.subject.scale, 2);
    expect(h.canUndo, isFalse);
  });

  test('history keeps at most maxSteps undo steps', () {
    final h = EditHistory(base);
    for (var i = 1; i <= EditHistory.maxSteps + 1; i++) {
      h.push(base.copyWith(subject: SubjectLayer(scale: 1 + i / 100)));
    }
    var undos = 0;
    while (h.canUndo) {
      h.undo();
      undos++;
    }
    expect(undos, EditHistory.maxSteps);
    expect(h.current.subject.scale, closeTo(1.01, 1e-9));
  });

  test('outline colour: white on none, dark on white, explicit wins', () {
    expect(outlineColorFor(base), 0xFFFFFFFF);
    final onWhite = base.copyWith(
        background: const BackgroundLayer(
            kind: BackgroundKind.color, color: 0xFFFFFFFF));
    expect(outlineColorFor(onWhite), 0xFF222222);
    final explicit = onWhite.copyWith(
        subject: const SubjectLayer(outline: true, outlineColor: 0xFF00FF00));
    expect(outlineColorFor(explicit), 0xFF00FF00);
  });

  test('isTransformed', () {
    expect(base.isTransformed, isFalse);
    expect(base.copyWith(subject: const SubjectLayer(dx: 0.1)).isTransformed,
        isTrue);
  });
}
