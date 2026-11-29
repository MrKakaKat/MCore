import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:movement_core/movement_core.dart';
import 'package:movement_mobile/app_state.dart';

void main() {
  setUpAll(registerBuiltinEffects);

  testWidgets('3D turn on a picture, Submit: the turned look becomes its picture, in place', (tester) async {
    late List<int> png;
    await tester.runAsync(() async {
      final rec = ui.PictureRecorder();
      ui.Canvas(rec).drawRect(const ui.Rect.fromLTWH(0, 0, 40, 20), ui.Paint()..color = const ui.Color(0xFFFF0000));
      final img = await rec.endRecording().toImage(40, 20);
      png = (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
    });
    final app = AppState()..setFrameSize(200, 200);
    app.project.layers.clear();
    app.addImageLayer(imageSourceType: 'embedded', imageData: base64Encode(png), naturalWidth: 40, naturalHeight: 20);
    final l = app.project.layers.last
      ..content.size = [100, 50]
      ..transform.anchor.defaultValue = [0.3, 0.6];
    final inst = createEffectInstance('rotate_3d', 'r', l);
    (inst.params['angle'] as Track).defaultValue = 60.0;
    l.effectStack.add(inst);
    final before = l.content.imageData;
    var ok = false;
    for (var i = 0; i < 20 && !ok; i++) {
      await tester.runAsync(() async {
        app.renderer.renderFrame(app.project, 0);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        ok = await app.submitDeformAsPicture(l.id, 'r');
      });
      await tester.pump();
    }
    expect(ok, isTrue);
    expect(l.effectStack, isEmpty);
    expect(l.content.shape, 'image');
    expect(l.content.imageData, isNot(before));
    expect(l.content.size[0], lessThan(70), reason: 'narrower: turned 60 degrees');
    expect(l.content.size[1], greaterThan(40));
    expect(l.transform.anchor.defaultValue, [0.3, 0.6], reason: 'it stays where it was');
    expect(l.confirmHistory.single['label'], '3D Rotate');
  });
}
