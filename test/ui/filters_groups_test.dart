import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movement_core/movement_core.dart';
import 'package:movement_mobile/app_state.dart';
import 'package:movement_mobile/ui/filters/filters_view.dart';

void main() {
  testWidgets('Filters: groups in a set order, the ones in use first', (tester) async {
    // tall enough for every group (the list builds only what shows).
    tester.view.physicalSize = const Size(800, 40000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = AppState();
    final l = app.project.layers.first;
    app.selectLayer(l.id);
    l.filters.vignette = Track(0.5, false);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: FiltersView(app: app))));
    await tester.pump();
    double y(String t) => tester.getTopLeft(find.byKey(ValueKey('filter-group-head-$t'))).dy;
    expect(y('Vignette'), lessThan(y('Colour')), reason: 'in use: first');
    expect(y('Colour'), lessThan(y('Blur')));
    expect(y('Blur'), lessThan(y('Light wrap')));
    // a group folds and opens again.
    expect(find.byKey(const ValueKey('filter-vignette-size')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('filter-group-head-Vignette')));
    await tester.pump();
    expect(find.byKey(const ValueKey('filter-vignette-size')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('filter-group-head-Vignette')));
    await tester.pump();
    expect(find.byKey(const ValueKey('filter-vignette-size')), findsOneWidget);
  });
}
