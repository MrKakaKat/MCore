import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../io/freeze_watch.dart';

/// "Pick on the stage" for a point of the selected object - edge to edge:
/// while it is on, the object's box shows blue handles (corners, sides'
/// middles, middle) to tap; a tap anywhere else is a point of its own.
class PointPickButton extends StatelessWidget {
  final AppState app;

  /// 'centre' | 'turn' (see AppState.pointPick).
  final String what;
  final String label;
  final String status;
  final VoidCallback? onReset;
  const PointPickButton(
      {super.key, required this.app, required this.what, required this.label, required this.status, this.onReset});

  @override
  Widget build(BuildContext context) {
    final on = app.pointPick == what;
    final style = OutlinedButton.styleFrom(
      minimumSize: const Size.fromHeight(40),
      alignment: Alignment.centerLeft,
      backgroundColor: on ? Theme.of(context).colorScheme.primaryContainer : null,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        OutlinedButton.icon(
          key: ValueKey('point-pick-$what'),
          style: style,
          onPressed: () => app.setPointPick(on ? null : what),
          icon: const Icon(Icons.ads_click, size: 18),
          label: Text(on ? 'Tap the stage: a handle or any point (tap here to cancel)' : label),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 4, top: 2),
          child: Row(children: [
            Expanded(child: Text(status, style: const TextStyle(fontSize: 12, color: Colors.grey))),
            if (onReset != null)
              TextButton(
                key: ValueKey('point-pick-$what-reset'),
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                onPressed: onReset,
                child: const Text('Back to its centre', style: TextStyle(fontSize: 12)),
              ),
          ]),
        ),
      ]),
    );
  }
}

/// Movement tab: the object's centre - the point its position stands for
/// and it turns and scales round; picked on the stage, the object stays
/// where it is.
class PivotField extends StatelessWidget {
  final AppState app;
  const PivotField({super.key, required this.app});

  @override
  Widget build(BuildContext context) {
    FreezeWatch.at('building $runtimeType');
    return KeyedSubtree(
      key: const ValueKey('pivot-field'),
      child: PointPickButton(
        app: app,
        what: 'centre',
        label: 'Centre: pick on the stage',
        status: 'the point it moves by, turns and scales round',
      ),
    );
  }
}
