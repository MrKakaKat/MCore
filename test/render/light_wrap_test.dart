import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:movement_core/movement_core.dart';
import 'package:movement_mobile/app_state.dart';

void main() {
  setUpAll(registerBuiltinEffects);
  testWidgets('light wrap: the light under it lights its rim, not its middle', (tester) async {
    final app = AppState()..setFrameSize(200, 200);
    app.project.layers.clear();
    final bg = createLayer('rect')..id = 'bg'..color = '#ffffff'..content.size = [200, 200]..transform.anchor.defaultValue = [0.5, 0.5];
    final l = createLayer('rect')..id = 'l'..color = '#000000'..content.size = [100, 100]..transform.anchor.defaultValue = [0.5, 0.5];
    l.filters.lightWrap = 1;
    l.filters.lightWrapWidth = 20;
    app.project.layers.addAll([bg, l]);
    late ByteData px;
    await tester.runAsync(() async {
      app.renderer.renderFrame(app.project, 0);
      final out = await app.renderer.captureFrame();
      px = (await out.toByteData(format: ui.ImageByteFormat.rawStraightRgba))!;
    });
    int at(int x, int y) => px.getUint8((y * 200 + x) * 4);
    expect(at(52, 100), greaterThan(180), reason: 'the rim, lit');
    expect(at(60, 100), greaterThan(40), reason: 'fading inward over its width');
    expect(at(100, 100), lessThan(10), reason: 'the middle stays dark');
  });
}
