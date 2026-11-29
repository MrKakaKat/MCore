import 'package:movement_core/movement_core.dart';
import 'package:test/test.dart';

void main() {
  setUpAll(registerBuiltinEffects);
  setUp(() {
    fps = 60;
    setStageSize(400, 400);
    clearStateCaches();
  });

  Layer card(double angle, {String backface = 'show'}) {
    final l = createLayer('rect')
      ..id = 'c'
      ..color = '#ffffff'
      ..content.offset = [0, 0]
      ..content.size = [200, 100]
      ..transform.anchor.defaultValue = [0.5, 0.5];
    final inst = createEffectInstance('rotate_3d', 'r', l);
    (inst.params['angle'] as Track).defaultValue = angle;
    inst.params['backface'] = backface;
    l.effectStack.add(inst);
    return l;
  }

  test('submit: the turned outline becomes the shape, the effect goes, shading in the colour', () {
    final l = card(60);
    final p = Project(layers: [l]);
    final before = getContentOutline(l.content, l, 0, project: p);
    final xs = [for (final q in before) q[0]];
    expect(submitRotate3d(p, l, 'r', 0), isTrue);
    expect(l.effectStack, isEmpty);
    expect(l.content.shape, 'compound');
    final ring = l.content.contours!.single;
    expect(ring.length, 4, reason: 'a turned rectangle keeps four straight sides');
    final w = ring.map((q) => q[0]).reduce((a, b) => a > b ? a : b) - ring.map((q) => q[0]).reduce((a, b) => a < b ? a : b);
    expect(w, lessThan(150), reason: 'narrower, turned 60 degrees about the vertical');
    expect(w, closeTo(xs.reduce((a, b) => a > b ? a : b) - xs.reduce((a, b) => a < b ? a : b), 1.0));
    expect(l.color, isNot('#ffffff'), reason: 'darker as it turns away');
    expect(l.confirmHistory.single['label'], '3D Rotate');
  });

  test('nothing to submit: not turned, or its back hidden facing away', () {
    final flat = card(0);
    expect(submitRotate3d(Project(layers: [flat]), flat, 'r', 0), isFalse);
    final away = card(150, backface: 'hide');
    expect(submitRotate3d(Project(layers: [away]), away, 'r', 0), isFalse);
    expect(away.effectStack.length, 1);
  });
}
