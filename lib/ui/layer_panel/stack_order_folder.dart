import 'package:flutter/material.dart' hide Transform;
import 'package:movement_core/movement_core.dart';

import '../../app_state.dart';
import '../common/num_field.dart';
import '../../io/freeze_watch.dart';

/// Layers tab, "Order on stage": keys that put a layer above or below
/// others from a frame on (a jump). Lists only the layers that change
/// their order this way: "from 1 to 4, now at 1".
class StackOrderFolder extends StatefulWidget {
  final AppState app;
  const StackOrderFolder({super.key, required this.app});

  @override
  State<StackOrderFolder> createState() => _StackOrderFolderState();
}

class _StackOrderFolderState extends State<StackOrderFolder> {
  /// "from 5 to 2, now at 2" (places as the Layers list numbers them, 1:
  /// the bottom; from: its own place, before its first border), or "now
  /// absent" while the layer isn't there.
  static String summary(Project project, Layer l, int globalFrame) {
    final keys = [...l.stackKeys]..sort((a, b) => a.frame.compareTo(b.frame));
    final from = l.stackBase ?? listPlaceOf(project, l), to = keys.isEmpty ? from : keys.last.position;
    final here = getLayerStateAt(project, l.id, globalFrame).inRange;
    final now = here ? 'now at ${stackPlaceOf(project, l, globalFrame)}' : 'now absent';
    return 'from $from to $to, $now';
  }

  /// The stretch the playhead is in, as frames: "frames 10 - 39".
  static String _stretch(Layer l, int globalFrame) {
    final keys = [for (final k in l.stackKeys) l.startFrame + k.frame]..sort();
    var a = l.startFrame, b = l.startFrame + l.durationFrames;
    for (final k in keys) {
      if (k <= globalFrame) {
        a = k;
      } else {
        b = k - 1;
        break;
      }
    }
    return 'frames $a - $b';
  }

  @override
  Widget build(BuildContext context) {
    FreezeWatch.at('building $runtimeType');
    final app = widget.app;
    final layer = findLayer(app.project, app.selection.selectedLayer);
    final keyed = [
      for (final l in app.project.layers.reversed)
        if (l.stackKeys.isNotEmpty || l.stackBase != null || l.stackBaseHidden) l
    ];
    final place = layer == null ? 1 : stackPlaceOf(app.project, layer, app.currentFrame);
    return ExpansionTile(
      key: const ValueKey('stack-order-folder'),
      dense: true,
      tilePadding: const EdgeInsets.symmetric(horizontal: 8),
      leading: const Icon(Icons.swap_vert, size: 20),
      title: Text(keyed.isEmpty ? 'Order on stage' : 'Order on stage (${keyed.length})'),
      childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (layer != null) ...[
          // the stretch under the playhead (between borders) and its place;
          // a border cuts the stretch there in two.
          Text('"${layer.name}", ${_stretch(layer, app.currentFrame)}',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Row(children: [
            const Expanded(
              child: Text('Its place here (the Layers list\'s number, 1: the bottom)', style: TextStyle(fontSize: 12)),
            ),
            NumField(
              key: const ValueKey('stack-place'),
              width: 52,
              integer: true,
              value: place.toDouble(),
              onCommit: (v) => app.setStackPlaceHere(layer.id, v.round()),
            ),
          ]),
          const SizedBox(height: 4),
          Row(children: [
            // shown or not in this stretch.
            Expanded(
              child: FilterChip(
                key: const ValueKey('stack-visible'),
                avatar: Icon(stackHiddenAt(layer, app.currentFrame) ? Icons.visibility_off : Icons.visibility, size: 16),
                label: Text(stackHiddenAt(layer, app.currentFrame) ? 'Hidden here' : 'Shown here'),
                selected: !stackHiddenAt(layer, app.currentFrame),
                showCheckmark: false,
                onSelected: (v) => app.setStackHiddenHere(layer.id, !v),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                key: const ValueKey('stack-key-add'),
                icon: const Icon(Icons.diamond_outlined, size: 14),
                label: const Text('Border here'),
                onPressed: () => app.addStackBorder(layer.id),
              ),
            ),
          ]),
          if (layer.stackKeys.isNotEmpty) ...[
            const SizedBox(height: 6),
            const Text('Its borders (tap: go there)', style: TextStyle(fontSize: 11, color: Colors.grey)),
            Wrap(spacing: 4, runSpacing: 4, children: [
              for (final k in layer.stackKeys)
                InputChip(
                  key: ValueKey('stack-key-${k.frame}'),
                  label: Text('frame ${layer.startFrame + k.frame}: ${k.hidden ? 'hidden' : 'place ${k.position}'}',
                      style: const TextStyle(fontSize: 12)),
                  onPressed: () => app.setFrame(layer.startFrame + k.frame),
                  onDeleted: () => app.removeStackKey(layer.id, k.frame),
                ),
            ]),
          ],
          const Divider(height: 16),
        ],
        if (keyed.isNotEmpty)
          const Text('Layers that change their order', style: TextStyle(fontSize: 11, color: Colors.grey)),
        if (keyed.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text('No layer changes its order yet: type the place (the number the Layers list shows) and set '
                'a border at the playhead - from that frame the layer jumps there: from 5 to 2 it goes behind the '
                'layers at 2, 3 and 4.',
                style: TextStyle(fontSize: 12, color: Colors.white60)),
          ),
        for (final l in keyed)
          ListTile(
            key: ValueKey('stack-layer-${l.id}'),
            dense: true,
            contentPadding: EdgeInsets.zero,
            selected: l.id == layer?.id,
            title: Text(l.name, overflow: TextOverflow.ellipsis),
            subtitle: Text(summary(app.project, l, app.currentFrame), key: ValueKey('stack-summary-${l.id}')),
            onTap: () => app.selectLayer(l.id),
          ),
      ],
    );
  }
}
