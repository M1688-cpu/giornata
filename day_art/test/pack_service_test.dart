// Content packs: tar reading with hash checks, path safety, collection
// parsing and the facet helpers (no window, no database).

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:day_art/data/categories.dart';
import 'package:day_art/data/models.dart';
import 'package:day_art/data/pack_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

String _sha(List<int> b) => sha256.convert(b).toString();

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('pack_test'));
  tearDown(() => tmp.deleteSync(recursive: true));

  /// Writes [files] under a folder and packs them with the system tar in
  /// POSIX ustar format, in the given order.
  String makeTar(Map<String, List<int>> files) {
    final src = Directory(p.join(tmp.path, 'src'))..createSync();
    for (final MapEntry(:key, :value) in files.entries) {
      File(p.join(src.path, key))
        ..createSync(recursive: true)
        ..writeAsBytesSync(value);
    }
    final out = p.join(tmp.path, 'pack.tar');
    final r = Process.runSync('tar', ['--format', 'ustar', '-cf', out, '-C', src.path, ...files.keys]);
    expect(r.exitCode, 0, reason: '${r.stderr}');
    return out;
  }

  group('isSafeEntryPath', () {
    test('accepts plain relative paths', () {
      expect(isSafeEntryPath('thumb/met_436105.jpg'), isTrue);
      expect(isSafeEntryPath('collection.json'), isTrue);
    });
    test('rejects absolute, parent, empty and non-ASCII paths', () {
      for (final bad in ['/etc/passwd', '../x.jpg', 'a/../../x', 'a//b', './a', 'a/', '名画.jpg', r'a\b']) {
        expect(isSafeEntryPath(bad), isFalse, reason: bad);
      }
    });
  });

  group('tar', () {
    final a = utf8.encode('alpha image bytes');
    final b = List<int>.generate(70000, (i) => i % 251); // spans several blocks
    final c = utf8.encode('{"format":"x"}');

    test('lists and reads entries', () {
      final tar = makeTar({'collection.json': c, 'thumb/a.jpg': a, 'read/b.jpg': b});
      expect(listTarEntries(tar), {'collection.json', 'thumb/a.jpg', 'read/b.jpg'});
      expect(readTarEntry(tar, 'collection.json', limit: 1 << 20), c);
      expect(readTarEntry(tar, 'missing', limit: 1 << 20), isNull);
      expect(() => readTarEntry(tar, 'read/b.jpg', limit: 10), throwsFormatException);
    });

    test('extracts only wanted entries and checks their hashes', () {
      final tar = makeTar({'collection.json': c, 'thumb/a.jpg': a, 'read/b.jpg': b});
      final dest = p.join(tmp.path, 'out');
      final err = extractTar(tar, dest, {'read/b.jpg': _sha(b)}, null);
      expect(err, isNull);
      expect(File(p.join(dest, 'read/b.jpg')).readAsBytesSync(), b);
      expect(File(p.join(dest, 'thumb/a.jpg')).existsSync(), isFalse);
    });

    test('reports a hash mismatch', () {
      final tar = makeTar({'thumb/a.jpg': a});
      final err = extractTar(tar, p.join(tmp.path, 'out'), {'thumb/a.jpg': _sha(b)}, null);
      expect(err, contains('校验失败'));
    });

    test('reports wanted entries the tar lacks', () {
      final tar = makeTar({'thumb/a.jpg': a});
      final err = extractTar(tar, p.join(tmp.path, 'out'), {'thumb/a.jpg': _sha(a), 'read/x.jpg': _sha(a)}, null);
      expect(err, contains('缺少 1 个文件'));
    });

    test('rejects a corrupted header', () {
      final tar = makeTar({'thumb/a.jpg': a});
      final bytes = File(tar).readAsBytesSync();
      bytes[10] ^= 0xFF; // inside the name field: checksum no longer matches
      File(tar).writeAsBytesSync(bytes);
      expect(() => listTarEntries(tar), throwsFormatException);
    });
  });

  group('collection', () {
    Map<String, Object?> art(String path) => {
      'id': 'met:1',
      'title_zh': '题',
      'categories': {'movement': ['baroque'], 'composition': ['diagonal', 'center']},
      'files': {
        'thumb': {'path': path, 'width': 600, 'height': 400, 'bytes': 1, 'sha256': 'x'},
      },
    };

    test('parses works, categories and files', () {
      final c = PackCollection.parse(jsonEncode({
        'format': 'giornata-pack/1',
        'pack': 'p1',
        'title': 'T',
        'version': 2,
        'artworks': [art('thumb/met_1.jpg')],
      }));
      final a = c.artworks.single;
      expect(a.folder, 'met_1');
      expect(a.files[AssetVariant.thumb]!.width, 600);
      expect(a.tags, ['movement:baroque', 'composition:diagonal', 'composition:center']);
    });

    test('refuses unsafe file paths and unknown formats', () {
      expect(
        () => PackCollection.parse(jsonEncode({
          'format': 'giornata-pack/1', 'pack': 'p1', 'title': 'T', 'version': 1,
          'artworks': [art('../evil.jpg')],
        })),
        throwsFormatException,
      );
      expect(() => PackCollection.parse(jsonEncode({'format': 'other'})), throwsFormatException);
    });

    // The built masterpieces-500 pack, when present: it parses and every
    // category key has a display name in the app.
    final built = File('../masterpieces-500/dist/collection.json');
    test('masterpieces-500 collection matches the app vocabulary', () {
      final c = PackCollection.parse(built.readAsStringSync());
      expect(c.artworks.length, 500);
      for (final f in [Facet.movement, Facet.genre, Facet.composition]) {
        final known = {for (final (k, _) in f.vocabulary!) k};
        for (final a in c.artworks) {
          for (final k in a.categories[f.name] ?? const <String>[]) {
            expect(known, contains(k), reason: '${a.id} ${f.name}');
          }
        }
      }
      expect(c.artworks.every((a) => (a.categories['composition'] ?? const []).isNotEmpty), isTrue);
    }, skip: built.existsSync() ? false : 'dist/collection.json not built');

    // The Python-built tar reads with this reader: every entry listed, the
    // first and last works extract with matching hashes.
    final stdTar = File('../masterpieces-500/dist/masterpieces-500-std.tar');
    test('masterpieces-500 standard tar extracts with matching hashes', () {
      final c = PackCollection.parse(built.readAsStringSync());
      final entries = listTarEntries(stdTar.path);
      expect(entries.length, 1 + 2 * 500);
      expect(readTarEntry(stdTar.path, 'collection.json', limit: 64 << 20), built.readAsBytesSync());
      final wanted = {
        for (final a in [c.artworks.first, c.artworks.last])
          for (final v in [AssetVariant.thumb, AssetVariant.read]) a.files[v]!.path: a.files[v]!.sha256,
      };
      expect(extractTar(stdTar.path, p.join(tmp.path, 'out'), wanted, null), isNull);
    }, skip: stdTar.existsSync() && built.existsSync() ? false : 'dist tar not built');
  });

  group('facets', () {
    Artwork art(String id, String? artist, List<String> tags) => Artwork(
      id: id,
      sourceKind: SourceKind.officialPack,
      title: id,
      artist: artist,
      tags: tags,
      assets: const {AssetVariant.read: ArtAsset(variant: AssetVariant.read, path: 'x', width: 1, height: 1)},
      createdAt: DateTime(2026),
    );

    final list = [
      art('a', '卡拉瓦乔', ['movement:baroque', 'composition:diagonal', 'note']),
      art('b', '卡拉瓦乔', ['movement:baroque', 'composition:center']),
      art('c', '维米尔', ['movement:dutch', 'composition:thirds']),
      art('d', null, ['movement:gothic']),
    ];

    test('values come from tags and the artist field', () {
      expect(facetValues(list[0], Facet.composition), ['diagonal']);
      expect(facetValues(list[0], Facet.artist), ['卡拉瓦乔']);
      expect(facetValues(list[3], Facet.artist), isEmpty);
    });

    test('counts: vocabulary order for categories, most works first for artists', () {
      expect(facetCounts(list, Facet.movement), [('gothic', 1), ('baroque', 2), ('dutch', 1)]);
      expect(facetCounts(list, Facet.artist), [('卡拉瓦乔', 2), ('维米尔', 1)]);
      expect(Facet.movement.nameOf('baroque'), '巴洛克');
      expect(Facet.movement.nameOf('unknown'), 'unknown');
    });
  });
}
