import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:movement_core/movement_core.dart';
import 'package:movement_mobile/app_state.dart';

void main() {
  setUpAll(registerBuiltinEffects);

  Future<int> red(WidgetTester tester, void Function(Layer l) set) async {
    final app = AppState()..setFrameSize(100, 100);
    app.project.layers.clear();
    final l = createLayer('rect')
      ..id = 'r'
      ..color = '#808080'
      ..content.size = [100, 100]
      ..transform.anchor.defaultValue = [0.5, 0.5];
    set(l);
    app.project.layers.add(l);
    late ByteData px;
    await tester.runAsync(() async {
      app.renderer.renderFrame(app.project, 0);
      final out = await app.renderer.captureFrame();
      px = (await out.toByteData(format: ui.ImageByteFormat.rawStraightRgba))!;
    });
    return px.getUint8((50 * 100 + 50) * 4);
  }

  testWidgets('brightness lifts the tones, contrast spreads them from the middle grey', (tester) async {
    final plain = await red(tester, (_) {});
    final brighter = await red(tester, (l) => l.filters.brightness.defaultValue = 0.5);
    final darker = await red(tester, (l) => l.filters.brightness.defaultValue = -0.5);
    expect(brighter, greaterThan(plain + 40));
    expect(darker, lessThan(plain - 40));
    // a grey a little above the middle: contrast pushes it further up.
    final light = await red(tester, (l) => l.color = '#a0a0a0');
    final moreContrast = await red(tester, (l) {
      l.color = '#a0a0a0';
      l.filters.contrast.defaultValue = 0.5;
    });
    final lessContrast = await red(tester, (l) {
      l.color = '#a0a0a0';
      l.filters.contrast.defaultValue = -0.8;
    });
    expect(moreContrast, greaterThan(light + 20));
    expect(lessContrast, lessThan(light - 10));
    expect(lessContrast, greaterThan(127), reason: 'drawn to the middle grey, not past it');
  });

  test('saved and copied; the tint and contrast parts of a match', () {
    final f = LayerFilters()
      ..brightness = Track(0.3, false)
      ..contrast = Track(-0.2, false);
    final back = LayerFilters.fromJson(f.toJson());
    expect([back.brightness.defaultValue, back.contrast.defaultValue], [0.3, -0.2]);
    expect(filterUnitOn(back, 'tone'), isTrue);
    final m = ColorMatch(id: 'm', colorAmount: 0, contrastAmount: 0.5);
    final m2 = ColorMatch.fromJson(m.toJson());
    expect([m2.colorAmount, m2.contrastAmount], [0, 0.5]);
    // a: [2, 1, 0], b: [0, 0.1, 0.2] - tint off: one line for all three.
    final p = ColorMatch(id: 'x', colorAmount: 0).partsOf([2, 1, 0, 0, 0.1, 0.2]);
    expect(p.a, [1, 1, 1]);
    expect(p.b.every((v) => (v - 0.1).abs() < 1e-9), isTrue);
    // contrast off: slope 1, the middle grey kept where it went.
    final q = ColorMatch(id: 'y', contrastAmount: 0).partsOf([2, 2, 2, -0.5, -0.5, -0.5]);
    expect(q.a, [1, 1, 1]);
    expect(0.5 * q.a[0] + q.b[0], closeTo(0.5 * 2 - 0.5, 1e-9));
  });
}
