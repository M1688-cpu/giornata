// Bundled samples: declared sizes match the JPEGs, every sample has subject
// data, and libraries seeded with an older image for a slot get reseeded.

import 'dart:io';
import 'dart:typed_data';

import 'package:day_art/data/models.dart';
import 'package:day_art/data/samples.dart';
import 'package:flutter_test/flutter_test.dart';

/// Width and height from the first SOFn marker of a baseline or progressive JPEG.
(int, int) jpegSize(Uint8List b) {
  var i = 2;
  while (i + 9 < b.length) {
    if (b[i] != 0xFF) throw FormatException('bad marker at $i');
    final m = b[i + 1];
    final len = (b[i + 2] << 8) | b[i + 3];
    if (m >= 0xC0 && m <= 0xCF && m != 0xC4 && m != 0xC8 && m != 0xCC) {
      return ((b[i + 7] << 8) | b[i + 8], (b[i + 5] << 8) | b[i + 6]);
    }
    i += 2 + len;
  }
  throw const FormatException('no SOF marker');
}

void main() {
  test('five samples with stable IDs', () {
    expect([for (final s in sampleSeeds) s.id], ['sample:01', 'sample:02', 'sample:03', 'sample:04', 'sample:05']);
  });

  for (final s in sampleSeeds) {
    test('${s.id} ${s.file}: size matches the JPEG, subject data present', () {
      final bytes = File('assets/samples/${s.file}').readAsBytesSync();
      expect(jpegSize(bytes), (s.w, s.h));
      final focus = s.file.replaceAll(RegExp(r'\.\w+$'), '');
      expect(File('assets/focus/$focus.json').existsSync(), isTrue);
    });
  }

  test('sample:02 is the public-domain Repin with its source recorded', () {
    final s = sampleSeeds[1];
    expect(s.title, '伏尔加河上的纤夫');
    expect(s.license, '公有领域');
    final a = sampleToArtwork(s, DateTime(2026, 11, 25));
    expect(a.read.path, 'bundle:assets/samples/haulers.jpg');
    expect(a.collection, '俄罗斯国家博物馆');
    expect(a.sourceInstitution, 'Wikimedia Commons');
  });

  group('sampleNeedsSeed', () {
    final s = sampleSeeds[1];
    final created = DateTime(2026, 11, 12);

    test('missing row', () => expect(sampleNeedsSeed(null, s), isTrue));

    test('current row', () => expect(sampleNeedsSeed(sampleToArtwork(s, created), s), isFalse));

    test('row still pointing at the old bundled image', () {
      final old = Artwork(
        id: 'sample:02',
        sourceKind: SourceKind.bundledSample,
        title: '夜游者',
        createdAt: created,
        assets: {
          AssetVariant.read: const ArtAsset(
              variant: AssetVariant.read, path: 'bundle:assets/samples/hopper.jpg', width: 600, height: 328),
        },
      );
      expect(sampleNeedsSeed(old, s), isTrue);
    });
  });
}
