/// The timeline's detail rows under the focused layer: one thin line per
/// effect (its time range, editable) and the expanded key view (one row
/// per params tab, lines between keys showing where the animation runs).
library;

import 'dart:math' as math;

import '../core/interpolation.dart' show loopStopFrame, loopStartKey;
import '../ui_geometry/keyframe_strip.dart' show visitLayerTracksNamed;
import 'effect_panel.dart';
import 'filter_units.dart';
import 'project.dart';

/// One effect's time range (local frames, inclusive). `filter`: a
/// filter part or a match (the Filters tab's), not an effect.
class EffectSpan {
  final String id, label;
  final int start, end;
  final bool filter;
  const EffectSpan(this.id, this.label, this.start, this.end, {this.filter = false});
}

const _motionLabels = {
  'motionBlur': 'motion blur',
  'wiggle': 'wiggle',
  'pendulum': 'pendulum',
  'swing': 'swing',
  'timeQuantize': 'time steps',
};

/// Every effect of the layer, in the Effects tab's order, with its range
/// (the whole layer when it has none).
List<EffectSpan> effectSpans(Layer layer) => [
      for (final id in effectPanelEntries(layer))
        () {
          final r = layer.effectRanges[id];
          final label = _motionLabels[id] ??
              layer.effectStack.where((i) => i.id == id).map((i) => i.effectId.replaceAll('_', ' ')).firstOrNull ??
              id;
          return EffectSpan(id, label, r?[0] ?? 0, r?[1] ?? layer.durationFrames);
        }(),
      // the filters switched on: each part its own line, the whole layer
      // until its edges are moved.
      for (final (id, label) in filterEntries(layer))
        EffectSpan(id, label, layer.effectRanges[id]?[0] ?? 0, layer.effectRanges[id]?[1] ?? layer.durationFrames,
            filter: true),
    ];

/// Where the layer an entry is tied to runs, in this layer's own frames
/// (null: not tied, or that layer is gone).
(int, int)? boundSpan(Project project, Layer layer, String id) {
  final b = layer.effectBinds[id];
  if (b == null) return null;
  final o = findLayer(project, b);
  if (o == null) return null;
  return (o.startFrame - layer.startFrame, o.startFrame + o.durationFrames - layer.startFrame);
}

/// Ties an entry to another layer's time (null: unties it).
void setEffectBind(Layer layer, String id, String? otherId) {
  if (otherId == null || otherId == layer.id) {
    layer.effectBinds.remove(id);
  } else {
    layer.effectBinds[id] = otherId;
  }
}

/// Sets an effect's range (clamped to the layer, at least one frame);
/// a range covering the whole layer is stored as none.
void setEffectRange(Layer layer, String id, int start, int end) {
  final d = layer.durationFrames;
  var s = start.clamp(0, d), e = end.clamp(0, d);
  if (e < s) (s, e) = (e, s);
  if (e == s) e < d ? e++ : s--;
  if (s <= 0 && e >= d) {
    layer.effectRanges.remove(id);
  } else {
    layer.effectRanges[id] = [s, e];
  }
}

/// One mask's time (local frames, inclusive).
class MaskSpan {
  final int index, start, end;
  const MaskSpan(this.index, this.start, this.end);
}

/// Every mask of the layer with its time (the whole layer when it has
/// none).
List<MaskSpan> maskSpans(Layer layer) => [
      for (var i = 0; i < layer.masks.length; i++)
        MaskSpan(i, layer.masks[i].range?[0] ?? 0, layer.masks[i].range?[1] ?? layer.durationFrames),
    ];

/// Sets a mask's time (clamped to the layer, at least one frame); the
/// whole layer is stored as none.
void setMaskRange(Layer layer, int index, int start, int end) {
  final d = layer.durationFrames;
  var s = start.clamp(0, d), e = end.clamp(0, d);
  if (e < s) (s, e) = (e, s);
  if (e == s) e < d ? e++ : s--;
  layer.masks[index].range = s <= 0 && e >= d ? null : [s, e];
}

/// The expanded key view's rows, in this order (each with its own colour
/// and key shape in the UI); matches the params tab of the same name.
const keyDetailTabs = ['Movement', 'Effects', 'Masks', 'Figures', 'Filters', 'Audio', 'Text', 'Line'];

/// The row of an animation layer's keys in the expanded key view (each
/// layer its own row, so its spans are its own keys' - A..C and B..D, not
/// A..B, B..C, C..D of everything mixed).
String animLayerRow(int n) => 'Layer $n';

String keyDetailTabOf(String trackName) {
  final layered = RegExp(r' \+(\d+)$').firstMatch(trackName);
  if (layered != null) return animLayerRow(int.parse(layered.group(1)!));
  if (trackName.startsWith('mask ')) return 'Masks';
  if (trackName.startsWith('glow ')) return 'Figures';
  if (trackName == 'volume') return 'Audio';
  if (trackName == 'lens angle') return 'Masks';
  if (trackName == 'trail drawing') return 'Drawing';
  if (trackName.startsWith('match ') || trackName == 'choke' || trackName == 'edge fade' || trackName == 'mosaic') return 'Filters';
  if (trackName == 'negative' ||
      trackName == 'filter blur' ||
      trackName == 'fractal warp' ||
      trackName == 'vignette' ||
      trackName == 'brightness' ||
      trackName == 'contrast') {
    return 'Filters';
  }
  if (trackName == 'shadow echo fade') return 'Figures';
  if (trackName == 'text' || trackName.startsWith('text ')) return 'Text';
  if (trackName.startsWith('line ')) return 'Line';
  if (const {'anchor', 'rotation', 'scale', 'opacity', 'path', 'extend'}.contains(trackName.split(' ').first)) return 'Movement';
  return 'Effects'; // effect params, the pendulum grip
}

/// Tab -> its keys' local frames (sorted, unique); tabs without keys are
/// left out.
Map<String, List<int>> keyDetailRows(Layer layer) {
  final out = <String, Set<int>>{};
  visitLayerTracksNamed(layer, (name, trk) {
    if (trk.keyframes.isEmpty) return;
    // a free move's own points: not shown here.
    out.putIfAbsent(keyDetailTabOf(name), () => {}).addAll(trk.keyframes.where((k) => !k.passive).map((k) => k.frame));
  });
  final layerRows = out.keys.where((k) => k.startsWith('Layer ')).toList()
    ..sort((a, b) => int.parse(a.substring(6)).compareTo(int.parse(b.substring(6))));
  return {
    for (final t in keyDetailTabs)
      if (out[t] != null) ...{
        t: (out[t]!.toList()..sort()),
        // the animation layers right under the Movement row.
        if (t == 'Movement')
          for (final r in layerRows) r: (out[r]!.toList()..sort()),
      },
    if (out['Movement'] == null)
      for (final r in layerRows) r: (out[r]!.toList()..sort()),
  };
}

/// One line of the expanded key view: between two consecutive keys of
/// ONE parameter (`track`) - an anchor keyed at A and D and a rotation at
/// B and C give A..D and B..C, never A..B or C..D.
class KeySpan {
  final String track;
  final int a, b;
  const KeySpan(this.track, this.a, this.b);
}

/// Every parameter's lines, per row (the rows of keyDetailRows).
Map<String, List<KeySpan>> keyDetailSpans(Layer layer) {
  final out = <String, List<KeySpan>>{};
  visitLayerTracksNamed(layer, (name, trk) {
    final frames = trk.keyframes.where((k) => !k.passive).map((k) => k.frame).toSet().toList()..sort();
    if (frames.length < 2) return;
    final row = out.putIfAbsent(keyDetailTabOf(name), () => []);
    for (var i = 0; i < frames.length - 1; i++) {
      // nothing changes between them: no line joins them.
      if (!keysChangeBetween(trk, frames[i], frames[i + 1])) continue;
      row.add(KeySpan(name, frames[i], frames[i + 1]));
    }
  });
  return out;
}

/// Whether `trk` changes between its keys at local frames `a` and `b`:
/// a key there (its own or a free move's point) holds another value, or
/// the way between them bends (a path's handles).
bool keysChangeBetween(Track trk, int a, int b) {
  final ks = trk.keyframes.where((k) => k.frame >= a && k.frame <= b).toList();
  if (ks.length < 2) return false;
  final v0 = ks.first.value;
  for (final k in ks) {
    if (!_sameValue(k.value, v0)) return true;
    final t = k.spatialTangent;
    // only the handles pointing into the stretch count.
    if ((k.frame > a && t.inTan.any((x) => x.abs() > 1e-9)) || (k.frame < b && t.outTan.any((x) => x.abs() > 1e-9))) {
      return true;
    }
  }
  return false;
}

bool _sameValue(Object? x, Object? y) {
  if (x is num && y is num) return (x - y).abs() < 1e-9;
  if (x is List && y is List) {
    if (x.length != y.length) return false;
    for (var i = 0; i < x.length; i++) {
      if (!_sameValue(x[i], y[i])) return false;
    }
    return true;
  }
  return x == y;
}

/// Deletes the keys at local frames `a` and `b` (the two ends of a
/// selected line) - of that line's own parameter (`track`), or of every
/// parameter of the row without one.
void deleteKeyDetailSpan(Layer layer, String tab, int a, int b, {String? track}) {
  visitLayerTracksNamed(layer, (name, trk) {
    if (keyDetailTabOf(name) != tab) return;
    if (track != null && name != track) return;
    trk.keyframes.removeWhere((k) => k.frame == a || k.frame == b);
  });
}

/// Moves the keys of a selected line: the one at `a` by `da` and the one
/// at `b` by `db` (local frames) - of `track`, or of every parameter of
/// the row. A key never lands on or past its neighbour. Returns the new
/// ends.
(int, int) moveKeyDetailSpan(Layer layer, String tab, int a, int b, int da, int db, {String? track}) {
  // how far the ends may go: not onto the neighbouring keys (or each other).
  var minA = -(1 << 30), maxB = 1 << 30;
  visitLayerTracksNamed(layer, (name, trk) {
    if (keyDetailTabOf(name) != tab || (track != null && name != track)) return;
    for (final k in trk.keyframes) {
      if (k.frame < a) minA = math.max(minA, k.frame + 1);
      if (k.frame > b) maxB = math.min(maxB, k.frame - 1);
    }
  });
  var na = (a + da).clamp(minA, maxB), nb = (b + db).clamp(minA, maxB);
  if (da != db) {
    // one edge: it stays on its side of the other.
    if (da != 0) na = math.min(na, b - 1);
    if (db != 0) nb = math.max(nb, a + 1);
  } else {
    // the whole line: keeps its length.
    final d = (na - a).abs() < (nb - b).abs() ? na - a : nb - b;
    na = a + d;
    nb = b + d;
  }
  visitLayerTracksNamed(layer, (name, trk) {
    if (keyDetailTabOf(name) != tab || (track != null && name != track)) return;
    final ka = trk.keyframes.where((k) => k.frame == a).toList(), kb = trk.keyframes.where((k) => k.frame == b).toList();
    for (final k in ka) {
      k.frame = na;
    }
    for (final k in kb) {
      k.frame = nb;
    }
    trk.keyframes.sort((x, y) => x.frame.compareTo(y.frame));
  });
  return (na, nb);
}

/// A parameter's loop limits for an offset loop (it stops before going
/// past them): sizes never below 0, opacity within 0..1.
({double? min, double? max}) loopLimitsFor(String name) {
  final n = name.toLowerCase();
  if (n.contains('opacity')) return (min: 0, max: 1);
  if (n.contains('scale') || n.contains('size') || n.contains('width') || n.contains('radius') || n.contains('blur')) {
    return (min: 0, max: null);
  }
  return (min: null, max: null);
}

/// Loop on / off and its mode for one parameter (its limits set by name).
void setTrackLoop(Track trk, String name, {bool? on, String? mode}) {
  if (on != null) trk.loop = on;
  if (mode != null) trk.loopMode = mode;
  final l = loopLimitsFor(name);
  trk.loopMin = l.min;
  trk.loopMax = l.max;
}

/// Every parameter with keys of `layer` (the key layers' too), by name.
Map<String, Track> keyedTracksOf(Layer layer) {
  final out = <String, Track>{};
  visitLayerTracksNamed(layer, (name, trk) {
    if (trk.keyframes.length >= 2) out[name] = trk;
  });
  return out;
}

/// Where the layer's offset loops stop inside it - global frames.
List<int> layerLoopStops(Layer layer) {
  final out = <int>{};
  visitLayerTracksNamed(layer, (name, trk) {
    final f = loopStopFrame(trk);
    if (f != null && f < layer.durationFrames) out.add(f + layer.startFrame);
  });
  return out.toList()..sort();
}

/// The loops' continuation on the key rows: per row, the repeated keys
/// (local frames) and lines after each looping parameter's last key -
/// to the layer's end, where its offset loop stops or where it stops
/// repeating (until frame); from its loop key on. Only to look at.
Map<String, ({List<int> keys, List<(int, int)> spans})> keyDetailLoopGhosts(Layer layer) {
  final out = <String, ({List<int> keys, List<(int, int)> spans})>{};
  visitLayerTracksNamed(layer, (name, trk) {
    if (!trk.loop) return;
    // the repeated part: from its loop key on (the keys before play once).
    final from = loopStartKey(trk).frame;
    final frames = trk.keyframes.where((k) => !k.passive && k.frame >= from).map((k) => k.frame).toSet().toList()..sort();
    if (frames.length < 2) return;
    final period = frames.last - frames.first;
    if (period <= 0) return;
    // where it stops repeating ("until frame"), or its offset loop stops.
    var end = math.min(loopStopFrame(trk) ?? layer.durationFrames, layer.durationFrames);
    final stop = trk.loopEnd;
    if (stop != null) end = math.min(end, stop);
    final row = out.putIfAbsent(keyDetailTabOf(name), () => (keys: <int>[], spans: <(int, int)>[]));
    for (var n = 1; frames.last + (n - 1) * period < end && n < 2000; n++) {
      for (var i = 0; i + 1 < frames.length; i++) {
        final a = frames[i] + n * period, b = frames[i + 1] + n * period;
        if (a >= end) break;
        row.spans.add((a, math.min(b, end)));
        if (b <= end) row.keys.add(b);
      }
    }
  });
  return out;
}

/// Loop range for every looping keyed parameter of `layer`: it repeats
/// from its key at local frame `from` (the keys before play once; null:
/// from its first) and stops repeating at local frame `end` (null: on to
/// the end). Each parameter takes its own key at or before `from`.
void setLayerLoopRange(Layer layer, {required int? from, required int? end}) {
  keyedTracksOf(layer).forEach((_, t) {
    if (!t.loop) return;
    t.loopFrom = from == null || from <= t.keyframes.first.frame ? null : from;
    t.loopEnd = end;
  });
}

/// The frames (local) a loop can start from: keys of the looping
/// parameters, their last ones left out.
List<int> loopStartFrames(Layer layer) {
  final out = <int>{};
  keyedTracksOf(layer).forEach((_, t) {
    if (!t.loop) return;
    for (var i = 0; i < t.keyframes.length - 1; i++) {
      if (!t.keyframes[i].passive) out.add(t.keyframes[i].frame);
    }
  });
  return out.toList()..sort();
}
