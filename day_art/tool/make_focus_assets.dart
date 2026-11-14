// Converts the Apple Vision output of design-refs/tools/saliency.swift
// (design-refs/intro-data.js) into assets/focus/<file>.json for the five
// bundled samples (intro plan §1.2, §8 step 4).
//
//   cd day_art
//   swift ../design-refs/tools/saliency.swift ../design-refs/img > ../design-refs/intro-data.js  # optional refresh
//   dart run tool/make_focus_assets.dart [../design-refs/intro-data.js]
//
// Grid definitions follow lib/data/focus.dart: saliency = heatmap resampled
// to 32 × 32 and normalised; luminance = grid.lum; busyness = grid.std +
// grid.edge; rgb = grid.rgb; faces with confidence ≥ 0.5, clipped.

import 'dart:convert';
import 'dart:io';

import 'package:day_art/data/focus.dart';

Map<String, Object?> readIntroData(String path) {
  final src = File(path).readAsStringSync();
  final start = src.indexOf('{');
  final end = src.lastIndexOf('}');
  return (jsonDecode(src.substring(start, end + 1)) as Map).cast<String, Object?>();
}

/// One sample's record from intro-data.js as FocusData.
FocusData focusFromIntroRecord(Map<String, Object?> r) {
  final sal = (r['sal'] as Map).cast<String, Object?>();
  final grid = (r['grid'] as Map).cast<String, Object?>();
  final std = (grid['std'] as List).cast<num>();
  final edge = (grid['edge'] as List).cast<num>();
  return FocusData.fromValues(
    saliency: FocusData.resampleHeatmap((sal['data'] as List).cast<num>(), sal['w'] as int, sal['h'] as int),
    luminance: (grid['lum'] as List).cast<num>(),
    busyness: [for (var i = 0; i < std.length; i++) std[i] + edge[i]],
    rgb: [for (final c in grid['rgb'] as List) ...(c as List).cast<int>()],
    faces: [for (final f in r['faces'] as List? ?? const []) FaceBox.fromJson((f as Map).cast())],
  );
}

void main(List<String> args) {
  final path = args.isNotEmpty ? args.first : '../design-refs/intro-data.js';
  final data = readIntroData(path);
  final out = Directory('assets/focus')..createSync(recursive: true);
  for (final MapEntry(:key, :value) in data.entries) {
    final r = (value as Map).cast<String, Object?>();
    final focus = focusFromIntroRecord(r);
    final json = {...focus.toJson(), 'w': r['w'], 'h': r['h']};
    // Three decimals are enough for a uint8 grid and keep the files small.
    final text = jsonEncode(json, toEncodable: (o) => o)
        .replaceAllMapped(RegExp(r'(\d+\.\d{3})\d+'), (m) => m[1]!);
    File('${out.path}/$key.json').writeAsStringSync('$text\n');
    stdout.writeln('assets/focus/$key.json  faces ${focus.faces.length}');
  }
}
