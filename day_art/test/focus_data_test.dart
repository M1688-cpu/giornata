// Bundled subject data (intro plan §1.2, §8 step 4): assets/focus/*.json
// must match the Apple Vision output in design-refs/intro-data.js.

import 'dart:convert';
import 'dart:io';

import 'package:day_art/data/focus.dart';
import 'package:flutter_test/flutter_test.dart';

import '../tool/make_focus_assets.dart';

void main() {
  const introData = '../design-refs/intro-data.js';
  final data = File(introData).existsSync() ? readIntroData(introData) : null;

  for (final name in ['monet', 'haulers', 'chess', 'scream', 'strawberries']) {
    test('$name: asset grids equal intro-data.js', () {
      final asset = FocusData.fromJson((jsonDecode(File('assets/focus/$name.json').readAsStringSync()) as Map).cast());
      final ref = focusFromIntroRecord((data![name] as Map).cast());
      expect(asset.saliency, ref.saliency);
      expect(asset.luminance, ref.luminance);
      expect(asset.busyness, ref.busyness);
      expect(asset.rgb, ref.rgb);
      expect(asset.faces.length, ref.faces.length);
      for (var i = 0; i < ref.faces.length; i++) {
        expect(asset.faces[i].x, closeTo(ref.faces[i].x, 1e-3));
        expect(asset.faces[i].y, closeTo(ref.faces[i].y, 1e-3));
        expect(asset.faces[i].w, closeTo(ref.faces[i].w, 1e-3));
        expect(asset.faces[i].h, closeTo(ref.faces[i].h, 1e-3));
      }
      // Peak saliency is 1 after normalisation.
      expect(asset.saliency.reduce((a, b) => a > b ? a : b), 255);
    }, skip: data == null ? 'design-refs/intro-data.js not found' : false);
  }

  test('chess: four faces with confidence ≥ 0.5 (§1.2)', () {
    final chess = FocusData.fromJson((jsonDecode(File('assets/focus/chess.json').readAsStringSync()) as Map).cast());
    expect(chess.faces.length, 4);
    for (final f in chess.faces) {
      expect(f.x, inInclusiveRange(0, 1));
      expect(f.x + f.w, lessThanOrEqualTo(1));
      expect(f.y + f.h, lessThanOrEqualTo(1));
    }
  });

  test('faces below 0.5 are dropped and boxes are clipped', () {
    final f = FocusData.fromValues(
      saliency: List.filled(1024, 0.5),
      luminance: List.filled(1024, 0.5),
      busyness: List.filled(1024, 0.1),
      rgb: List.filled(3072, 128),
      faces: const [FaceBox(-.1, .9, .3, .3, .9), FaceBox(.4, .4, .1, .1, .3)],
    );
    expect(f.faces.length, 1);
    expect(f.faces.first.x, 0);
    expect(f.faces.first.w, closeTo(.2, 1e-9));
    expect(f.faces.first.h, closeTo(.1, 1e-9));
  });

  test('heatmap resampling: a single hot pixel maps to its cell', () {
    final heat = List<double>.filled(68 * 68, 0)..[34 * 68 + 34] = 1;
    final g = FocusData.resampleHeatmap(heat, 68, 68);
    final peak = g.indexOf(g.reduce((a, b) => a > b ? a : b));
    expect(peak ~/ 32, 16);
    expect(peak % 32, 16);
  });
}
