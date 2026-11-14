// Subject data for the intro layout (intro plan §1.2): a 32 × 32 grid per
// artwork with saliency, luminance, busyness and mean colour, plus face
// boxes. Bundled samples ship it in assets/focus/<file>.json; imports get
// it from Apple Vision through the `dayart/window` channel (computeFocus).
//
// Grids are stored as uint8 (value × 255). Cells run row by row from the
// top-left; face boxes are normalised to 0–1 with a top-left origin.
//
// No Flutter imports: tool/make_focus_assets.dart uses this file too.

import 'dart:convert';
import 'dart:typed_data';

class FaceBox {
  const FaceBox(this.x, this.y, this.w, this.h, [this.confidence = 1]);
  final double x, y, w, h, confidence;

  Map<String, double> toJson() => {'x': x, 'y': y, 'w': w, 'h': h, 'c': confidence};

  static FaceBox fromJson(Map<String, Object?> m) => FaceBox(
        (m['x'] as num).toDouble(),
        (m['y'] as num).toDouble(),
        (m['w'] as num).toDouble(),
        (m['h'] as num).toDouble(),
        (m['c'] as num?)?.toDouble() ?? 1,
      );

  /// Clipped to the image (§1.2: faces are clipped to [0, 1] first).
  FaceBox clipped() {
    final x0 = x.clamp(0.0, 1.0), y0 = y.clamp(0.0, 1.0);
    final x1 = (x + w).clamp(0.0, 1.0), y1 = (y + h).clamp(0.0, 1.0);
    return FaceBox(x0, y0, x1 - x0, y1 - y0, confidence);
  }
}

class FocusData {
  FocusData({
    required this.saliency,
    required this.luminance,
    required this.busyness,
    required this.rgb,
    required this.faces,
    this.source = 'vision',
    this.version = currentVersion,
  })  : assert(saliency.length == cells),
        assert(luminance.length == cells),
        assert(busyness.length == cells),
        assert(rgb.length == cells * 3);

  static const n = 32;
  static const cells = n * n;
  static const currentVersion = 1;

  /// Faces below this confidence are dropped (§1.2).
  static const minFaceConfidence = 0.5;

  /// Vision saliency resampled to the grid, normalised so the peak is 255.
  final Uint8List saliency;

  /// Mean relative luminance Y of each cell.
  final Uint8List luminance;

  /// L* standard deviation / 100 + mean L* gradient / 100, clamped to 1.
  final Uint8List busyness;

  /// Mean sRGB of each cell, three bytes per cell.
  final Uint8List rgb;

  /// Faces with confidence ≥ 0.5, clipped to the image.
  final List<FaceBox> faces;

  /// `vision`, `ft` (frequency-tuned fallback) or `manual`.
  final String source;
  final int version;

  /// Stand-in when no subject data can be computed: a centre-weighted
  /// subject over a mid-dark, textured background, so the intro uses the
  /// corner layout with light text and a scrim.
  factory FocusData.neutral() {
    final sal = <double>[];
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        final dx = (x + .5) / n - .5, dy = (y + .5) / n - .5;
        sal.add(1 - ((dx * dx + dy * dy) / .18).clamp(0.0, 1.0));
      }
    }
    return FocusData.fromValues(
      saliency: sal,
      luminance: List.filled(cells, .18),
      busyness: List.filled(cells, .2),
      rgb: List.filled(cells * 3, 96),
      faces: const [],
      source: 'neutral',
    );
  }

  double sal(int i) => saliency[i] / 255;
  double lum(int i) => luminance[i] / 255;
  double busy(int i) => busyness[i] / 255;

  static Uint8List quantize(List<num> v) =>
      Uint8List.fromList([for (final x in v) (x * 255).round().clamp(0, 255)]);

  /// From grids of 0–1 values (asset JSON or the native channel).
  factory FocusData.fromValues({
    required List<num> saliency,
    required List<num> luminance,
    required List<num> busyness,
    required List<int> rgb,
    required List<FaceBox> faces,
    String source = 'vision',
  }) =>
      FocusData(
        saliency: quantize(saliency),
        luminance: quantize(luminance),
        busyness: quantize(busyness),
        rgb: Uint8List.fromList(rgb),
        faces: [
          for (final f in faces)
            if (f.confidence >= minFaceConfidence) f.clipped(),
        ],
        source: source,
      );

  /// Asset / channel format: `saliency`, `luminance`, `busyness` (1024
  /// values 0–1), `rgb` (3072 bytes), `faces` [{x, y, w, h, c}].
  factory FocusData.fromJson(Map<String, Object?> m) => FocusData.fromValues(
        saliency: (m['saliency'] as List).cast<num>(),
        luminance: (m['luminance'] as List).cast<num>(),
        busyness: (m['busyness'] as List).cast<num>(),
        rgb: (m['rgb'] as List).cast<num>().map((v) => v.toInt()).toList(),
        faces: [for (final f in (m['faces'] as List? ?? const [])) FaceBox.fromJson((f as Map).cast())],
        source: m['source'] as String? ?? 'vision',
      );

  Map<String, Object?> toJson() => {
        'version': version,
        'source': source,
        'n': n,
        'saliency': [for (final v in saliency) v / 255],
        'luminance': [for (final v in luminance) v / 255],
        'busyness': [for (final v in busyness) v / 255],
        'rgb': rgb,
        'faces': [for (final f in faces) f.toJson()],
      };

  String facesJson() => jsonEncode([for (final f in faces) f.toJson()]);

  static List<FaceBox> parseFaces(String json) =>
      [for (final f in jsonDecode(json) as List) FaceBox.fromJson((f as Map).cast())];

  /// Vision heatmap → grid (§1.2): each cell averages 4 × 4 bilinear
  /// samples, then the grid is divided by its maximum. Returns 0–1 values.
  static List<double> resampleHeatmap(List<num> data, int w, int h) {
    final out = List<double>.filled(cells, 0);
    double at(int x, int y) => data[y * w + x].toDouble();
    for (var gy = 0; gy < n; gy++) {
      for (var gx = 0; gx < n; gx++) {
        var s = 0.0;
        for (var sy = 0; sy < 4; sy++) {
          for (var sx = 0; sx < 4; sx++) {
            final x = ((gx + (sx + .5) / 4) / n) * w - .5;
            final y = ((gy + (sy + .5) / 4) / n) * h - .5;
            final x0 = x.floor().clamp(0, w - 1), y0 = y.floor().clamp(0, h - 1);
            final x1 = (x0 + 1).clamp(0, w - 1), y1 = (y0 + 1).clamp(0, h - 1);
            final fx = (x - x0).clamp(0.0, 1.0), fy = (y - y0).clamp(0.0, 1.0);
            s += at(x0, y0) * (1 - fx) * (1 - fy) +
                at(x1, y0) * fx * (1 - fy) +
                at(x0, y1) * (1 - fx) * fy +
                at(x1, y1) * fx * fy;
          }
        }
        out[gy * n + gx] = s / 16;
      }
    }
    var mx = 0.0;
    for (final v in out) {
      if (v > mx) mx = v;
    }
    if (mx > 0) {
      for (var i = 0; i < cells; i++) {
        out[i] /= mx;
      }
    }
    return out;
  }
}
