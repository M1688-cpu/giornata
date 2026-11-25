// Intro layout engine (intro plan §1.3–§1.6, §1.8). Expected values from
// the §1.5.1 table (JS reference in the local design prototypes; sample:02
// recomputed there for 伏尔加河上的纤夫 on 2026-11-25).

import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Rect, Size;

import 'package:day_art/data/focus.dart';
import 'package:day_art/intro/intro_layout.dart';
import 'package:flutter_test/flutter_test.dart';

/// Font-free estimate: CJK glyphs one em wide, Latin and digits 0.6 em.
class EstimateMeasurer implements IntroTextMeasurer {
  static double width(String s, double size) {
    var w = 0.0;
    for (final r in s.runes) {
      w += r < 0x2E80 ? size * .6 : size;
    }
    return w.ceilToDouble();
  }

  @override
  Size cornerBlock(IntroTexts t) => Size(
        [width(t.dateLine, 12), width(t.title, 44), width(t.artistLine, 16)].reduce((a, b) => a > b ? a : b),
        16 + 8 + 52 + 6 + 24,
      );

  @override
  Size roomyBlock(IntroTexts t, double fs, bool vertical) {
    final lh = (fs * 1.08).roundToDouble();
    final titleLen = width(t.title, fs) * 1.02;
    if (vertical) {
      return Size(lh + 16 + 26 + 8 + 20,
          [titleLen, width(t.artistLine, 18), width(t.dateLine, 13)].reduce((a, b) => a > b ? a : b));
    }
    return Size([titleLen, width(t.artistLine, 18), width(t.dateLine, 13)].reduce((a, b) => a > b ? a : b).ceilToDouble(),
        lh + 12 + 26 + 6 + 20);
  }

  @override
  Size hint(String text) => Size(width(text, 13), 20);
}

const samples = {
  'monet': (600.0, 465.0, '印象·日出', '克劳德·莫奈', '1872'),
  'haulers': (600.0, 278.0, '伏尔加河上的纤夫', '伊利亚·列宾', '1870–1873'),
  'chess': (600.0, 455.0, '棋局', '索福尼斯巴·安圭索拉', '1555'),
  'scream': (484.0, 600.0, '呐喊', '爱德华·蒙克', '1893'),
  'strawberries': (600.0, 429.0, '草莓静物（暂名）', '路易丝·穆瓦永', '年代待核'),
};

FocusData loadFocus(String name) =>
    FocusData.fromJson((jsonDecode(File('assets/focus/$name.json').readAsStringSync()) as Map).cast());

IntroLayoutEngine engine(String name, IntroDevice device) {
  final s = samples[name]!;
  return IntroLayoutEngine(focus: loadFocus(name), image: Size(s.$1, s.$2), device: device, measurer: EstimateMeasurer());
}

IntroTexts texts(String name, {bool hourly = false}) {
  final s = samples[name]!;
  return IntroTexts.of(
      title: s.$3, artist: s.$4, year: s.$5, dateLine: hourly ? '11月13日 15:00 · 今日一画' : '11月13日 周五 · 今日一画');
}

const mac = Size(1280, 800), tab = Size(800, 1280);

void main() {
  group('§1.5.1 roomy / cramped decision', () {
    // device, sample, A, rect (x, y, w, h) or null, roomy
    final table = <(IntroDevice, Size, String, double, List<double>?, bool)>[
      (IntroDevice.mac, mac, 'monet', .196, [944, 64, 256, 608], true),
      (IntroDevice.mac, mac, 'haulers', .057, [832, 64, 352, 128], false),
      (IntroDevice.mac, mac, 'chess', .000, null, false),
      (IntroDevice.mac, mac, 'scream', .077, [880, 480, 240, 256], false),
      (IntroDevice.mac, mac, 'strawberries', .142, [64, 64, 704, 160], true),
      (IntroDevice.tablet, tab, 'monet', .125, [176, 64, 336, 304], true),
      (IntroDevice.tablet, tab, 'haulers', .193, [48, 64, 704, 224], true),
      (IntroDevice.tablet, tab, 'chess', .000, null, false),
      (IntroDevice.tablet, tab, 'scream', .053, [528, 592, 208, 208], false),
      (IntroDevice.tablet, tab, 'strawberries', .196, [48, 64, 624, 256], true),
    ];
    for (final (device, win, name, a, rect, roomy) in table) {
      test('${device.name} $name', () {
        final d = engine(name, device).decide(win);
        expect(d.ratio, closeTo(a, .01), reason: 'A');
        if (rect == null) {
          expect(d.rect, isNull);
        } else {
          expect(d.rect, Rect.fromLTWH(rect[0], rect[1], rect[2], rect[3]));
        }
        expect(d.roomy, roomy);
      });
    }
  });

  group('§1.6 fallback', () {
    test('Mac default window: no sample needs it', () {
      for (final name in samples.keys) {
        expect(engine(name, IntroDevice.mac).needsFallback(mac), isFalse, reason: name);
      }
    });

    test('portrait tablet chess needs it (faces would be cut)', () {
      expect(engine('chess', IntroDevice.tablet).needsFallback(tab), isTrue);
    });
  });

  group('solve', () {
    for (final (device, win) in [(IntroDevice.mac, mac), (IntroDevice.tablet, tab)]) {
      for (final name in samples.keys) {
        test('${device.name} $name: tier 0, inside the safe area', () {
          final e = engine(name, device);
          final l = e.solve(win, texts(name));
          final safe = SafeInsets.of(device).inside(win).inflate(.5);
          expect(l.tier, 0, reason: 'tier');
          expect(safe.contains(l.textBox.topLeft) && safe.contains(l.textBox.bottomRight), isTrue,
              reason: '${l.textBox} in $safe');
          expect(l.hintBox.top, greaterThanOrEqualTo(40));
          expect(l.hintBox.bottom, lessThanOrEqualTo(win.height - 8));
          expect(l.hintBox.overlaps(l.textBox), isFalse);
          if (!l.fallback) {
            // The artwork covers the window.
            expect(l.imageRect.left, lessThanOrEqualTo(0));
            expect(l.imageRect.top, lessThanOrEqualTo(0));
            expect(l.imageRect.right, greaterThanOrEqualTo(win.width - .001));
            expect(l.imageRect.bottom, greaterThanOrEqualTo(win.height - .001));
          }
        });
      }
    }

    test('Mac: Monet and Strawberries roomy, the other three corner', () {
      for (final name in samples.keys) {
        final l = engine(name, IntroDevice.mac).solve(mac, texts(name));
        final roomy = name == 'monet' || name == 'strawberries';
        expect(l.style, roomy ? IntroStyle.roomy : IntroStyle.corner, reason: name);
      }
    });

    test('contrast: corner ≥ 4.5 : 1 or scrim; roomy title ≥ 3 : 1 or shadow', () {
      for (final name in samples.keys) {
        final l = engine(name, IntroDevice.mac).solve(mac, texts(name));
        if (l.style == IntroStyle.corner) {
          expect(l.contrast >= 4.5 || l.scrim, isTrue, reason: name);
        } else {
          expect(l.contrast >= 3 || l.titleShadow, isTrue, reason: name);
        }
      }
    });

    test('same input 100 times: identical result', () {
      final e = engine('haulers', IntroDevice.mac);
      final first = e.solve(mac, texts('haulers'));
      for (var i = 0; i < 100; i++) {
        final l = e.solve(mac, texts('haulers'));
        expect([l.t, l.textBox, l.hintBox, l.textRgb, l.style], [first.t, first.textBox, first.hintBox, first.textRgb, first.style]);
      }
    });

    test('resize keeps the layout and switches position at most once', () {
      final e = engine('monet', IntroDevice.mac);
      final t = texts('monet');
      var l = e.solve(mac, t);
      final style = l.style;
      var switches = 0;
      final sizes = [
        for (var i = 1; i <= 10; i++) Size(1280 - 52.0 * i, 800 - 24.0 * i),
        for (var i = 9; i >= 0; i--) Size(1280 - 52.0 * i, 800 - 24.0 * i),
      ];
      for (final s in sizes) {
        final next = e.solve(s, t, style: style, previous: l);
        expect(next.style, style);
        expect(next.imageRect.width, greaterThanOrEqualTo(s.width - .001));
        expect(next.imageRect.height, greaterThanOrEqualTo(s.height - .001));
        if (next.anchor != l.anchor || (next.t - l.t).abs() > 1e-9) switches++;
        l = next;
      }
      expect(switches, lessThanOrEqualTo(2), reason: 'there and back');
    });

    test('solves in under 5 ms', () {
      final engines = [for (final n in samples.keys) (engine(n, IntroDevice.mac), texts(n))];
      for (final (e, t) in engines) {
        e.solve(mac, t); // warm up (JIT, text cache)
      }
      final sw = Stopwatch()..start();
      const runs = 20;
      for (var i = 0; i < runs; i++) {
        for (final (e, t) in engines) {
          e.solve(mac, t);
        }
      }
      final ms = sw.elapsedMicroseconds / 1000 / (runs * engines.length);
      // ignore: avoid_print
      print('intro solve: ${ms.toStringAsFixed(2)} ms');
      expect(ms, lessThan(5));
    });
  });

  test('texts: provisional title and missing year', () {
    final t = texts('strawberries');
    expect(t.title, '草莓静物');
    expect(t.artistLine, '路易丝·穆瓦永 · 题名暂定');
    expect(texts('monet').artistLine, '克劳德·莫奈 · 1872');
    expect(texts('monet').titleLength, 5);
  });
}
