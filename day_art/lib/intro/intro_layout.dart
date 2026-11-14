// Intro layout engine (intro plan §1.3–§1.6). Pure computation: no
// widgets, text sizes come from an [IntroTextMeasurer]. Ported from
// design-refs/intro-shared.js with the plan's version 2 changes:
//
// - §1.5.1 picks the layout automatically: a large quiet area (busyness
//   ≤ 0.08, away from the subject and faces) → set 2 「留白大字」, else set 1
//   「角落题签」. Set 2 searches the same quiet-cell mask.
// - Rect statistics use summed-area tables; p90 / p10 luminance are
//   approximated by mean ± 1.28 σ (§1.5 performance note).
// - §1.6 fallback (kept < 70 % or a face must be cut): whole artwork fitted
//   over a blurred copy, set 1 text, the fitted artwork counts as subject.
//
// Coordinates are window points, origin top-left.

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset, Rect, Size;

import '../data/focus.dart';

// ---- inputs ---------------------------------------------------------------

enum IntroDevice { mac, tablet }

/// Set 1 「角落题签」 or set 2 「留白大字」 (§1.5.2).
enum IntroStyle { corner, roomy }

class SafeInsets {
  const SafeInsets(this.left, this.top, this.right, this.bottom);
  final double left, top, right, bottom;

  /// §1.5: Mac 64 pt top (traffic lights), 56 elsewhere; tablet 64 / 48 / 56.
  static SafeInsets of(IntroDevice d) =>
      d == IntroDevice.mac ? const SafeInsets(56, 64, 56, 56) : const SafeInsets(48, 64, 48, 56);

  Rect inside(Size w) => Rect.fromLTRB(left, top, w.width - right, w.height - bottom);
}

/// The intro's text (§1.5).
class IntroTexts {
  const IntroTexts({required this.dateLine, required this.title, required this.artistLine, this.hint = '点按开始欣赏'});
  final String dateLine;
  final String title;
  final String artistLine;
  final String hint;

  /// Title without 「（暂名）」; the artist line gets the year when it is a
  /// number, and 「题名暂定」 for a provisional title.
  factory IntroTexts.of({required String title, String? artist, String? year, required String dateLine}) {
    final provisional = title.contains('暂名');
    final clean = title.replaceAll(RegExp(r'[（(]暂名[）)]'), '').trim();
    final parts = [
      if (artist?.isNotEmpty == true) artist! else '画家未知',
      if (year != null && RegExp(r'^\d').hasMatch(year)) year,
      if (provisional) '题名暂定',
    ];
    return IntroTexts(dateLine: dateLine, title: clean, artistLine: parts.join(' · '));
  }

  /// Characters counted for the set 2 title size (「·」 included).
  int get titleLength => title.runes.length;
}

/// Measures text blocks with the real fonts (TextPainter in the app).
abstract class IntroTextMeasurer {
  /// Set 1: date 12/16 mono, title 44/52 serif, artist 16/24 (§1.5.2).
  Size cornerBlock(IntroTexts t);

  /// Set 2: title at [titleSize], artist 18/26, date 13/20; vertical lays
  /// the three out as right-to-left columns.
  Size roomyBlock(IntroTexts t, double titleSize, bool vertical);

  /// The hint 「点按开始欣赏」, 13/20.
  Size hint(String text);
}

// ---- outputs --------------------------------------------------------------

class IntroLayout {
  const IntroLayout({
    required this.style,
    required this.fallback,
    required this.t,
    required this.imageRect,
    required this.textBox,
    required this.titleSize,
    required this.vertical,
    required this.lightText,
    required this.textRgb,
    required this.titleShadow,
    required this.smallShadow,
    required this.scrim,
    required this.contrast,
    required this.hintBox,
    required this.hintLight,
    required this.tier,
    required this.kept,
    required this.facesCut,
    required this.total,
    required this.spaceRatio,
    required this.quietRect,
    required this.anchor,
    required this.window,
  });

  final IntroStyle style;

  /// §1.6: the artwork is fitted (not cropped) over a blurred copy of itself.
  final bool fallback;

  /// Crop offset along the overflowing axis (0 = left / top).
  final double t;

  /// Where the whole artwork is drawn: covering the window, or fitted with a
  /// 32 pt margin in the fallback.
  final Rect imageRect;

  /// The text block.
  final Rect textBox;

  /// Set 2 title size; null for set 1 (44 pt).
  final double? titleSize;
  final bool vertical;

  /// Light (#f6f4ef) or dark (#1a1917) text family.
  final bool lightText;

  /// Set 2: colour taken from the painting (§1.5.2), `0xRRGGBB`; set 1: the
  /// plain light or dark text colour.
  final int textRgb;

  /// Set 2: the title could not reach 3 : 1 and fell back to light / dark.
  final bool titleShadow;

  /// Set 2: artist and date are under 4.5 : 1 and get a soft shadow.
  final bool smallShadow;

  /// Set 1: contrast under 4.5 : 1, draw the local radial scrim.
  final bool scrim;

  /// Contrast of the chosen text colour against the worst background.
  final double contrast;
  final Rect hintBox;
  final bool hintLight;

  /// 0 avoids the subject band and faces; see §1.4.
  final int tier;
  final double kept;
  final int facesCut;
  final double total;

  /// §1.5.1 space ratio A and the largest quiet rectangle at t*.
  final double spaceRatio;
  final Rect? quietRect;

  /// Set 1 anchor, e.g. `BL` (bottom left).
  final String? anchor;
  final Size window;
}

/// §1.5.1 decision.
class SpaceDecision {
  const SpaceDecision(this.ratio, this.rect, this.roomy, this.t, this.keptMax);
  final double ratio;
  final Rect? rect;
  final bool roomy;
  final double t;
  final double keptMax;
}

// ---- engine ---------------------------------------------------------------

class IntroLayoutEngine {
  IntroLayoutEngine({required this.focus, required this.image, required this.device, required this.measurer});

  final FocusData focus;

  /// Pixel size (only the aspect matters).
  final Size image;
  final IntroDevice device;
  final IntroTextMeasurer measurer;

  static const n = FocusData.n;
  static const tau = 0.3;
  static const facePad = 0.35;
  static const cell = 16.0;
  static const bandPt = 24.0;
  static const quietBusy = 0.08;
  static const minSpace = 0.12;
  static const minSide = 160.0;
  static const fallbackKept = 0.7;
  static const switchGain = 0.15;

  static const light = (0xf6, 0xf4, 0xef);
  static const dark = (0x1a, 0x19, 0x17);

  late final Float64List _sal = Float64List.fromList([for (var i = 0; i < FocusData.cells; i++) focus.sal(i)]);
  late final double _salSum = _sal.fold(0.0, (a, b) => a + b);
  late final List<FaceBox> _faces = focus.faces;
  late final List<FaceBox> _padded = [
    for (final b in _faces)
      FaceBox(b.x - b.w * facePad, b.y - b.h * facePad, b.w * (1 + 2 * facePad), b.h * (1 + 2 * facePad)),
  ];

  // ---- §1.3 cover crop ------------------------------------------------------

  static Cover cover(Size img, Size win, double t) {
    final s = math.max(win.width / img.width, win.height / img.height);
    final dw = img.width * s, dh = img.height * s;
    return Cover(s, dw, dh, (dw - win.width) * t, (dh - win.height) * t, math.max(dw - win.width, dh - win.height), t);
  }

  List<double> offsets(Size win) =>
      cover(image, win, .5).over < 1 ? const [.5] : [for (var i = 0; i < 13; i++) i / 12];

  /// Share of the artwork's saliency inside the window (area-weighted).
  double kept(Cover g, Size win) {
    final uA = g.ox / g.dw, uB = (g.ox + win.width) / g.dw, vA = g.oy / g.dh, vB = (g.oy + win.height) / g.dh;
    var k = 0.0;
    for (var gy = 0; gy < n; gy++) {
      final ov = math.max(0.0, math.min(vB, (gy + 1) / n) - math.max(vA, gy / n)) * n;
      if (ov == 0) continue;
      for (var gx = 0; gx < n; gx++) {
        final ou = math.max(0.0, math.min(uB, (gx + 1) / n) - math.max(uA, gx / n)) * n;
        k += _sal[gy * n + gx] * ov * ou;
      }
    }
    return _salSum == 0 ? 1 : k / _salSum;
  }

  int facesCut(Cover g, Size win) => _faces.where((b) {
        final x0 = b.x * g.dw - g.ox, y0 = b.y * g.dh - g.oy;
        final x1 = (b.x + b.w) * g.dw - g.ox, y1 = (b.y + b.h) * g.dh - g.oy;
        return x0 < 0 || y0 < 0 || x1 > win.width || y1 > win.height;
      }).length;

  // ---- §1.4 window field ----------------------------------------------------

  Field field(Cover g, Size win) {
    final cols = (win.width / cell).ceil(), rows = (win.height / cell).ceil(), count = cols * rows;
    final o = Field(cols, rows, win);
    var ft = 0.0, cx = 0.0;
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final x = (c + .5) * cell, y = (r + .5) * cell;
        final u = (x + g.ox) / g.dw, v = (y + g.oy) / g.dh, i = r * cols + c;
        final k = (v * n).floor().clamp(0, n - 1) * n + (u * n).floor().clamp(0, n - 1);
        final f = _sal[k];
        o.f[i] = f;
        ft += f;
        cx += f * x;
        o.core[i] = f >= tau ? 1 : 0;
        o.lum[i] = focus.lum(k);
        o.busy[i] = focus.busy(k);
        o.r[i] = focus.rgb[k * 3].toDouble();
        o.g[i] = focus.rgb[k * 3 + 1].toDouble();
        o.b[i] = focus.rgb[k * 3 + 2].toDouble();
        for (final b in _padded) {
          if (u >= b.x && u <= b.x + b.w && v >= b.y && v <= b.y + b.h) {
            o.face[i] = 1;
            break;
          }
        }
      }
    }
    o.fTot = ft == 0 ? 1 : ft;
    o.cx = cx / o.fTot;
    o.dilate();
    o.quiet = Uint8List(count);
    for (var i = 0; i < count; i++) {
      o.quiet[i] = o.coreD[i] == 0 && o.face[i] == 0 && o.busy[i] <= quietBusy ? 1 : 0;
    }
    o.buildTables();
    return o;
  }

  /// §1.6 field: the fitted artwork is the subject; the blurred, darkened
  /// background is calm.
  Field fallbackField(Rect art, Cover g, Size win) {
    final o = field(g, win);
    for (var r = 0; r < o.rows; r++) {
      for (var c = 0; c < o.cols; c++) {
        final i = r * o.cols + c;
        final p = Offset((c + .5) * cell, (r + .5) * cell);
        final inside = art.contains(p);
        o.f[i] = inside ? 1 : 0;
        o.core[i] = inside ? 1 : 0;
        o.face[i] = 0;
        o.busy[i] = 0; // σ = 60 pt blur
        o.lum[i] *= 0.49; // black 30 % over the blur ≈ (0.7)² in linear light
        o.r[i] *= 0.7;
        o.g[i] *= 0.7;
        o.b[i] *= 0.7;
      }
    }
    o.fTot = o.f.fold(0.0, (a, b) => a + b);
    if (o.fTot == 0) o.fTot = 1;
    o.cx = art.center.dx;
    o.coreD.fillRange(0, o.coreD.length, 0);
    o.dilate();
    o.buildTables();
    return o;
  }

  /// Cover, kept saliency, cut faces and the field for one offset, built
  /// once per solve and shared by the fallback check, the layout choice and
  /// the text placement.
  _Offset _at(Map<double, _Offset> cache, Size win, double t) => cache.putIfAbsent(t, () {
        final g = cover(image, win, t);
        return _Offset(g, kept(g, win), facesCut(g, win), () => field(g, win));
      });

  // ---- §1.5.1 layout choice ------------------------------------------------

  SpaceDecision decide(Size win) => _decide(win, {});

  SpaceDecision _decide(Size win, Map<double, _Offset> cache) {
    final sa = SafeInsets.of(device);
    final safeArea = (win.width - sa.left - sa.right) * (win.height - sa.top - sa.bottom);
    final rows = <({double t, double kept, int cut, double a, Rect? rect})>[];
    for (final t in offsets(win)) {
      final x = _at(cache, win, t);
      final o = x.field;
      final rects = calmRects(o.quiet, o, sa);
      final r = rects.isEmpty ? null : rects.first;
      rows.add((t: t, kept: x.kept, cut: x.cut, a: r == null ? 0 : r.width * r.height / safeArea, rect: r));
    }
    final kmax = rows.map((x) => x.kept).reduce(math.max);
    final ok = rows.where((x) => x.kept >= kmax - .03 && x.cut == 0).toList();
    final pool = ok.isNotEmpty ? ok : [_firstMax(rows, (x) => x.kept)];
    final best = _firstMax(pool, (x) => x.a);
    final roomy = best.a >= minSpace && best.rect != null && math.min(best.rect!.width, best.rect!.height) >= minSide;
    return SpaceDecision(best.a, best.rect, roomy, best.t, kmax);
  }

  static T _firstMax<T>(List<T> xs, double Function(T) key) {
    var best = xs.first;
    for (final x in xs.skip(1)) {
      if (key(x) > key(best)) best = x;
    }
    return best;
  }

  /// §1.6: kept < 70 % at the best face-safe offset, or every offset cuts a face.
  bool needsFallback(Size win) => _needsFallback(win, {});

  bool _needsFallback(Size win, Map<double, _Offset> cache) {
    double? best;
    for (final t in offsets(win)) {
      final x = _at(cache, win, t);
      if (x.cut > 0) continue;
      if (best == null || x.kept > best) best = x.kept;
    }
    return best == null || best < fallbackKept;
  }

  /// Largest all-quiet rectangles by the histogram method, at least
  /// 160 × 120 pt, top 8 by area with IoU < 0.4 (same order as the reference).
  static List<Rect> calmRects(Uint8List open, Field o, SafeInsets sa) {
    final cols = o.cols, rows = o.rows, w = o.window.width, h = o.window.height;
    final heights = List<int>.filled(cols, 0);
    final found = <Rect>[];
    bool blocked(int c, int r) {
      final x = c * cell, y = r * cell;
      if (x < sa.left || y < sa.top || x + cell > w - sa.right || y + cell > h - sa.bottom) return true;
      return open[r * cols + c] == 0;
    }

    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        heights[c] = blocked(c, r) ? 0 : heights[c] + 1;
      }
      final st = <(int, int)>[];
      for (var c = 0; c <= cols; c++) {
        final hc = c < cols ? heights[c] : 0;
        var start = c;
        while (st.isNotEmpty && st.last.$2 >= hc) {
          final (s, hh) = st.removeLast();
          if (hh > 0) found.add(Rect.fromLTWH(s * cell, (r - hh + 1) * cell, (c - s) * cell, hh * cell));
          start = s;
        }
        st.add((start, hc));
      }
    }
    final indexed = [
      for (final (i, R) in found.indexed)
        if (R.width >= 160 && R.height >= 120) (i, R),
    ]..sort((a, b) {
        final d = b.$2.width * b.$2.height - a.$2.width * a.$2.height;
        return d != 0 ? d.sign.toInt() : a.$1 - b.$1; // stable, like Array.sort
      });
    final keep = <Rect>[];
    for (final (_, R) in indexed) {
      if (keep.every((K) => _iou(K, R) < .4)) keep.add(R);
      if (keep.length >= 8) break;
    }
    return keep;
  }

  static double _iou(Rect a, Rect b) {
    final i = a.intersect(b);
    final inter = i.width > 0 && i.height > 0 ? i.width * i.height : 0.0;
    return inter / (a.width * a.height + b.width * b.height - inter);
  }

  // ---- §1.5 candidates ------------------------------------------------------

  static const cornerPriors = {
    'BL': 0.0, 'TL': .12, 'BR': .18, 'TR': .24, 'BC': .30, 'TC': .32, 'ML': .34, 'MR': .40, //
  };

  List<_Cand> _cornerCands(IntroTexts texts, Size win, SafeInsets sa) {
    final m = measurer.cornerBlock(texts);
    final xs = {'L': sa.left, 'C': (win.width - m.width) / 2, 'R': win.width - sa.right - m.width};
    final ys = {'T': sa.top, 'M': (win.height - m.height) / 2, 'B': win.height - sa.bottom - m.height};
    return [
      for (final MapEntry(:key, :value) in cornerPriors.entries)
        _Cand(Rect.fromLTWH(xs[key[1]]!.roundToDouble(), ys[key[0]]!.roundToDouble(), m.width, m.height), value,
            anchor: key),
    ];
  }

  List<_Cand> _roomyCands(IntroTexts texts, Field o, SafeInsets sa) {
    final out = <_Cand>[];
    for (final R in calmRects(o.quiet, o, sa)) {
      final vertical = R.height > R.width * 1.25;
      final chars = texts.titleLength;
      var fs = vertical ? math.min(.8 * R.height / chars, .5 * R.width) : math.min(.86 * R.width / chars, .42 * R.height);
      fs = fs.floorToDouble().clamp(40, 112);
      var m = measurer.roomyBlock(texts, fs, vertical);
      for (var i = 0; i < 12 && (m.width > R.width || m.height > R.height); i++) {
        fs = math.max(32, (fs * .9).floorToDouble());
        m = measurer.roomyBlock(texts, fs, vertical);
      }
      if (m.width > R.width || m.height > R.height) continue;
      final ax = o.cx < R.left + R.width / 2 ? .8 : .2;
      out.add(_Cand(
        Rect.fromLTWH((R.left + (R.width - m.width) * ax).roundToDouble(),
            (R.top + (R.height - m.height) * .42).roundToDouble(), m.width, m.height),
        .9 * (1 - fs / 112),
        titleSize: fs,
        vertical: vertical,
        calm: R,
      ));
    }
    return out;
  }

  // ---- §1.4 rect evaluation and score -------------------------------------

  /// Statistics of the cells under [r]. The mean colour is only needed for
  /// the set 2 colour, so it is computed on request.
  RectEval evalRect(Field o, Rect r, {bool withMean = false}) {
    final c0 = math.max(0, (r.left / cell).floor()), c1 = math.min(o.cols - 1, (r.right / cell).ceil() - 1);
    final r0 = math.max(0, (r.top / cell).floor()), r1 = math.min(o.rows - 1, (r.bottom / cell).ceil() - 1);
    if (c1 < c0 || r1 < r0) return RectEval.empty;
    final cnt = (c1 - c0 + 1) * (r1 - r0 + 1);
    double sum(Float64List t) => o.box(t, c0, r0, c1, r1);
    final meanL = sum(o.tLum) / cnt;
    final varL = math.max(0.0, sum(o.tLum2) / cnt - meanL * meanL);
    final sd = math.sqrt(varL);
    final p90 = (meanL + 1.28 * sd).clamp(0.0, 1.0), p10 = (meanL - 1.28 * sd).clamp(0.0, 1.0);
    final lc = contrastRatio(_lightLum, p90), dc = contrastRatio(_darkLum, p10);
    return RectEval(
      n: cnt,
      mass: sum(o.tF) / o.fTot,
      core: sum(o.tCore).round(),
      coreD: sum(o.tCoreD).round(),
      face: sum(o.tFace).round(),
      busy: sum(o.tBusy) / cnt,
      p90: p90,
      p10: p10,
      light: lc >= dc,
      ratio: math.max(lc, dc),
      mean: withMean ? o.meanRgb(c0, r0, c1, r1) : (0, 0, 0),
    );
  }

  static final _lightLum = _relLum(light), _darkLum = _relLum(dark);

  static ({int tier, double deficit, double cost}) score(RectEval e, double prior, double need, double wc) {
    var tier = 0;
    if (e.face > 0) {
      tier = 9;
    } else if (e.coreD > 0) {
      tier = e.core > 0 ? (e.core <= e.n * .1 ? 2 : 3) : 1;
    }
    final deficit = math.max(0.0, need - e.ratio) / need;
    return (tier: tier, deficit: deficit, cost: 6 * e.mass + .8 * e.busy + wc * deficit + prior + tier * 1.5);
  }

  // ---- §1.3 joint solve -----------------------------------------------------

  /// Solves for [win]. [style] forces a layout (used while the window is
  /// resized, §1.5.1 step 6); [previous] keeps the current position unless
  /// the new one costs at least 15 % less (§1.3).
  IntroLayout solve(Size win, IntroTexts texts,
      {IntroStyle? style, bool? fallback, IntroLayout? previous, bool strictSafe = true}) {
    final sa = SafeInsets.of(device);
    final cache = <double, _Offset>{};
    final fb = fallback ?? _needsFallback(win, cache);
    final decision = fb ? null : _decide(win, cache);
    var chosen = fb ? IntroStyle.corner : (style ?? (decision!.roomy ? IntroStyle.roomy : IntroStyle.corner));

    _Solved? best, keep;
    for (final t in fb ? const [.5] : offsets(win)) {
      final x = _at(cache, win, t);
      final art = fb ? _fitted(win) : x.cover.rect;
      final o = fb ? fallbackField(art, x.cover, win) : x.field;
      final k = fb ? 1.0 : x.kept;
      final cut = fb ? 0 : x.cut;
      final roomy = chosen == IntroStyle.roomy;
      final cands = roomy ? _roomyCands(texts, o, sa) : _cornerCands(texts, win, sa);
      _Cand? cb;
      for (final c in cands) {
        if (strictSafe && !_inSafe(c.rect, sa, win)) continue;
        c.e = evalRect(o, c.rect);
        c.s = score(c.e!, c.prior, roomy ? 3 : 4.5, roomy ? 1.0 : 0.6);
        // Lowest tier first (§1.4), then cost.
        if (cb == null || c.s!.tier < cb.s!.tier || (c.s!.tier == cb.s!.tier && c.s!.cost < cb.s!.cost)) cb = c;
      }
      final total = (cb?.s!.cost ?? 9) + 3 * (1 - k) + .25 * (t - .5).abs() + cut * 4;
      final solved = _Solved(t, art, o, k, cut, cb, total);
      if (cb != null && (best == null || total < best.total)) best = solved;
      if (previous != null && cb != null && (t - previous.t).abs() < 1e-9) {
        final match = _matching(cands, previous, win);
        if (match != null) {
          keep = _Solved(t, art, o, k, cut, match, (match.s!.cost) + 3 * (1 - k) + .25 * (t - .5).abs() + cut * 4);
        }
      }
    }
    if (best == null && chosen == IntroStyle.roomy) {
      // No quiet rectangle at any offset after all: corner layout.
      return solve(win, texts, style: IntroStyle.corner, fallback: fb, previous: previous);
    }
    if (best == null) {
      // A block wider than the safe area (very long title, tiny window).
      return solve(win, texts, style: IntroStyle.corner, fallback: fb, strictSafe: false);
    }
    final pick = keep != null && best.total >= keep.total * (1 - switchGain) ? keep : best;
    if (pick.choice == null) chosen = IntroStyle.corner;
    return _finish(pick, chosen, fb, decision, texts, win);
  }

  /// [l] moved to a new window size without re-solving, for the 100 ms while
  /// a window drag settles (§1.5): the artwork still covers the window and
  /// the text keeps its anchor, clamped to the safe area.
  IntroLayout reproject(IntroLayout l, Size win) {
    if (win == l.window) return l;
    final sa = SafeInsets.of(device).inside(win);
    Rect place(Rect r) {
      double x, y;
      final a = l.anchor;
      if (a != null) {
        x = switch (a[1]) { 'L' => sa.left, 'R' => sa.right - r.width, _ => (win.width - r.width) / 2 };
        y = switch (a[0]) { 'T' => sa.top, 'B' => sa.bottom - r.height, _ => (win.height - r.height) / 2 };
      } else {
        x = r.center.dx / l.window.width * win.width - r.width / 2;
        y = r.center.dy / l.window.height * win.height - r.height / 2;
      }
      x = x.clamp(sa.left, math.max(sa.left, sa.right - r.width));
      y = y.clamp(sa.top, math.max(sa.top, sa.bottom - r.height));
      return Rect.fromLTWH(x.roundToDouble(), y.roundToDouble(), r.width, r.height);
    }

    final box = place(l.textBox);
    final dy = l.hintBox.top >= l.textBox.bottom ? 12.0 : null;
    final hint = l.hintBox.bottom > l.window.height - 40
        ? Rect.fromLTWH(((win.width - l.hintBox.width) / 2).roundToDouble(), win.height - 36 - l.hintBox.height,
            l.hintBox.width, l.hintBox.height)
        : dy != null
            ? Rect.fromLTWH(box.left, box.bottom + dy, l.hintBox.width, l.hintBox.height)
            : Rect.fromLTWH(box.left, box.top - 12 - l.hintBox.height, l.hintBox.width, l.hintBox.height);
    return IntroLayout(
      style: l.style,
      fallback: l.fallback,
      t: l.t,
      imageRect: l.fallback ? _fitted(win) : cover(image, win, l.t).rect,
      textBox: box,
      titleSize: l.titleSize,
      vertical: l.vertical,
      lightText: l.lightText,
      textRgb: l.textRgb,
      titleShadow: l.titleShadow,
      smallShadow: l.smallShadow,
      scrim: l.scrim,
      contrast: l.contrast,
      hintBox: hint,
      hintLight: l.hintLight,
      tier: l.tier,
      kept: l.kept,
      facesCut: l.facesCut,
      total: l.total,
      spaceRatio: l.spaceRatio,
      quietRect: l.quietRect,
      anchor: l.anchor,
      window: win,
    );
  }

  /// The candidate that continues [previous] after a resize: same anchor
  /// (set 1) or the nearest centre in relative coordinates (set 2).
  _Cand? _matching(List<_Cand> cands, IntroLayout previous, Size win) {
    final valid = cands.where((c) => c.s != null).toList();
    if (valid.isEmpty) return null;
    if (previous.anchor != null) return valid.where((c) => c.anchor == previous.anchor).firstOrNull;
    final pc = Offset(previous.textBox.center.dx / previous.window.width, previous.textBox.center.dy / previous.window.height);
    return valid.reduce((a, b) {
      double d(_Cand c) => (Offset(c.rect.center.dx / win.width, c.rect.center.dy / win.height) - pc).distanceSquared;
      return d(b) < d(a) ? b : a;
    });
  }

  Rect _fitted(Size win) {
    final area = Rect.fromLTRB(32, 32, win.width - 32, win.height - 32);
    final s = math.min(area.width / image.width, area.height / image.height);
    return Rect.fromCenter(center: area.center, width: image.width * s, height: image.height * s);
  }

  static bool _inSafe(Rect r, SafeInsets sa, Size win) =>
      r.left >= sa.left - .5 &&
      r.top >= sa.top - .5 &&
      r.right <= win.width - sa.right + .5 &&
      r.bottom <= win.height - sa.bottom + .5;

  IntroLayout _finish(_Solved s, IntroStyle style, bool fb, SpaceDecision? d, IntroTexts texts, Size win) {
    final c = s.choice!;
    final roomy = style == IntroStyle.roomy;
    final e = roomy ? evalRect(s.field, c.rect, withMean: true) : c.e!;
    var rgb = e.light ? light : dark;
    var titleShadow = false, smallShadow = false;
    var contrast = e.ratio;
    if (roomy) {
      final p = paintColor(e);
      rgb = p.rgb;
      titleShadow = !p.ok;
      smallShadow = p.ok && !p.small;
      contrast = p.ratio;
    }
    final hint = _placeHint(s.field, c.rect, texts, win);
    return IntroLayout(
      style: style,
      fallback: fb,
      t: s.t,
      imageRect: s.art,
      textBox: c.rect,
      titleSize: c.titleSize,
      vertical: c.vertical,
      lightText: e.light,
      textRgb: (rgb.$1 << 16) | (rgb.$2 << 8) | rgb.$3,
      titleShadow: titleShadow,
      smallShadow: smallShadow,
      scrim: !roomy && e.ratio < 4.5,
      contrast: contrast,
      hintBox: hint.$1,
      hintLight: hint.$2,
      tier: c.s!.tier,
      kept: s.kept,
      facesCut: s.cut,
      total: s.total,
      spaceRatio: d?.ratio ?? 0,
      quietRect: d?.rect,
      anchor: c.anchor,
      window: win,
    );
  }

  /// §1.5: bottom centre (36 pt above the edge) → under the block → above
  /// it; the first one clear of the subject band, faces and the block.
  (Rect, bool) _placeHint(Field o, Rect block, IntroTexts texts, Size win) {
    final m = measurer.hint(texts.hint);
    final opts = [
      Rect.fromLTWH(((win.width - m.width) / 2).roundToDouble(), win.height - 36 - m.height, m.width, m.height),
      Rect.fromLTWH(block.left, block.bottom + 12, m.width, m.height),
      Rect.fromLTWH(block.left, block.top - 12 - m.height, m.width, m.height),
    ];
    for (final r in opts) {
      if (r.top < 40 || r.bottom > win.height - 8) continue;
      final e = evalRect(o, r);
      if (e.coreD == 0 && e.face == 0 && !r.overlaps(block)) return (r, e.light);
    }
    return (opts[1], evalRect(o, opts[1]).light);
  }

  /// Set 2 colour from the painting (§1.5.2): keep the hue of the mean
  /// colour under the text, chroma × 0.55, walk L* until the title reaches
  /// 3 : 1 against the worst background.
  static ({(int, int, int) rgb, bool ok, bool small, double ratio}) paintColor(RectEval e) {
    final lab = rgbToLab((e.mean.$1.round(), e.mean.$2.round(), e.mean.$3.round()));
    final bg = e.light ? e.p90 : e.p10;
    for (var k = 0; k <= 60; k++) {
      final l = e.light ? 62 + k * .6 : 38 - k * .6;
      final rgb = labToRgb((l, lab.$2 * .55, lab.$3 * .55));
      final r = contrastRatio(_relLum(rgb), bg);
      if (r >= 3) return (rgb: rgb, ok: true, small: r >= 4.5, ratio: r);
    }
    final rgb = e.light ? light : dark;
    return (rgb: rgb, ok: false, small: false, ratio: contrastRatio(_relLum(rgb), bg));
  }

  // ---- colour --------------------------------------------------------------

  static double _lin(int c) {
    final v = c / 255;
    return v <= .04045 ? v / 12.92 : math.pow((v + .055) / 1.055, 2.4).toDouble();
  }

  static double _relLum((int, int, int) c) => .2126 * _lin(c.$1) + .7152 * _lin(c.$2) + .0722 * _lin(c.$3);
  static double relativeLuminance(int rgb) => _relLum(((rgb >> 16) & 255, (rgb >> 8) & 255, rgb & 255));

  static double contrastRatio(double a, double b) => (math.max(a, b) + .05) / (math.min(a, b) + .05);

  static (double, double, double) rgbToLab((int, int, int) c) {
    final r = _lin(c.$1), g = _lin(c.$2), b = _lin(c.$3);
    final x = (.4124 * r + .3576 * g + .1805 * b) / .95047;
    final y = .2126 * r + .7152 * g + .0722 * b;
    final z = (.0193 * r + .1192 * g + .9505 * b) / 1.08883;
    double f(double t) => t > .008856 ? math.pow(t, 1 / 3).toDouble() : 7.787 * t + 16 / 116;
    return (116 * f(y) - 16, 500 * (f(x) - f(y)), 200 * (f(y) - f(z)));
  }

  static (int, int, int) labToRgb((double, double, double) lab) {
    final fy = (lab.$1 + 16) / 116, fx = fy + lab.$2 / 500, fz = fy - lab.$3 / 200;
    double fi(double t) => t * t * t > .008856 ? t * t * t : (t - 16 / 116) / 7.787;
    final x = fi(fx) * .95047, y = fi(fy), z = fi(fz) * 1.08883;
    final r = 3.2406 * x - 1.5372 * y - .4986 * z;
    final g = -.9689 * x + 1.8758 * y + .0415 * z;
    final b = .0557 * x - .2040 * y + 1.0570 * z;
    int gam(double c) =>
        ((c <= .0031308 ? 12.92 * c : 1.055 * math.pow(c, 1 / 2.4) - .055).clamp(0.0, 1.0) * 255).round();
    return (gam(r), gam(g), gam(b));
  }
}

// ---- internals --------------------------------------------------------------

class Cover {
  const Cover(this.s, this.dw, this.dh, this.ox, this.oy, this.over, this.t);
  final double s, dw, dh, ox, oy, over, t;
  Rect get rect => Rect.fromLTWH(-ox, -oy, dw, dh);
}

/// Window-space grid of 16 pt cells with summed-area tables.
class Field {
  Field(this.cols, this.rows, this.window)
      : f = Float64List(cols * rows),
        core = Uint8List(cols * rows),
        coreD = Uint8List(cols * rows),
        face = Uint8List(cols * rows),
        lum = Float64List(cols * rows),
        busy = Float64List(cols * rows),
        r = Float64List(cols * rows),
        g = Float64List(cols * rows),
        b = Float64List(cols * rows);

  final int cols, rows;
  final Size window;
  final Float64List f, lum, busy, r, g, b;
  final Uint8List core, coreD, face;
  Uint8List quiet = Uint8List(0);
  double fTot = 1, cx = 0;

  late Float64List tF, tCore, tCoreD, tFace, tBusy, tLum, tLum2;

  /// Subject band: the core grown by 24 pt (Chebyshev, in cells).
  void dilate() {
    final d = (IntroLayoutEngine.bandPt / IntroLayoutEngine.cell).ceil();
    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < cols; x++) {
        if (core[y * cols + x] == 0) continue;
        for (var yy = math.max(0, y - d); yy <= math.min(rows - 1, y + d); yy++) {
          for (var xx = math.max(0, x - d); xx <= math.min(cols - 1, x + d); xx++) {
            coreD[yy * cols + xx] = 1;
          }
        }
      }
    }
  }

  void buildTables() {
    final w = cols + 1, size = w * (rows + 1);
    tF = Float64List(size);
    tCore = Float64List(size);
    tCoreD = Float64List(size);
    tFace = Float64List(size);
    tBusy = Float64List(size);
    tLum = Float64List(size);
    tLum2 = Float64List(size);
    for (var y = 0; y < rows; y++) {
      var sf = 0.0, sc = 0.0, scd = 0.0, sfa = 0.0, sb = 0.0, sl = 0.0, sl2 = 0.0;
      final row = y * cols, up = y * w + 1, at = (y + 1) * w + 1;
      for (var x = 0; x < cols; x++) {
        final i = row + x, l = lum[i];
        sf += f[i];
        sc += core[i];
        scd += coreD[i];
        sfa += face[i];
        sb += busy[i];
        sl += l;
        sl2 += l * l;
        tF[at + x] = tF[up + x] + sf;
        tCore[at + x] = tCore[up + x] + sc;
        tCoreD[at + x] = tCoreD[up + x] + scd;
        tFace[at + x] = tFace[up + x] + sfa;
        tBusy[at + x] = tBusy[up + x] + sb;
        tLum[at + x] = tLum[up + x] + sl;
        tLum2[at + x] = tLum2[up + x] + sl2;
      }
    }
  }

  (double, double, double) meanRgb(int c0, int r0, int c1, int r1) {
    var sr = 0.0, sg = 0.0, sb = 0.0;
    for (var y = r0; y <= r1; y++) {
      for (var x = c0; x <= c1; x++) {
        final i = y * cols + x;
        sr += r[i];
        sg += g[i];
        sb += b[i];
      }
    }
    final n = (c1 - c0 + 1) * (r1 - r0 + 1);
    return (sr / n, sg / n, sb / n);
  }

  /// Sum over cells [c0, c1] × [r0, r1], inclusive.
  double box(Float64List t, int c0, int r0, int c1, int r1) {
    final w = cols + 1;
    return t[(r1 + 1) * w + c1 + 1] - t[r0 * w + c1 + 1] - t[(r1 + 1) * w + c0] + t[r0 * w + c0];
  }
}

class RectEval {
  const RectEval({
    required this.n,
    required this.mass,
    required this.core,
    required this.coreD,
    required this.face,
    required this.busy,
    required this.p90,
    required this.p10,
    required this.light,
    required this.ratio,
    required this.mean,
  });

  static const empty = RectEval(
      n: 0, mass: 1, core: 99, coreD: 99, face: 99, busy: 1, p90: 1, p10: 0, light: true, ratio: 1, mean: (128, 128, 128));

  final int n, core, coreD, face;
  final double mass, busy, p90, p10, ratio;
  final bool light;
  final (double, double, double) mean;
}

class _Offset {
  _Offset(this.cover, this.kept, this.cut, this._build);
  final Cover cover;
  final double kept;
  final int cut;
  final Field Function() _build;
  late final Field field = _build();
}

class _Cand {
  _Cand(this.rect, this.prior, {this.anchor, this.titleSize, this.vertical = false, this.calm});
  final Rect rect;
  final double prior;
  final String? anchor;
  final double? titleSize;
  final bool vertical;
  final Rect? calm;
  RectEval? e;
  ({int tier, double deficit, double cost})? s;
}

class _Solved {
  _Solved(this.t, this.art, this.field, this.kept, this.cut, this.choice, this.total);
  final double t;
  final Rect art;
  final Field field;
  final double kept;
  final int cut;
  final _Cand? choice;
  final double total;
}
