import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motive/am_easing.dart';

void main() {
  test('reads and writes AM cubicBezier values', () {
    const ease = 'cubicBezier 0.42 0.0 0.58 1.0';
    final b = AmBezier.tryParse(ease)!;
    expect((b.p1, b.p2), (const Offset(0.42, 0), const Offset(0.58, 1)));
    expect(b.text, ease);
    expect(AmBezier.tryParse('linear')!.text, 'cubicBezier 0.0 0.0 1.0 1.0');
    expect(AmBezier.tryParse('bounce 0.3 0.8'), isNull);
    expect(AmBezier.tryParse('cubicBezier 0.4 nope 0.6 1.0'), isNull);
    // Drags land on long decimals; the text keeps four places.
    expect(
      const AmBezier(Offset(0.123456, 0.0), Offset(0.987654, 1.0)).text,
      'cubicBezier 0.1235 0.0 0.9877 1.0',
    );
  });

  testWidgets('drags a control point and keeps the presets', (t) async {
    t.view.physicalSize = const Size(400, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final got = <String>[];
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AmEasingEditor(
            easing: 'cubicBezier 0.42 0.0 0.58 1.0',
            onEasing: got.add,
          ),
        ),
      ),
    );
    final g = t.getRect(find.byKey(const ValueKey('am-easing-graph')));

    // The first handle sits on the bottom edge, so grab its visible half and pull it up into
    // the quarter. One drag is one easing.
    final from = Offset(g.left + 0.42 * g.width, g.bottom - 4);
    final to = Offset(g.left + 0.3 * g.width, g.bottom - 0.2 * g.height);
    final drag = await t.startGesture(from);
    await drag.moveBy(to - from);
    await t.pump();
    await drag.up();
    await t.pump();
    expect(got, hasLength(1));
    final moved = AmBezier.tryParse(got.single)!;
    expect(moved.p1.dx, closeTo(0.3, 1e-3));
    expect(moved.p1.dy, closeTo(0.2, 1e-3));
    expect(moved.p2, const Offset(0.58, 1.0));

    got.clear();
    await t.tap(find.text('Ease out'));
    await t.pump();
    expect(got, ['cubicBezier 0.0 0.0 0.58 1.0']);

    // Handles stop at the dotted bounds: overshoot comes later.
    got.clear();
    final p2 = Offset(g.left + 0.58 * g.width, g.top + 4);
    final far = Offset(g.left + g.width + 30, g.top - 30);
    final drag2 = await t.startGesture(p2);
    await drag2.moveBy(far - p2);
    await t.pump();
    await drag2.up();
    await t.pump();
    expect(got, ['cubicBezier 0.0 0.0 1.0 1.0']);
  });

  testWidgets('overflow menu enables overshoot and disabling clamps', (t) async {
    t.view.physicalSize = const Size(400, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final got = <String>[];
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AmEasingEditor(easing: 'linear', onEasing: got.add),
        ),
      ),
    );
    await t.tap(find.byTooltip('Curve options'));
    await t.pumpAndSettle();
    await t.tap(find.text('Enable Overshoot'));
    await t.pumpAndSettle();

    // With overshoot on the view grows by a quarter unit around the unit square, so
    // (1, 1) sits at 5/6 across and 1/6 down.
    final g = t.getRect(find.byKey(const ValueKey('am-easing-graph')));
    final from = Offset(g.left + g.width * 5 / 6, g.top + g.height / 6);
    final drag = await t.startGesture(from);
    await drag.moveBy(Offset(g.width * 0.1, -g.height * 0.1));
    await t.pump();
    await drag.up();
    await t.pump();
    expect(got, hasLength(1));
    final moved = AmBezier.tryParse(got.single)!;
    // Overshoot frees y only: x stays in 0..1.
    expect(moved.p2.dx, 1.0);
    expect(moved.p2.dy, closeTo(1.15, 1e-2));

    await t.tap(find.byTooltip('Curve options'));
    await t.pumpAndSettle();
    await t.tap(find.text('Disable Overshoot'));
    await t.pumpAndSettle();
    expect(got, hasLength(2));
    expect(got.last, 'cubicBezier 0.0 0.0 1.0 1.0');
  });
}
