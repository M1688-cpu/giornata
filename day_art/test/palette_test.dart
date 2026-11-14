// Palettes (settings plan §4, §8 step 7): contrast floors, generated values
// equal to design-refs/theme-data.js, base palettes unchanged, same-hue
// rule, defaults and the launch wall colour.

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:day_art/data/app_state.dart';
import 'package:day_art/theme/tokens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

double _lin(double v) => v <= 0.04045 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
double _lum(Color c) => 0.2126 * _lin(c.r) + 0.7152 * _lin(c.g) + 0.0722 * _lin(c.b);

/// WCAG 2.x contrast ratio (opaque colours).
double contrast(Color a, Color b) {
  final x = _lum(a), y = _lum(b);
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

double hue(Color c) => HSLColor.fromColor(c).hue;
double hueDistance(double a, double b) {
  final d = (a - b).abs() % 360;
  return d > 180 ? 360 - d : d;
}

Color parseHex(String h) {
  final v = h.substring(1);
  return Color(int.parse(v.length == 8 ? v.substring(6) + v.substring(0, 6) : 'FF$v', radix: 16));
}

void main() {
  final artists = [for (final p in DayArtPalette.values) if (p.group == PaletteGroup.artist) p];
  final bases = [for (final p in DayArtPalette.values) if (p.group == PaletteGroup.base) p];
  final data = jsonDecode(File('../design-refs/theme-data.js')
      .readAsStringSync()
      .replaceFirst(RegExp(r'^[\s\S]*?window\.THEME = '), '')
      .replaceFirst(RegExp(r';\s*$'), '')) as Map<String, Object?>;

  test('six artist themes appended after the four base ones', () {
    expect(bases, [DayArtPalette.lime, DayArtPalette.linen, DayArtPalette.graphite, DayArtPalette.night]);
    expect(artists.map((p) => p.name), ['sunrise', 'haystack', 'starry', 'wave', 'pearl', 'jiangshan']);
    expect(artists.map((p) => p.label), ['日出', '草垛', '星月夜', '浪', '珍珠', '青绿']);
  });

  group('contrast floors (§4.1)', () {
    for (final p in artists) {
      test(p.label, () {
        final c = DayArtColors.forPalette(p);
        void atLeast(String what, Color fg, List<Color> grounds, double min) {
          for (final g in grounds) {
            expect(contrast(fg, g), greaterThanOrEqualTo(min - 0.05), reason: '$what on ${g.toARGB32().toRadixString(16)}');
          }
        }

        atLeast('t1', c.t1, [c.bg, c.side, c.s1, c.s2], 10);
        atLeast('t2', c.t2, [c.bg, c.side, c.s1, c.s2], 5.5);
        atLeast('t3', c.t3, [c.bg, c.side, c.s1], 4.5);
        atLeast('accent', c.accent, [c.bg, c.side, c.s1], 3);
        atLeast('accentInk', c.accentInk, [c.bg, c.side, c.s1, c.s2], 4.5);
      });
    }
  });

  test('generated palettes equal theme-data.js set 5', () {
    final set5 = (data['sets']! as List).cast<Map<String, Object?>>().firstWhere((s) => s['id'] == 5);
    final themes = {for (final t in (set5['themes']! as List).cast<Map<String, Object?>>()) t['id']: t};
    for (final p in artists) {
      final t = themes[p.name]!;
      final c = DayArtColors.forPalette(p);
      expect(c.brightness, t['mode'] == 'light' ? Brightness.light : Brightness.dark, reason: p.name);
      final fields = {
        'bg': c.bg, 'side': c.side, 's1': c.s1, 's2': c.s2, 't1': c.t1, 't2': c.t2, 't3': c.t3,
        'line': c.line, 'accent': c.accent, 'accentInk': c.accentInk, 'onAccent': c.onAccent,
        'button': c.button, 'onButton': c.onButton, 'glass': c.glass, 'sideSel': c.sideSel,
      };
      for (final MapEntry(:key, :value) in fields.entries) {
        expect(value, parseHex(t[key]! as String), reason: '${p.name}.$key');
      }
      final art = artistThemes[p]!;
      expect(art.hue, parseHex(t['hue']! as String));
      expect(art.accentSource, parseHex(t['accentSrc']! as String));
    }
  });

  test('base palettes keep their values; new fields mirror the old look', () {
    final byId = {for (final b in (data['bases']! as List).cast<Map<String, Object?>>()) b['id']: b};
    for (final p in bases) {
      final b = byId[p.name]!;
      final c = DayArtColors.forPalette(p);
      // The script's BASE table holds these literally (its glass is derived,
      // so glass is checked through `side` below).
      for (final MapEntry(:key, :value) in {
        'bg': c.bg, 's1': c.s1, 's2': c.s2, 't1': c.t1, 't2': c.t2, 't3': c.t3,
        'accent': c.accent, 'onAccent': c.onAccent,
      }.entries) {
        expect(value, parseHex(b[key]! as String), reason: '${p.name}.$key');
      }
      expect(c.side, c.glass, reason: '${p.name}: sidebar as before');
      expect(c.sideSel, c.s1, reason: '${p.name}: selected row as before');
      expect(c.accentInk, c.accent, reason: p.name);
    }
    // 亚麻 exactly as in §4.1.
    final linen = DayArtColors.forPalette(DayArtPalette.linen);
    expect([linen.bg, linen.s1, linen.s2, linen.t1, linen.t2, linen.t3, linen.accent].map((c) => c.toARGB32()),
        [0xFFF0ECE4, 0xFFFDFBF7, 0xFFE8E2D7, 0xFF1F1B16, 0xFF5E554A, 0xFF7B7266, 0xFF7D5A12]);
  });

  test('same hue: wall and sidebar share the painting hue; accent from the painting', () {
    for (final p in artists) {
      final c = DayArtColors.forPalette(p);
      final art = artistThemes[p]!;
      // Same H and S by construction; 8-bit rounding of pale colours moves
      // the measured hue a few degrees (日出: 3.8°).
      expect(hueDistance(hue(c.bg), hue(c.side)), lessThan(5), reason: '${p.name} wall vs side');
      expect(hueDistance(hue(c.bg), hue(art.hue)), lessThan(5), reason: '${p.name} wall vs painting');
      // The accent is only pushed toward black or white, never re-hued.
      expect(hueDistance(hue(c.accent), hue(art.accentSource)), lessThan(4), reason: '${p.name} accent');
      // Light themes: sidebar darker than the wall; dark: lighter.
      final l = HSLColor.fromColor;
      expect(c.brightness == Brightness.light ? l(c.side).lightness < l(c.bg).lightness : l(c.side).lightness > l(c.bg).lightness,
          isTrue, reason: p.name);
    }
  });

  test('default and unknown palette names give 亚麻', () async {
    expect(defaultPalette, DayArtPalette.linen);
    expect(DayArtPaletteName.parse(null), DayArtPalette.linen);
    expect(DayArtPaletteName.parse('monet'), DayArtPalette.linen);
    expect(DayArtPaletteName.parse('starry'), DayArtPalette.starry);
    expect(DayArtPaletteName.parse('lime'), DayArtPalette.lime);
  });

  test('palette_wall follows the saved palette', () async {
    SharedPreferences.setMockInitialValues({'palette': 'graphite'});
    final prefs = await SharedPreferences.getInstance();
    await AppState.syncPaletteWall(prefs);
    expect(prefs.getInt('palette_wall'), 0xFF141415);
    await prefs.setString('palette', 'starry');
    await AppState.syncPaletteWall(prefs);
    expect(prefs.getInt('palette_wall'), DayArtColors.forPalette(DayArtPalette.starry).bg.toARGB32());
    await prefs.remove('palette');
    await AppState.syncPaletteWall(prefs);
    expect(prefs.getInt('palette_wall'), 0xFFF0ECE4);
  });
}
