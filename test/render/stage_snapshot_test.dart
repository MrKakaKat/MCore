import 'package:flutter_test/flutter_test.dart';
import 'package:movement_core/movement_core.dart';
import 'package:movement_mobile/app_state.dart';

void main() {
  setUpAll(registerBuiltinEffects);
  testWidgets('stage picture: zooming out keeps it, zooming in fast keeps it (soft) until the zoom rests', (tester) async {
    final app = AppState()..setFrameSize(200, 200);
    app.renderer.renderFrame(app.project, 0);
    final a = app.renderer.stageSnapshot(1)!;
    expect(a.stale, isFalse);
    final out = app.renderer.stageSnapshot(0.6)!;
    expect(identical(out.image, a.image), isTrue, reason: 'zoomed out: the sharper one is kept');
    final inFast = app.renderer.stageSnapshot(2)!;
    expect(identical(inFast.image, a.image), isTrue);
    expect(inFast.stale, isTrue, reason: 'zooming in: the last one for now');
    // a new frame: made anew at once.
    app.renderer.renderFrame(app.project, 0);
    final b = app.renderer.stageSnapshot(2)!;
    expect(identical(b.image, a.image), isFalse);
    expect(b.stale, isFalse);
  });
}
