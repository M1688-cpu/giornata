// Justified-rows gallery layout (Set A plan §8, R7).
//
// Equal-height rows, each stretched to exactly fill the container width,
// artwork never cropped, input order preserved. Row breaks are chosen by a
// linear-partition dynamic programme that minimises the squared log
// deviation of every row height from the target height.
//
// Pure function: identical input always yields identical output.

import 'dart:math' as math;
import 'dart:ui' show Rect;

class JustifiedLayoutConfig {
  const JustifiedLayoutConfig({
    required this.width,
    this.gap = 16,
    this.rowGap,
    this.targetHeight = 220,
    this.minHeight = 140,
    this.maxHeight = 320,
    this.maxPerRow = 12,
    this.captionHeight = 0,
    this.placeholderMinWidth = 160,
    this.lastRowFillThreshold = 0.7,
    this.devicePixelRatio = 2,
  });

  /// Container width W.
  final double width;

  /// Horizontal gap g between tiles in a row.
  final double gap;

  /// Vertical gap between rows (defaults to [gap]).
  final double? rowGap;

  /// Target row height h*.
  final double targetHeight;
  final double minHeight;
  final double maxHeight;

  /// k: maximum tiles in one row. 12 rather than 8 so runs of portraits on
  /// wide windows can still fill a row below [maxHeight].
  final int maxPerRow;

  /// Space reserved under each row's images for title / artist captions.
  final double captionHeight;

  /// The trailing placeholder card is never narrower than this.
  final double placeholderMinWidth;

  /// If the last row laid out at h* covers less than this fraction of W it is
  /// not stretched; a placeholder card fills the rest.
  final double lastRowFillThreshold;

  /// Edges are snapped to the physical pixel grid to avoid 1 px seams.
  final double devicePixelRatio;

  double get effectiveRowGap => rowGap ?? gap;
}

class JustifiedTile {
  const JustifiedTile(this.index, this.rect);

  /// Index into the input aspect-ratio list.
  final int index;

  /// Image rectangle (caption area, if any, sits directly below it).
  final Rect rect;
}

class JustifiedRow {
  const JustifiedRow({
    required this.start,
    required this.end,
    required this.top,
    required this.height,
    required this.stretched,
  });

  /// Inclusive index range of the tiles in this row.
  final int start;
  final int end;
  final double top;

  /// Image height of the row (caption excluded).
  final double height;

  /// False only for an unstretched last row followed by a placeholder.
  final bool stretched;

  int get length => end - start + 1;
}

class JustifiedLayout {
  const JustifiedLayout({
    required this.tiles,
    required this.rows,
    required this.placeholder,
    required this.totalHeight,
    required this.width,
  });

  static const empty = JustifiedLayout(
      tiles: [], rows: [], placeholder: null, totalHeight: 0, width: 0);

  final List<JustifiedTile> tiles;
  final List<JustifiedRow> rows;

  /// Trailing placeholder card (image area only), or null.
  final Rect? placeholder;
  final double totalHeight;
  final double width;
}

/// Computes the layout for artworks with the given aspect ratios (w / h).
JustifiedLayout computeJustifiedLayout(
  List<double> aspects,
  JustifiedLayoutConfig c, {
  bool wantPlaceholder = true,
}) {
  final n = aspects.length;
  final w = c.width;
  if (w <= 0) return JustifiedLayout.empty;
  if (n == 0) {
    if (!wantPlaceholder) return JustifiedLayout.empty;
    final h = _snap(c.targetHeight, c.devicePixelRatio);
    return JustifiedLayout(
      tiles: const [],
      rows: const [],
      placeholder: Rect.fromLTWH(0, 0, w, h),
      totalHeight: h + c.captionHeight,
      width: w,
    );
  }

  final a = [for (final x in aspects) (x.isFinite && x > 0) ? x : 1.0];
  final prefix = List<double>.filled(n + 1, 0);
  for (var i = 0; i < n; i++) {
    prefix[i + 1] = prefix[i] + a[i];
  }
  double sumA(int i, int j) => prefix[j + 1] - prefix[i];
  double fillHeight(int i, int j) => (w - c.gap * (j - i)) / sumA(i, j);

  double rowCost(int i, int j) {
    final m = j - i + 1;
    final h = fillHeight(i, j);
    if (h <= 0) return double.infinity;
    final d = math.log(h / c.targetHeight);
    var cost = m * d * d;
    // Steep penalty proportional to the violation (no flat per-row constant,
    // which would favour one badly broken row over two slightly broken ones).
    if (h < c.minHeight) {
      cost += 1000 * math.log(c.minHeight / h);
    } else if (h > c.maxHeight) {
      cost += 1000 * math.log(h / c.maxHeight);
    }
    return cost;
  }

  // The last row may stay at h* (unstretched) when it is short enough, so a
  // short last row costs nothing.
  double lastRowCost(int i, int j) {
    final h = fillHeight(i, j);
    if (h >= c.targetHeight) return 0;
    return rowCost(i, j);
  }

  final best = List<double>.filled(n + 1, double.infinity);
  final from = List<int>.filled(n + 1, 0);
  best[0] = 0;
  for (var j = 0; j < n; j++) {
    final lo = math.max(0, j - c.maxPerRow + 1);
    for (var i = j; i >= lo; i--) {
      final prev = best[i];
      if (prev == double.infinity) continue;
      final cost = prev + (j == n - 1 ? lastRowCost(i, j) : rowCost(i, j));
      if (cost < best[j + 1]) {
        best[j + 1] = cost;
        from[j + 1] = i;
      }
    }
  }

  final breaks = <(int, int)>[];
  for (var j = n; j > 0; j = from[j]) {
    breaks.add((from[j], j - 1));
  }
  final ranges = breaks.reversed.toList();

  final dpr = c.devicePixelRatio;
  final tiles = <JustifiedTile>[];
  final rows = <JustifiedRow>[];
  Rect? placeholder;
  var y = 0.0;

  for (var r = 0; r < ranges.length; r++) {
    final (i, j) = ranges[r];
    final isLast = r == ranges.length - 1;
    var h = fillHeight(i, j);
    var stretched = true;

    if (isLast && h > c.targetHeight) {
      // Natural width at h*.
      final natural = sumA(i, j) * c.targetHeight + c.gap * (j - i);
      final remaining = w - natural - c.gap;
      final short = natural < w * c.lastRowFillThreshold;
      if (wantPlaceholder && short && remaining >= c.placeholderMinWidth) {
        h = c.targetHeight;
        stretched = false;
      } else if (!wantPlaceholder && h > c.maxHeight) {
        h = c.targetHeight;
        stretched = false;
      }
    }

    final top = _snap(y, dpr);
    final rowH = h; // height unsnapped: snapping it would distort wide tiles
    var x = 0.0;
    for (var t = i; t <= j; t++) {
      final tw = a[t] * h;
      final left = _snap(x, dpr);
      final isRowEnd = t == j;
      final right = (isRowEnd && stretched) ? w : _snap(x + tw, dpr);
      tiles.add(JustifiedTile(t, Rect.fromLTRB(left, top, right, top + rowH)));
      x += tw + c.gap;
    }
    if (!stretched) {
      final left = _snap(x, dpr);
      placeholder = Rect.fromLTRB(left, top, w, top + rowH);
    }
    rows.add(JustifiedRow(
        start: i, end: j, top: top, height: rowH, stretched: stretched));
    y = top + rowH + c.captionHeight + (isLast ? 0 : c.effectiveRowGap);
  }

  return JustifiedLayout(
    tiles: tiles,
    rows: rows,
    placeholder: placeholder,
    totalHeight: y,
    width: w,
  );
}

double _snap(double v, double dpr) => (v * dpr).roundToDouble() / dpr;
