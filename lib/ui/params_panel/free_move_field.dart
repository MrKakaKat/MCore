import 'package:flutter/material.dart' hide Easing;
import 'package:movement_core/movement_core.dart';

import '../../app_state.dart';
import '../common/num_field.dart';
import '../common/param_editor.dart';
import '../common/reset_button.dart';
import '../graph_editor/graph_editor_view.dart';
import '../../io/freeze_watch.dart';

/// Movement tab: free move - see AppState.startFreeMove.
class FreeMoveField extends StatelessWidget {
  final AppState app;
  const FreeMoveField({super.key, required this.app});

  /// Free move: drag the object along its way on the stage; confirmed, it
  /// becomes a key layer of two keys (the curve in their handles).
  @override
  Widget build(BuildContext context) {
    FreezeWatch.at('building $runtimeType');
    final rec = app.freeMoveRecording;
    return Container(
      key: const ValueKey('free-move-field'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Expanded(child: Text('Its time', style: TextStyle(fontSize: 13))),
            // as drawn: the hand's own time instead.
            if (!app.freeMoveAsDrawn) ...[
              const Text('takes', style: TextStyle(fontSize: 12)),
              const SizedBox(width: 4),
              SizedBox(
                width: 56,
                child: NumField(
                  width: 56,
                  key: const ValueKey('free-move-seconds'),
                  value: app.freeMoveSeconds,
                  onCommit: app.setFreeMoveSeconds,
                ),
              ),
              const Text(' s', style: TextStyle(fontSize: 12)),
            ],
          ]),
          SwitchListTile(
            key: const ValueKey('free-move-as-drawn'),
            dense: true,
            visualDensity: VisualDensity.compact,
            contentPadding: EdgeInsets.zero,
            title: const Text('As drawn', style: TextStyle(fontSize: 13)),
            subtitle: const Text('its time and pace as your hand made it - how long and how quickly you dragged',
                style: TextStyle(fontSize: 11)),
            value: app.freeMoveAsDrawn,
            onChanged: (v) => app.setAppPreference('freeMoveAsDrawn', v),
          ),
          // the ease from its first key to its last (the latest move).
          if (!app.freeMoveAsDrawn)
            Builder(builder: (context) {
              final l = findLayer(app.project, app.selection.selectedLayer);
              final trk = l == null ? null : latestFreeMove(l);
              final can = trk != null && trk.globalEasing != null && trk.keyframes.length >= 2;
              return Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const ValueKey('free-move-ease'),
                  onPressed: can ? () => openEase(context, app: app, track: trk, componentCount: 2, wholePath: true) : null,
                  icon: const Icon(Icons.show_chart, size: 16),
                  label: Text(can ? 'Ease of the last move (first key to last)' : 'Ease: make a move first'),
                ),
              );
            }),
          ParamEditor(
            key: const ValueKey('free-move-smoothing'),
            prefKey: 'keys.free move smoothing',
            label: 'smoothing',
            values: [app.freeMoveSmoothing],
            scale: const ParamScale.slider(0, 1, decimals: 2),
            onEditStart: () {},
            onChanged: (v) => app.setAppPreference('freeMoveSmoothing', v.first.clamp(0.0, 1.0).toDouble()),
            onCommit: (v) => app.setAppPreference('freeMoveSmoothing', v.first.clamp(0.0, 1.0).toDouble()),
            trailing: [ResetIconButton(onPressed: () => app.setAppPreference('freeMoveSmoothing', 0.0))],
          ),
          Text(
              app.freeMoveSmoothing >= 0.999
                  ? 'One smooth curve: two keys.'
                  : app.freeMoveSmoothing == 0
                      ? 'Off: it follows the way as drawn (a key where it takes one, at most one a frame).'
                      : 'The more, the smoother (fewer keys).',
              style: const TextStyle(fontSize: 11, color: Colors.grey)),
          const SizedBox(height: 4),
          Text(
              rec
                  ? (app.freeMovePath.length < 2
                      ? 'Drag the object on the stage along its way.'
                      : 'Drag again to draw it anew, or confirm.')
                  : 'Move the object by hand along any curve: it becomes a key layer of two keys, from the playhead.',
              style: const TextStyle(fontSize: 11, color: Colors.grey)),
          const SizedBox(height: 4),
          // two keys picked (next to each other): their way drawn anew.
          if (!rec && app.freeMoveRange != null)
            Builder(builder: (context) {
              final r = app.freeMoveRange!;
              final l = findLayer(app.project, app.selection.selectedLayer)!;
              return Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Wrap(spacing: 8, runSpacing: 4, children: [
                  OutlinedButton.icon(
                    key: const ValueKey('free-move-between'),
                    onPressed: app.startFreeMoveBetween,
                    icon: const Icon(Icons.swap_calls, size: 16),
                    label: Text('Draw anew between keys ${l.startFrame + r.a} and ${l.startFrame + r.b}'),
                  ),
                  // a way drawn there before: it can go.
                  if (drawnWayBetween(r.trk, r.a, r.b))
                    OutlinedButton.icon(
                      key: const ValueKey('free-move-remove-between'),
                      onPressed: app.removeFreeMoveBetween,
                      icon: const Icon(Icons.delete_outline, size: 16),
                      label: const Text('Remove the drawn way'),
                    ),
                ]),
              );
            }),
          Row(children: [
            if (!rec) ...[
              OutlinedButton.icon(
                key: const ValueKey('free-move-start'),
                onPressed: app.startFreeMove,
                icon: const Icon(Icons.gesture, size: 16),
                label: const Text('Draw the move'),
              ),
            ] else ...[
              FilledButton.icon(
                key: const ValueKey('free-move-confirm-tab'),
                onPressed: app.freeMovePath.length >= 2 ? app.confirmFreeMove : null,
                icon: const Icon(Icons.check, size: 16),
                label: const Text('Confirm'),
              ),
              const SizedBox(width: 8),
              TextButton(onPressed: app.cancelFreeMove, child: const Text('Cancel')),
            ],
          ]),
          // the drawn way as a whole (with its stops): moved, turned,
          // sized - in the Timeline tab.
          if (!rec && app.pathTarget != null)
            TextButton.icon(
              key: const ValueKey('free-move-path-link'),
              onPressed: () => app.showTab('Timeline'),
              icon: const Icon(Icons.route, size: 16),
              label: const Text('Its path: move, turn, size (Timeline tab)'),
            ),
        ]),
      ),
    );
  }

}
