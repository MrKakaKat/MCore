import 'dart:typed_data';

import 'package:movement_core/effects/chroma_key.dart';
import 'package:movement_core/movement_core.dart';
import 'package:test/test.dart';

/// Chroma, connected only: a band along the edge of what was cut with a
/// key of its own.
void main() {
  // 40 x 40: green, a red square 10..29 with a 2 px olive fringe (8..9 and
  // 30..31), a green spot inside it (18..21) cut off from the outside.
  const w = 40, h = 40;
  Uint8List image() {
    final b = Uint8List(w * h * 4);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final o = (y * w + x) * 4;
        final inSq = x >= 10 && x < 30 && y >= 10 && y < 30;
        final inFringe = x >= 8 && x < 32 && y >= 8 && y < 32 && !inSq;
        final spot = x >= 18 && x < 22 && y >= 18 && y < 22;
        final c = spot ? [0, 255, 0] : inSq ? [255, 0, 0] : inFringe ? [110, 170, 0] : [0, 255, 0];
        b[o] = c[0];
        b[o + 1] = c[1];
        b[o + 2] = c[2];
        b[o + 3] = 255;
      }
    }
    return b;
  }

  ChromaKey key() => ChromaKey(enabled: true, color: '#00ff00', strength: 0.4, softness: 0.05)
    ..contiguous = true
    ..seed = [0.01, 0.01];

  test('the band takes the fringe; deeper in and the cut-off spot stay', () {
    final img = image();
    final plain = chromaKeepMap(img, w, h, key());
    expect(plain[0], 0, reason: 'background cut');
    expect(plain[9 * w + 20], greaterThan(0.5), reason: 'the fringe left by the main key');
    final banded = chromaKeepMap(img, w, h, key()
      ..edgeDepth = 3
      ..edgeStrength = 1
      ..edgeSoftness = 0.1);
    expect(banded[9 * w + 20], lessThan(0.1), reason: 'the fringe taken in the band');
    expect(banded[8 * w + 20], lessThan(0.1));
    expect(banded[20 * w + 20], 1, reason: 'the green spot inside: not connected, and too deep');
    expect(banded[15 * w + 15], 1, reason: 'red stays');
  });

  test('a bright strand at the very edge does not float apart from the object', () {
    // the outer fringe row (y 8) bright white, the inner one (y 9) olive.
    final img = image();
    for (var x = 8; x < 32; x++) {
      final o = (8 * w + x) * 4;
      img[o] = img[o + 1] = img[o + 2] = 255;
    }
    final banded = chromaKeepMap(img, w, h, key()
      ..edgeDepth = 3
      ..edgeStrength = 1
      ..edgeSoftness = 0.1);
    expect(banded[9 * w + 20], lessThan(0.1), reason: 'the olive fringe taken');
    expect(banded[8 * w + 20], lessThan(0.1), reason: 'so the white strand outside it goes too');
    expect(banded[11 * w + 20], greaterThan(0.5), reason: 'red stays');
  });

  test('a light halo between an orange object and a dark background: gone, no pale rim left', () {
    // 60 x 60: dark background; an orange disc (radius 20) with a 2 px
    // pale halo round it (light, a little green).
    const w = 60, h = 60;
    final img = Uint8List(w * h * 4);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final o = (y * w + x) * 4;
        final r = ((x - 30) * (x - 30) + (y - 30) * (y - 30)).toDouble();
        final c = r <= 400 ? [220, 130, 70] : r <= 22 * 22 ? [210, 225, 170] : [20, 15, 10];
        img[o] = c[0];
        img[o + 1] = c[1];
        img[o + 2] = c[2];
        img[o + 3] = 255;
      }
    }
    final ck = ChromaKey(enabled: true, color: '#140f0a', strength: 0.3, softness: 0.05)
      ..contiguous = true
      ..seed = [0.01, 0.01]
      ..edgeDepth = 4
      ..edgeStrength = 1
      ..edgeSoftness = 0.3;
    final out = chromaKeyedCopy(img, w, h, ck);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final o = (y * w + x) * 4;
        if (out[o + 3] < 128) continue;
        // whatever still shows: orange-ish, never the pale halo.
        expect(out[o + 1], lessThan(190), reason: 'pale rim left at $x,$y: ${out.sublist(o, o + 4)}');
      }
    }
    // the middle of the object stays.
    expect(out[(30 * w + 30) * 4 + 3], 255);
    expect(out[(30 * w + 30) * 4], 220);
  });

  test('no edge from the connected key (it took nothing): the band does nothing', () {
    final img = image();
    final k = key()
      ..seed = [0.5, 0.3] // on the red: nothing of the key colour there
      ..edgeDepth = 5
      ..edgeStrength = 1;
    final m = chromaKeepMap(img, w, h, k);
    expect(m.every((v) => v == 1), isTrue);
  });

  test('saved and copied', () {
    final k = key()..edgeDepth = 4..edgeStrength = 0.7..edgeSoftness = 0.2;
    final j = chromaKeyFromJson(chromaKeyToJson(k));
    expect([j.edgeDepth, j.edgeStrength, j.edgeSoftness], [4, 0.7, 0.2]);
    expect(k.copy().edgeDepth, 4);
  });
}
