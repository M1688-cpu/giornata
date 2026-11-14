// Intro text styles, measurement and vertical setting (intro plan §1.5.2).
// The same styles drive TextPainter measurement for the layout engine and
// the rendered widgets, so measured and drawn blocks agree.

import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../theme/tokens.dart';
import 'intro_layout.dart';

class IntroStyles {
  IntroStyles._();

  static const lightText = Color(0xFFF6F4EF);
  static const darkText = Color(0xFF1A1917);
  static const _sans = ['PingFang SC'];

  // Set 1 「角落题签」.
  static TextStyle cornerDate(Color c) =>
      DayArtType.monoStyle(12, c.withValues(alpha: c.a * .82)).copyWith(height: 16 / 12);
  static TextStyle cornerTitle(Color c) => DayArtType.serifStyle(44, 52, c);
  static TextStyle cornerArtist(Color c) =>
      TextStyle(fontSize: 16, height: 24 / 16, color: c.withValues(alpha: c.a * .9), fontFamilyFallback: _sans);
  static const cornerTitleGap = 8.0, cornerArtistGap = 6.0;

  // Set 2 「留白大字」.
  static TextStyle roomyTitle(double fs, Color c) => DayArtType.serifStyle(fs, (fs * 1.08).roundToDouble(), c,
          weight: FontWeight.w600)
      .copyWith(letterSpacing: fs * .02);
  static TextStyle roomyArtist(Color c) =>
      TextStyle(fontSize: 18, height: 26 / 18, color: c, fontFamilyFallback: _sans);
  static TextStyle roomyDate(Color c) =>
      DayArtType.monoStyle(13, c.withValues(alpha: c.a * .86)).copyWith(height: 20 / 13);
  static const roomyArtistGap = 12.0, roomyDateGap = 6.0;

  // Vertical: columns right to left, title | 16 | artist | 8 | date.
  static const verticalArtistGap = 16.0, verticalDateGap = 8.0;

  static TextStyle hint(Color c) => TextStyle(fontSize: 13, height: 20 / 13, color: c, fontFamilyFallback: _sans);
}

/// Measures with TextPainter, cached by (kind, size, content) (§1.5).
class PainterMeasurer implements IntroTextMeasurer {
  final _cache = <String, Size>{};

  static double lineWidth(String text, TextStyle style) {
    final tp = TextPainter(text: TextSpan(text: text, style: style), textDirection: TextDirection.ltr, maxLines: 1)
      ..layout();
    final w = tp.width;
    tp.dispose();
    return w.ceilToDouble();
  }

  @override
  Size cornerBlock(IntroTexts t) => _cache.putIfAbsent('c|${t.dateLine}|${t.title}|${t.artistLine}', () {
        const c = IntroStyles.lightText;
        final w = [
          lineWidth(t.dateLine, IntroStyles.cornerDate(c)),
          lineWidth(t.title, IntroStyles.cornerTitle(c)),
          lineWidth(t.artistLine, IntroStyles.cornerArtist(c)),
        ].reduce((a, b) => a > b ? a : b);
        return Size(w, 16 + IntroStyles.cornerTitleGap + 52 + IntroStyles.cornerArtistGap + 24);
      });

  @override
  Size roomyBlock(IntroTexts t, double fs, bool vertical) =>
      _cache.putIfAbsent('r|$fs|$vertical|${t.dateLine}|${t.title}|${t.artistLine}', () {
        const c = IntroStyles.lightText;
        final lh = (fs * 1.08).roundToDouble();
        if (vertical) {
          final cols = VerticalColumns.of(t, fs, c);
          final size = cols.size;
          cols.dispose();
          return size;
        }
        final w = [
          lineWidth(t.title, IntroStyles.roomyTitle(fs, c)),
          lineWidth(t.artistLine, IntroStyles.roomyArtist(c)),
          lineWidth(t.dateLine, IntroStyles.roomyDate(c)),
        ].reduce((a, b) => a > b ? a : b);
        return Size(w, lh + IntroStyles.roomyArtistGap + 26 + IntroStyles.roomyDateGap + 20);
      });

  @override
  Size hint(String text) =>
      _cache.putIfAbsent('h|$text', () => Size(lineWidth(text, IntroStyles.hint(IntroStyles.lightText)), 20));
}

/// One vertical column: upright CJK glyphs; runs of Latin letters and
/// digits lie on their side (rotated 90° clockwise, Chinese convention).
class VerticalColumn {
  VerticalColumn(String text, this.style, this.width) {
    final em = style.fontSize ?? 14;
    final spacing = style.letterSpacing ?? 0;
    final run = StringBuffer();
    void flushRun() {
      if (run.isEmpty) return;
      final tp = _painter(run.toString(), style.copyWith(height: 1));
      _pieces.add((tp, true, tp.width));
      run.clear();
    }

    for (final r in text.runes) {
      final ch = String.fromCharCode(r);
      if (RegExp(r'^[A-Za-z0-9:./\-]$').hasMatch(ch)) {
        run.write(ch);
      } else if (ch == ' ') {
        flushRun();
        _pieces.add((null, false, em * .4));
      } else {
        flushRun();
        final tp = _painter(ch, style.copyWith(height: 1, letterSpacing: 0));
        _pieces.add((tp, false, em + spacing));
      }
    }
    flushRun();
  }

  final TextStyle style;

  /// Column width: the line height of the style.
  final double width;
  final _pieces = <(TextPainter?, bool rotated, double advance)>[];

  double get height => _pieces.fold(0.0, (a, p) => a + p.$3).ceilToDouble();

  static TextPainter _painter(String s, TextStyle style) =>
      TextPainter(text: TextSpan(text: s, style: style), textDirection: TextDirection.ltr)..layout();

  void paint(Canvas canvas, Offset origin) {
    var y = origin.dy;
    for (final (tp, rotated, advance) in _pieces) {
      if (tp != null) {
        if (rotated) {
          canvas.save();
          canvas.translate(origin.dx + width / 2 + tp.height / 2, y);
          canvas.rotate(1.5707963267948966);
          tp.paint(canvas, Offset.zero);
          canvas.restore();
        } else {
          tp.paint(canvas, Offset(origin.dx + (width - tp.width) / 2, y + (advance - tp.height) / 2));
        }
      }
      y += advance;
    }
  }

  void dispose() {
    for (final p in _pieces) {
      p.$1?.dispose();
    }
  }
}

/// Set 2 vertical block: title | artist | date, right to left.
class VerticalColumns {
  VerticalColumns(this.title, this.artist, this.date);

  factory VerticalColumns.of(IntroTexts t, double fs, Color color, {Color? small}) => VerticalColumns(
        VerticalColumn(t.title, IntroStyles.roomyTitle(fs, color), (fs * 1.08).roundToDouble()),
        VerticalColumn(t.artistLine, IntroStyles.roomyArtist(small ?? color), 26),
        VerticalColumn(t.dateLine, IntroStyles.roomyDate(small ?? color), 20),
      );

  final VerticalColumn title, artist, date;

  Size get size => Size(
        title.width + IntroStyles.verticalArtistGap + artist.width + IntroStyles.verticalDateGap + date.width,
        [title.height, artist.height, date.height].reduce((a, b) => a > b ? a : b),
      );

  /// Left edge of each column inside the block.
  ({double title, double artist, double date}) get columnX {
    final s = size;
    final t = s.width - title.width;
    final a = t - IntroStyles.verticalArtistGap - artist.width;
    return (title: t, artist: a, date: a - IntroStyles.verticalDateGap - date.width);
  }

  void dispose() {
    title.dispose();
    artist.dispose();
    date.dispose();
  }
}

/// Text shadow helper for the intro (§1.5.2).
List<ui.Shadow> introShadow({required bool lightText, required double blur, required double alpha, double dy = 1}) => [
      ui.Shadow(
        color: (lightText ? const Color(0xFF000000) : const Color(0xFFFFFFFF)).withValues(alpha: alpha),
        offset: Offset(0, dy),
        blurRadius: blur,
      ),
    ];
