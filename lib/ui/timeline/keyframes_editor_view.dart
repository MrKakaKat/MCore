import 'package:flutter/material.dart';
import 'package:movement_core/movement_core.dart' hide Transform;

import '../../app_state.dart';
import '../common/no_layer.dart';
import '../graph_editor/graph_editor_view.dart';
import 'key_mode_panel.dart';
import '../../io/freeze_watch.dart';

/// A dedicated "Keyframes" tab - asked for a separate place to edit keyframe
/// animation directly, beyond the compact merged scrub+strip
/// (timeline_view.dart), which is precise for drag-to-retime but too small a
/// target for review/cleanup or for exposing per-track options like looping.
///
/// Per-track `loop` - already fully implemented in movement_core's
/// interpolation.dart (evaluateTrack wraps localFrame back into the
/// keyframe range once past the last keyframe, when trk.loop is true)
/// but never had a UI toggle anywhere in this app until now; this tab
/// is that toggle, one per animatable track (loop is a per-Track
/// property, not a single layer-wide switch, so each of the 4 movement
/// tracks gets its own checkbox rather than inventing a layer-level
/// concept the data model doesn't have).
///
/// "Moving" a keyframe here is precise numeric retiming (long-press ->
/// dialog with a frame number field) - a different, complementary way
/// to move keyframes from the strip's direct-drag, useful when you want
/// an EXACT target frame rather than whatever a finger lands on.
///
/// (the 3 keyframe-interaction features need to move to the very top of the
/// Keyframes section) - copy/paste/multiselect used to live in the
/// always-visible TimelineToolbar; they're keyframe-tab concerns, so they
/// moved here, as the first thing this tab shows.
///
/// UNVERIFIED like the rest of ui/ - needs the Flutter engine, not
/// available in this sandbox.
class KeyframesEditorView extends StatelessWidget {
  final AppState app;
  const KeyframesEditorView({super.key, required this.app});

  @override
  Widget build(BuildContext context) {
    FreezeWatch.at('building $runtimeType');
    return AnimatedBuilder(
      animation: app,
      builder: (context, _) {
        final layer = findLayer(app.project, app.selection.selectedLayer);
        if (layer == null) {
          return NoLayer(app: app, text: 'No layer selected');
        }
        // only the parameters that have keys (every tab's, and the
        // animation layers').
        final tracks = <String, Track>{};
        visitLayerTracksNamed(layer, (name, trk) {
          if (trk.keyframes.isNotEmpty) tracks[name] = trk;
        });
        return ListView(
          padding: const EdgeInsets.all(8),
          children: [
            _keyframeActionsRow(context, layer),
            if (kfSelectedFrames.isNotEmpty) _selectedKeysRow(context, layer),
            _loopRow(layer),
            _marksRow(),
            const Divider(height: 16),
            KeyModePanel(app: app, layer: layer),
            // a key let go on another key's frame: one mark, or apart.
            SwitchListTile(
              key: const ValueKey('keys-join-on-drop'),
              dense: true,
              visualDensity: VisualDensity.compact,
              contentPadding: const EdgeInsets.only(left: 4),
              title: const Text('Join keys dropped on each other', style: TextStyle(fontSize: 13)),
              subtitle: Text(
                  keysJoinOnDrop
                      ? 'a key let go right on another key\'s frame becomes one mark with it - they move together after'
                      : 'a key let go on another key\'s frame steps aside to the nearest free frame - they stay apart',
                  style: const TextStyle(fontSize: 11)),
              value: keysJoinOnDrop,
              onChanged: (v) => app.setAppPreference('keysJoinOnDrop', v),
            ),
            const Divider(height: 16),
            // the parameters with keys, folded away until opened (the
            // header's list button).
            ...[
              if (tracks.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(8),
                  child: Text('No keys yet', style: TextStyle(color: Colors.grey)),
                ),
              for (final entry in tracks.entries)
                _trackSection(context, layer, entry.key, entry.value),
            ],
          ],
        );
      },
    );
  }

  /// Every mark on the ruler: a tap goes there, its cross takes it away;
  /// one more at the playhead.
  Widget _marksRow() {
    final marks = app.project.markers;
    final here = marks.contains(app.currentFrame);
    return Padding(
      key: const ValueKey('marks-field'),
      padding: const EdgeInsets.only(left: 4, top: 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.bookmark_outline, size: 16, color: Colors.redAccent),
          const SizedBox(width: 6),
          Text('Marks (${marks.length})', style: const TextStyle(fontSize: 13)),
          const Spacer(),
          TextButton.icon(
            key: const ValueKey('marks-here'),
            onPressed: () => app.toggleMarker(app.currentFrame),
            icon: Icon(here ? Icons.bookmark_remove_outlined : Icons.bookmark_add_outlined, size: 16),
            label: Text(here ? 'Unmark ${app.currentFrame}' : 'Mark ${app.currentFrame}'),
          ),
          if (marks.isNotEmpty)
            IconButton(
              key: const ValueKey('marks-clear'),
              tooltip: 'take every mark away',
              icon: const Icon(Icons.clear_all, size: 18),
              visualDensity: VisualDensity.compact,
              onPressed: app.clearMarkers,
            ),
        ]),
        if (marks.isEmpty)
          const Text('None yet: hold the playhead, or Mark here.', style: TextStyle(fontSize: 11, color: Colors.grey))
        else
          Wrap(spacing: 6, runSpacing: 4, children: [
            // numbered in time order (cleared: from 1 again).
            for (final (i, f) in marks.indexed)
              InputChip(
                key: ValueKey('mark-$f'),
                label: Text('${i + 1} · $f', style: const TextStyle(fontSize: 12)),
                selected: f == app.currentFrame,
                visualDensity: VisualDensity.compact,
                onPressed: () => app.setFrame(f),
                deleteIcon: const Icon(Icons.close, size: 14),
                onDeleted: () => app.toggleMarker(f),
              ),
          ]),
      ]),
    );
  }

  /// Loop for all its keyed parameters at once (multi-keys loop as one),
  /// and how: from the first key's values again, or on from where each
  /// pass ended (an offset loop stops where a value would go too far -
  /// a scale below 0 - marked on the layer).
  Widget _loopRow(Layer layer) {
    final tracks = keyedTracksOf(layer);
    if (tracks.isEmpty) return const SizedBox.shrink();
    final allLoop = tracks.values.every((t) => t.loop);
    final anyLoop = tracks.values.any((t) => t.loop);
    final offset = tracks.values.where((t) => t.loop).every((t) => t.loopMode == 'offset') && anyLoop;
    final stops = layerLoopStops(layer);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SwitchListTile(
        key: const ValueKey('loop-all'),
        dense: true,
        visualDensity: VisualDensity.compact,
        contentPadding: const EdgeInsets.only(left: 4),
        title: const Text('Loop all its parameters', style: TextStyle(fontSize: 13)),
        subtitle: const Text('every keyed parameter repeats (each with its own keys)', style: TextStyle(fontSize: 11)),
        value: allLoop,
        onChanged: (v) {
          app.pushUndo();
          tracks.forEach((name, t) => setTrackLoop(t, name, on: v));
          app.commitEdit();
        },
      ),
      if (anyLoop)
        SwitchListTile(
          key: const ValueKey('loop-offset'),
          dense: true,
          visualDensity: VisualDensity.compact,
          contentPadding: const EdgeInsets.only(left: 4),
          title: const Text('Loop on from where it ended', style: TextStyle(fontSize: 13)),
          subtitle: Text(
              stops.isEmpty
                  ? 'no jump back: each pass starts from the last values (a shrinking scale keeps shrinking)'
                  : 'stops at frame ${stops.join(', ')} - a value would go past its limit (marked on the layer)',
              style: const TextStyle(fontSize: 11)),
          value: offset,
          onChanged: (v) {
            app.pushUndo();
            tracks.forEach((name, t) => setTrackLoop(t, name, mode: v ? 'offset' : 'repeat'));
            app.commitEdit();
          },
        ),
      // which keys repeat (from which key to the last) and until when.
      if (anyLoop) _loopRange(layer, tracks),
    ]);
  }

  Widget _loopRange(Layer layer, Map<String, Track> tracks) {
    final starts = loopStartFrames(layer);
    final looping = tracks.values.where((t) => t.loop).toList();
    final from = looping.map((t) => t.loopFrom).firstWhere((f) => f != null, orElse: () => null);
    final end = looping.map((t) => t.loopEnd).firstWhere((f) => f != null, orElse: () => null);
    void set({required int? from, required int? end}) {
      app.pushUndo();
      setLayerLoopRange(layer, from: from, end: end);
      app.commitEdit();
    }

    final g0 = layer.startFrame;
    return Padding(
      key: const ValueKey('loop-range'),
      padding: const EdgeInsets.only(left: 4, top: 2, bottom: 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Repeats from key', style: TextStyle(fontSize: 12)),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final f in starts)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  key: ValueKey('loop-from-${f + g0}'),
                  label: Text('${f + g0}', style: const TextStyle(fontSize: 12)),
                  visualDensity: VisualDensity.compact,
                  selected: (from ?? starts.first) == f,
                  onSelected: (_) => set(from: f == starts.first ? null : f, end: end),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 4),
        Row(children: [
          const Text('until frame', style: TextStyle(fontSize: 12)),
          const SizedBox(width: 8),
          SizedBox(
            width: 72,
            child: TextField(
              key: ValueKey('loop-until-$end'),
              controller: TextEditingController(text: end == null ? '' : '${end + g0}'),
              keyboardType: TextInputType.number,
              style: const TextStyle(fontSize: 13),
              decoration: const InputDecoration(isDense: true, hintText: 'the end'),
              onSubmitted: (v) {
                final g = int.tryParse(v.trim());
                set(from: from, end: g == null ? null : g - g0);
              },
            ),
          ),
          TextButton(
            key: const ValueKey('loop-until-here'),
            onPressed: () => set(from: from, end: app.currentFrame - g0),
            child: Text('here (${app.currentFrame})'),
          ),
          if (end != null)
            IconButton(
              key: const ValueKey('loop-until-clear'),
              tooltip: 'on to the end',
              icon: const Icon(Icons.close, size: 16),
              visualDensity: VisualDensity.compact,
              onPressed: () => set(from: from, end: null),
            ),
        ]),
      ]),
    );
  }

  /// A parameter whose key at `localFrame` ends a transition (one before
  /// it), and that transition's number - the shared key's ease is edited
  /// on it (and goes to every parameter's key there).
  (Track, int)? _masterEaseTrack(Layer layer, int localFrame) {
    (Track, int)? found;
    visitActiveLayerTracks(layer, (trk) {
      if (found != null) return;
      final i = trk.keyframes.indexWhere((k) => k.frame == localFrame);
      if (i >= 1) found = (trk, i - 1);
    });
    return found;
  }

  /// copy/paste/multiselect - moved here from timeline_toolbar.dart (see
  /// this file's own top-level doc comment).
  Widget _keyframeActionsRow(BuildContext context, Layer layer) {
    final localFrame = localFrameOf(layer, app.currentFrame);
    final allKeyed = allTracksKeyedAt(layer, localFrame);
    final masterEase = allKeyed ? _masterEaseTrack(layer, localFrame) : null;
    final picked = kfSelectedFrames.isNotEmpty;
    // one tool: its icon and a word, so what each does is plain.
    Widget tool(IconData icon, String label, VoidCallback? onPressed, {Key? key, String? tooltip, bool on = false}) =>
        Tooltip(
          message: tooltip ?? label,
          child: OutlinedButton.icon(
            key: key,
            style: OutlinedButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 32),
              backgroundColor: on ? Theme.of(context).colorScheme.primaryContainer : null,
            ),
            onPressed: onPressed,
            icon: Icon(icon, size: 16),
            label: Text(label, style: const TextStyle(fontSize: 12)),
          ),
        );
    Widget group(String title, List<Widget> tools) => Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontSize: 11, color: Colors.grey)),
            const SizedBox(height: 2),
            Wrap(spacing: 6, runSpacing: 4, children: tools),
          ]),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Keyframes', style: Theme.of(context).textTheme.titleMedium),
        group('At the playhead', [
          // a "master key": every parameter keyed here at once (again:
          // those keys go).
          tool(allKeyed ? Icons.key : Icons.key_outlined, allKeyed ? 'Unkey all' : 'Key all', () {
            app.pushUndo();
            if (allKeyed) {
              unkeyAllTracks(layer, localFrame);
            } else {
              keyAllTracks(app.project, layer, localFrame);
            }
            app.commitEdit();
          },
              key: const ValueKey('key-all-here'),
              on: allKeyed,
              tooltip: allKeyed ? 'remove the keys of all parameters at this frame' : 'key all parameters at this frame'),
          // the multi-key's one ease: every parameter's transition into it.
          tool(
              Icons.show_chart,
              'Ease',
              masterEase == null
                  ? null
                  : () {
                      final (trk, seg) = masterEase;
                      openEase(context,
                          app: app, track: trk, componentCount: trk.defaultValue is List ? 2 : 1, segment: seg, shared: true);
                    },
              key: const ValueKey('master-key-ease'),
              tooltip: masterEase != null
                  ? 'ease of the multi-key here (all parameters)'
                  : 'ease of a multi-key: put the playhead on one'),
          // a border: the values jump at the key (no animation into it).
          tool(Icons.vertical_split_outlined, 'Border', app.toggleBorderKeys,
              key: const ValueKey('border-keys'),
              tooltip: picked
                  ? 'border: the selected keys jump, no animation into them (again: animated)'
                  : 'border at the playhead: every parameter jumps here (again: animated)'),
        ]),
        group(picked ? 'The selected keys' : 'Keys', [
          // ordinary keys made multi-keys (every parameter keyed there).
          tool(Icons.layers_outlined, 'Multi-keys', app.makeSelectedMultiKeys,
              key: const ValueKey('make-multi-keys'),
              tooltip: picked
                  ? 'make the selected keys multi-keys (all parameters)'
                  : 'make all its keys multi-keys (all parameters)'),
          tool(Icons.copy, 'Copy', picked ? app.copySelectedKfs : null,
              key: const ValueKey('copy-keys'), tooltip: 'copy the selected keys'),
          tool(Icons.paste, 'Paste', app.pasteKfsAtCurrentFrame,
              key: const ValueKey('paste-keys'), tooltip: 'paste the copied keys at the playhead'),
          // the selected key cluster, mirrored so the animation plays back
          // the other way, placed right after it.
          tool(Icons.u_turn_left, 'Reverse', picked ? app.reverseSelectedKfs : null,
              key: const ValueKey('reverse-keys'), tooltip: 'reverse: add a mirrored copy after the selected keys'),
        ]),
      ],
    );
  }

  /// The selected key(s) at the top, same chips as the track rows below:
  /// the frame, and which parameters have a key there.
  Future<void> _pickKeysTarget(BuildContext context, Layer layer) async {
    final id = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(
        title: const Text('Move the selected keys to...'),
        children: [
          for (final l in app.project.layers)
            if (!identical(l, layer))
              SimpleDialogOption(
                key: ValueKey('keys-to-${l.id}'),
                onPressed: () => Navigator.pop(c, l.id),
                child: Text(l.name),
              ),
        ],
      ),
    );
    if (id != null) app.moveSelectedKeysToLayer(id);
  }

  Widget _selectedKeysRow(BuildContext context, Layer layer) {
    final frames = kfSelectedFrames.toList()..sort();
    final named = <String, Track>{};
    visitLayerTracksNamed(layer, (name, trk) => named[name] = trk);
    return Padding(
      key: const ValueKey('selected-keys'),
      padding: const EdgeInsets.only(top: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Text('Selected', style: Theme.of(context).textTheme.titleSmall),
            const Spacer(),
            IconButton(
              key: const ValueKey('delete-selected-keys'),
              icon: const Icon(Icons.delete_outline, size: 18),
              tooltip: 'delete the selected keys',
              visualDensity: VisualDensity.compact,
              onPressed: app.deleteSelectedKfs,
            ),
            // keys can go to another layer: same parameters, same moments.
            TextButton.icon(
              key: const ValueKey('move-keys-to-layer'),
              icon: const Icon(Icons.drive_file_move_outline, size: 16),
              label: const Text('to layer...'),
              onPressed: app.project.layers.length < 2 ? null : () => _pickKeysTarget(context, layer),
            ),
          ]),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final g in frames)
                Material(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => app.setFrame(g.clamp(0, app.maxFrame)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      child: Text(
                          '${g - layer.startFrame}  ·  ${[
                            for (final e in named.entries)
                              if (e.value.keyframes.any((k) => k.frame + layer.startFrame == g)) e.key
                          ].join(', ')}'),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          ..._pickedKeyTools(context, layer),
        ],
      ),
    );
  }

  /// How many more passes Repeat makes.
  static int _repeatTimes = 1;

  /// The picked keys' own loop: for real to the layer's end (when they
  /// are the last keys), or repeated as keys a number of times; and the
  /// base keys moved into a key layer.
  List<Widget> _pickedKeyTools(BuildContext context, Layer layer) {
    final local = {for (final f in kfSelectedFrames) f - layer.startFrame};
    final canLoop = local.length >= 2 && pickedKeysEndLast(layer, local);
    final canRepeat = local.length >= 2 && tracksKeyedOn(layer, local).isNotEmpty;
    final layers = layer.transform.anchor.animLayers.length;
    final at = pickedKeysLayer(layer, local);
    void say(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
    return [
      Wrap(spacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        OutlinedButton.icon(
          key: const ValueKey('picked-keys-loop'),
          icon: const Icon(Icons.repeat, size: 16),
          label: const Text('Loop them'),
          onPressed: canRepeat
              ? () {
                  if (!app.loopSelectedKeys()) say('No room for a pass before the next key');
                }
              : null,
        ),
        OutlinedButton.icon(
          key: const ValueKey('picked-keys-repeat'),
          icon: const Icon(Icons.control_point_duplicate, size: 16),
          label: Text('Repeat ×$_repeatTimes'),
          onPressed: canRepeat ? () => app.repeatSelectedKeys(_repeatTimes) : null,
        ),
        IconButton(
          key: const ValueKey('picked-keys-repeat-minus'),
          icon: const Icon(Icons.remove, size: 16),
          visualDensity: VisualDensity.compact,
          onPressed: _repeatTimes > 1 ? () {
            _repeatTimes--;
            app.notifyListeners();
          } : null,
        ),
        IconButton(
          key: const ValueKey('picked-keys-repeat-plus'),
          icon: const Icon(Icons.add, size: 16),
          visualDensity: VisualDensity.compact,
          onPressed: _repeatTimes < 50 ? () {
            _repeatTimes++;
            app.notifyListeners();
          } : null,
        ),
      ]),
      Text(
          canLoop
              ? 'Loop: they are the last keys - over and over to the end. Repeat ×N: again right after themselves, what comes after moves later.'
              : 'Loop: over and over up to the next key. Repeat ×N: again right after themselves, what comes after moves later.',
          style: const TextStyle(fontSize: 11, color: Colors.grey)),
      // which keys they are in: the base or a key layer - a tap moves them.
      if (at >= 0)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            const Text('Keys in', style: TextStyle(fontSize: 12)),
            for (var n = 0; n <= layers; n++)
              ChoiceChip(
                key: ValueKey('picked-keys-in-$n'),
                label: Text(n == 0 ? 'Base' : 'Layer $n'),
                selected: at == n,
                showCheckmark: false,
                visualDensity: const VisualDensity(horizontal: -3, vertical: -3),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                labelStyle: const TextStyle(fontSize: 12),
                onSelected: (_) {
                  if (at != n) app.moveSelectedKeysToAnimLayer(n);
                },
              ),
            ActionChip(
              key: const ValueKey('picked-keys-in-new'),
              avatar: const Icon(Icons.add, size: 14),
              label: const Text('New layer'),
              visualDensity: const VisualDensity(horizontal: -3, vertical: -3),
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              labelStyle: const TextStyle(fontSize: 12),
              onPressed: () => app.moveSelectedKeysToAnimLayer(null),
            ),
          ]),
        ),
    ];
  }

  /// The segment (key index from) the playhead is in, or the first.
  static int _segmentAt(Track t, int f) {
    final ks = t.keyframes;
    for (var i = 0; i + 1 < ks.length; i++) {
      if (f >= ks[i].frame && f < ks[i + 1].frame) {
        // in a drawn way: its ease is its end key's (the whole way).
        var j = i;
        while (j + 1 < ks.length - 1 && ks[j + 1].passive) {
          j++;
        }
        return j;
      }
    }
    return 0;
  }

  Widget _trackSection(
      BuildContext context, Layer layer, String label, Track track) {
    // a drawn way's own points (free move) aren't listed: only its keys.
    final sortedKfs = [for (final k in track.keyframes) if (!k.passive) k]
      ..sort((a, b) => a.frame.compareTo(b.frame));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(label[0].toUpperCase() + label.substring(1), style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(width: 8),
              // a frame number, + to key the field there (its current value).
              _AddKeyAt(
                key: ValueKey('add-key-at-$label'),
                onAdd: (f) {
                  if (track.keyframes.any((k) => k.frame == f)) return;
                  app.pushUndo();
                  final v = evaluateTrack(app.project, track, f.toDouble(), layer);
                  track.keyframes
                    ..add(Keyframe(frame: f, value: v is List ? List<double>.from(v) : v))
                    ..sort((a, b) => a.frame.compareTo(b.frame));
                  if (track.spatial) autoComputeTangents(track);
                  app.commitEdit();
                },
              ),
              const Spacer(),
              // its own ease (this parameter only).
              if (sortedKfs.length >= 2)
                IconButton(
                  key: ValueKey('track-ease-$label'),
                  icon: const Icon(Icons.show_chart, size: 18),
                  tooltip: 'its own ease',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => openEase(context,
                      app: app,
                      track: track,
                      componentCount: track.defaultValue is List ? (track.defaultValue as List).length : 1,
                      segment: _segmentAt(track, layerLocalFrame(layer, app.currentFrame).round())),
                ),
              // show / hide its keys on the timeline.
              IconButton(
                key: ValueKey('track-eye-$label'),
                icon: Icon(track.hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 18),
                tooltip: track.hidden ? 'show its keys on the timeline' : 'hide its keys on the timeline',
                visualDensity: VisualDensity.compact,
                onPressed: () {
                  app.pushUndo();
                  track.hidden = !track.hidden;
                  app.commitEdit();
                },
              ),
              const Text('Loop', style: TextStyle(fontSize: 12)),
              Checkbox(
                value: track.loop,
                onChanged: (_) {
                  app.pushUndo();
                  setTrackLoop(track, label, on: !track.loop);
                  app.commitEdit();
                },
              ),
              // on from where it ended, not back to the start.
              if (track.loop)
                IconButton(
                  key: ValueKey('loop-offset-$label'),
                  icon: Icon(Icons.trending_up, size: 18, color: track.loopMode == 'offset' ? Colors.amber : Colors.grey),
                  tooltip: track.loopMode == 'offset' ? 'loops on from where it ended' : 'loops back to the start',
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    app.pushUndo();
                    setTrackLoop(track, label, mode: track.loopMode == 'offset' ? 'repeat' : 'offset');
                    app.commitEdit();
                  },
                ),
            ],
          ),
          if (sortedKfs.isEmpty)
            const Padding(
              padding: EdgeInsets.only(bottom: 4),
              child: Text('no keyframes',
                  style: TextStyle(color: Colors.grey, fontSize: 12)),
            )
          else
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final k in sortedKfs)
                  _keyframeRow(context, layer, track, k)
              ],
            ),
          const Divider(height: 16),
        ],
      ),
    );
  }

  Widget _keyframeRow(
      BuildContext context, Layer layer, Track track, Keyframe k) {
    final globalFrame = k.frame + layer.startFrame;
    final isCurrent = app.currentFrame == globalFrame;
    return Material(
      color: isCurrent
          ? Theme.of(context).colorScheme.primaryContainer
          : Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => app.setFrame(globalFrame),
        onLongPress: () => _showRetimeDialog(context, layer, track, k),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${k.frame}'),
              const SizedBox(width: 6),
              InkWell(
                onTap: () {
                  app.pushUndo();
                  track.keyframes.remove(k);
                  if (track.spatial) autoComputeTangents(track);
                  app.commitEdit();
                },
                child: const Icon(Icons.close, size: 14),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showRetimeDialog(
      BuildContext context, Layer layer, Track track, Keyframe k) async {
    final controller = TextEditingController(text: '${k.frame}');
    final result = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Move keyframe to frame'),
        content: TextField(
            controller: controller,
            keyboardType: TextInputType.number,
            autofocus: true),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, int.tryParse(controller.text)),
              child: const Text('Move')),
        ],
      ),
    );
    if (result == null) return;
    app.pushUndo();
    k.frame = result.clamp(0, layer.durationFrames);
    track.keyframes.sort((a, b) => a.frame.compareTo(b.frame));
    if (track.spatial) autoComputeTangents(track);
    app.commitEdit();
  }
}

class _AddKeyAt extends StatefulWidget {
  final void Function(int frame) onAdd;
  const _AddKeyAt({super.key, required this.onAdd});

  @override
  State<_AddKeyAt> createState() => _AddKeyAtState();
}

class _AddKeyAtState extends State<_AddKeyAt> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _add() {
    final f = int.tryParse(_c.text.trim());
    if (f == null || f < 0) return;
    widget.onAdd(f);
    _c.clear();
  }

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(
          width: 48,
          height: 28,
          child: TextField(
            key: const ValueKey('add-key-field'),
            controller: _c,
            keyboardType: TextInputType.number,
            style: const TextStyle(fontSize: 12),
            decoration: const InputDecoration(isDense: true, hintText: 'frame', contentPadding: EdgeInsets.all(6)),
            onSubmitted: (_) => _add(),
          ),
        ),
        IconButton(
          key: const ValueKey('add-key-plus'),
          icon: const Icon(Icons.add, size: 16),
          tooltip: 'add a key at that frame',
          visualDensity: VisualDensity.compact,
          onPressed: _add,
        ),
        const SizedBox(width: 4),
      ]);
}
