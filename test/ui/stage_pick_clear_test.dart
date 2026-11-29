import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movement_core/movement_core.dart';
import 'package:movement_mobile/app_state.dart';
import 'package:movement_mobile/ui/stage/stage_view.dart';

void main() {
  testWidgets('picking several: a corner button lets go of the picks', (tester) async {
    final app = AppState();
    app.project.layers
      ..clear()
      ..addAll([createLayer('rect')..id = 'a', createLayer('rect')..id = 'b']);
    app.setAppPreference('stageMultiSelect', true);
    app.selectLayerGroup(['a', 'b']);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SizedBox(width: 400, height: 400, child: StageView(app: app)))));
    await tester.pump();
    expect(find.text('Clear 2'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('stage-pick-clear')));
    await tester.pump();
    expect(app.selectedGroup, isEmpty);
    expect(find.byKey(const ValueKey('stage-pick-clear')), findsNothing);
    app.setAppPreference('stageMultiSelect', false);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });
}
