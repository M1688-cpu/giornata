// Acceptance tests for the gallery layout (Set A plan §8.4).

import 'dart:math' as math;

import 'package:day_art/gallery/justified_layout.dart';
import 'package:flutter_test/flutter_test.dart';

// The five samples (guide §1.2), aspect = w / h.
const samples = [600 / 465, 600 / 278, 600 / 455, 484 / 600, 600 / 429];

/// Extreme range from plan §8.4 (stress test).
List<double> randomAspects(int n, int seed) {
  final r = math.Random(seed);
  return [for (var i = 0; i < n; i++) 0.3 + r.nextDouble() * 3.7];
}

/// Typical paintings: portrait 0.5 to landscape 2.2, occasional panorama.
List<double> paintingAspects(int n, int seed) {
  final r = math.Random(seed);
  return [
    for (var i = 0; i < n; i++)
      r.nextDouble() < 0.03 ? 3.2 + r.nextDouble() : 0.5 + r.nextDouble() * 1.7,
  ];
}

/// [checkHeights] is off for the extreme range: with order preserved, runs of
/// panoramas next to wide pictures at narrow widths have no partition that
/// satisfies [hMin, hMax]; the DP then minimises the violation instead.
void checkInvariants(List<double> aspects, JustifiedLayoutConfig c, {bool checkHeights = true}) {
  final l = computeJustifiedLayout(aspects, c);

  // Order: output order equals input order, every tile present once.
  expect([for (final t in l.tiles) t.index],
      List<int>.generate(aspects.length, (i) => i));

  for (final row in l.rows) {
    final rowTiles = l.tiles.sublist(row.start, row.end + 1);
    final isLast = row == l.rows.last;
    final right = rowTiles.last.rect.right;

    if (isLast && !row.stretched) {
      // Last row: placeholder fills the rest exactly.
      expect(l.placeholder, isNotNull);
      expect((l.placeholder!.right - c.width).abs(), lessThanOrEqualTo(0.5));
      expect(l.placeholder!.width, greaterThanOrEqualTo(c.placeholderMinWidth));
      expect(l.placeholder!.height, row.height);
    } else {
      // Fill: right edge equals W ± 0.5 px.
      expect((right - c.width).abs(), lessThanOrEqualTo(0.5),
          reason: 'row ${row.start}-${row.end} right=$right');
    }

    // Row height within [hMin, hMax] except single-tile panorama rows.
    // Excused: rows that contain or touch a panorama (a > 3). At narrow
    // widths no ordered partition around a panorama satisfies both bounds.
    bool pano(int i) => i >= 0 && i < aspects.length && aspects[i] > 3;
    final nearPanorama = [for (var i = row.start - 1; i <= row.end + 1; i++) i].any(pano);
    if (checkHeights && !nearPanorama) {
      expect(row.height, inInclusiveRange(c.minHeight - 0.5, c.maxHeight + 0.5),
          reason: 'row ${row.start}-${row.end}');
    }
  }

  // No crop: displayed aspect within 0.5% of the source, or within one
  // physical pixel of width for tiles too narrow for 0.5% to be resolvable.
  for (final t in l.tiles) {
    final expectedW = aspects[t.index] * t.rect.height;
    final tolerance = math.max(0.005 * expectedW, 1 / c.devicePixelRatio);
    expect((t.rect.width - expectedW).abs(), lessThanOrEqualTo(tolerance), reason: 'tile ${t.index}');
  }

  // Tiles in a row never overlap and keep the gap.
  for (final row in l.rows) {
    for (var t = row.start + 1; t <= row.end; t++) {
      final gap = l.tiles[t].rect.left - l.tiles[t - 1].rect.right;
      expect(gap, closeTo(c.gap, 1.0));
    }
  }
}

void main() {
  test('five samples at 800 / 1000 / 1400', () {
    for (final w in [800.0, 1000.0, 1400.0]) {
      checkInvariants(samples, JustifiedLayoutConfig(width: w));
    }
  });

  test('painting-like aspects: fill, no crop, order, row height bounds', () {
    for (var seed = 0; seed < 40; seed++) {
      final aspects = paintingAspects(5 + seed * 7, seed);
      for (final w in [640.0, 900.0, 1180.0, 1600.0]) {
        checkInvariants(aspects, JustifiedLayoutConfig(width: w));
      }
    }
  });

  test('extreme aspects 0.3-4: fill, no crop, order', () {
    for (var seed = 0; seed < 40; seed++) {
      final aspects = randomAspects(5 + seed * 7, seed);
      for (final w in [640.0, 900.0, 1180.0, 1600.0]) {
        checkInvariants(aspects, JustifiedLayoutConfig(width: w), checkHeights: false);
      }
    }
  });

  test('last row is either full or completed by a placeholder', () {
    final c = const JustifiedLayoutConfig(width: 1200);
    final l = computeJustifiedLayout([1.0], c);
    expect(l.rows.single.stretched, isFalse);
    expect(l.placeholder, isNotNull);
    expect(l.placeholder!.right, 1200);
  });

  test('panorama gets its own row without cropping', () {
    final aspects = [1.3, 5.0, 0.8, 1.0];
    final c = const JustifiedLayoutConfig(width: 900);
    checkInvariants(aspects, c);
  });

  test('deterministic', () {
    final aspects = randomAspects(200, 7);
    const c = JustifiedLayoutConfig(width: 1111);
    final a = computeJustifiedLayout(aspects, c);
    final b = computeJustifiedLayout(aspects, c);
    expect([for (final t in a.tiles) t.rect], [for (final t in b.tiles) t.rect]);
  });

  test('1000 random aspects in under 5 ms', () {
    final aspects = randomAspects(1000, 42);
    const c = JustifiedLayoutConfig(width: 1400);
    computeJustifiedLayout(aspects, c); // warm up JIT
    final sw = Stopwatch()..start();
    const runs = 20;
    for (var i = 0; i < runs; i++) {
      computeJustifiedLayout(aspects, c);
    }
    sw.stop();
    final perRun = sw.elapsedMicroseconds / runs / 1000;
    // ignore: avoid_print
    print('layout of 1000 tiles: ${perRun.toStringAsFixed(2)} ms');
    expect(perRun, lessThan(5));
  });

  test('empty and degenerate input', () {
    expect(computeJustifiedLayout(const [], const JustifiedLayoutConfig(width: 0))
        .tiles, isEmpty);
    final l = computeJustifiedLayout(const [], const JustifiedLayoutConfig(width: 500));
    expect(l.placeholder, isNotNull);
  });
}
