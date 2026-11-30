import 'package:flutter_test/flutter_test.dart';
import 'package:movement_core/movement_core.dart';
import 'package:movement_mobile/app_state.dart';

void main() {
  setUpAll(registerBuiltinEffects);

  test('turns round: picked on a handle of its box (snapped), or any point; back to its centre', () {
    setStageSize(200, 200);
    final app = AppState()..setFrameSize(200, 200);
    app.project.layers.clear();
    final l = createLayer('rect')
      ..id = 'r'
      ..content.offset = [0, 0]
      ..content.size = [100, 50]
      ..transform.anchor.defaultValue = [0.5, 0.5];
    app.project.layers.add(l);
    app.selectLayer('r');
    app.setPointPick('turn');
    final hs = app.pointPickHandles();
    expect(hs.length, 9);
    expect(hs.first[0], closeTo(50, 1e-6), reason: 'top left corner');
    expect(hs.first[1], closeTo(75, 1e-6));
    // a tap near the top right corner: that corner exactly.
    app.pointPickAt([148, 77], 6);
    expect(app.pointPick, isNull);
    expect(l.rotateOrigin![0], closeTo(50, 1e-6));
    expect(l.rotateOrigin![1], closeTo(-25, 1e-6));
    // anywhere else: that point.
    app.setPointPick('turn');
    app.pointPickAt([110, 100], 6);
    expect(l.rotateOrigin![0], closeTo(10, 1e-6));
    app.resetRotateOrigin();
    expect(l.rotateOrigin, isNull);
    // the centre the same way.
    app.setPointPick('centre');
    expect(app.pivotPick, isTrue);
    app.pointPickAt([51, 74], 6);
    expect(app.pointPick, isNull);
    final m = toFrameMatrix(getLayerStateAt(app.project, 'r', 0).matrix);
    final o = applyAffine(m, [0, 0]);
    expect(o[0], closeTo(50, 1e-6), reason: 'its centre now at the top left corner');
    expect(o[1], closeTo(75, 1e-6));
  });
}
