// Content packs on the real macOS build (pack_service.dart): a three-work
// test pack served from a local HTTP server.
//   A  already in the gallery as a folder import of the same original:
//      updated in place (ID, favourite kept), no files downloaded for it;
//   B, C new: added from the 标准版 tar;
//   then the 高清原图 tar resumes from a half-downloaded file (Range) and
//   adds originals to B and C; a tar with a wrong checksum changes nothing.
// Images are re-encoded samples (PNG), so nothing matches the owner's
// library. Everything created is removed at the end and the user tables and
// prefs are restored (shared sandbox).

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:day_art/data/app_state.dart';
import 'package:day_art/data/categories.dart';
import 'package:day_art/data/import_service.dart';
import 'package:day_art/data/models.dart';
import 'package:day_art/data/pack_service.dart';
import 'package:day_art/platform/mac_window.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'db_snapshot.dart';
import 'prefs_snapshot.dart';

const _pack = 'giornata-test-pack';

/// Minimal POSIX ustar writer (regular files, ASCII names < 100 bytes).
Uint8List _tar(List<(String, List<int>)> files) {
  final out = BytesBuilder();
  for (final (name, data) in files) {
    final h = Uint8List(512);
    void put(int o, String s) => h.setRange(o, o + s.length, latin1.encode(s));
    put(0, name);
    put(100, '0000644\x00');
    put(108, '0000000\x00');
    put(116, '0000000\x00');
    put(124, '${data.length.toRadixString(8).padLeft(11, '0')}\x00');
    put(136, '00000000000\x00');
    put(148, '        ');
    h[156] = 0x30;
    put(257, 'ustar\x0000');
    final sum = h.fold<int>(0, (a, b) => a + b);
    put(148, '${sum.toRadixString(8).padLeft(6, '0')}\x00 ');
    out
      ..add(h)
      ..add(data)
      ..add(Uint8List((512 - data.length % 512) % 512));
  }
  out.add(Uint8List(1024));
  return out.takeBytes();
}

String _sha(List<int> b) => sha256.convert(b).toString();

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // semanticsEnabled: false: on this Mac an assistive app keeps a semantics
  // handle open, which fails the end-of-test check (seen with import_test).
  testWidgets('pack: in-place update, add, resume, checksum failure', semanticsEnabled: false, (tester) async {
    await tester.runAsync(() async {
      await MacWindow.init();
      final prefs = await PrefsSnapshot.take();
      final state = await AppState.load();
      final snapshot = await DbSnapshot.take(state.db.db);
      final before = state.artworks.length;

      final tmp = Directory(p.join((await getTemporaryDirectory()).path, 'pack_fixture'));
      if (tmp.existsSync()) tmp.deleteSync(recursive: true);
      tmp.createSync(recursive: true);

      // Three originals: samples re-encoded as PNG (fresh bytes).
      final originals = <String, Uint8List>{};
      for (final (id, asset) in const [('test:a', 'monet.jpg'), ('test:b', 'scream.jpg'), ('test:c', 'chess.jpg')]) {
        final src = File(p.join(tmp.path, asset))
          ..writeAsBytesSync((await rootBundle.load('assets/samples/$asset')).buffer.asUint8List());
        final png = p.join(tmp.path, '${id.substring(5)}.png');
        expect(await MacWindow.debugEncode(src.path, png, 'public.png'), isTrue);
        originals[id] = File(png).readAsBytesSync();
      }

      // A is already in the gallery: a folder import of the same file.
      final importDir = Directory(p.join(tmp.path, 'import'))..createSync();
      File(p.join(importDir.path, '莫奈《印象·日出》.png')).writeAsBytesSync(originals['test:a']!);
      final job = ImportJob(state, 'folder');
      await job.scanFolder(importDir.path);
      await job.run();
      final imported = state.artworks.singleWhere((a) => a.importBatchId == job.batchId);
      await state.toggleFavorite(imported.id);

      // Pack files: thumb/read made like the pack tool does, plus originals.
      final files = <String, Uint8List>{};
      final entries = <Map<String, Object?>>[];
      for (final (id, title, artist, cats) in [
        ('test:a', '印象·日出', '克劳德·莫奈', {'movement': ['impressionism'], 'genre': ['landscape'], 'composition': ['horizontal', 'thirds']}),
        ('test:b', '呐喊', '爱德华·蒙克', {'movement': ['modern'], 'genre': <String>[], 'composition': ['diagonal']}),
        ('test:c', '下棋', '佚名', {'movement': ['renaissance'], 'genre': ['genre'], 'composition': ['center']}),
      ]) {
        final stem = id.replaceAll(':', '_');
        final o = p.join(tmp.path, '${id.substring(5)}.png');
        final dims = await MacWindow.makeDerivatives(
          src: o,
          thumb: p.join(tmp.path, '$stem.thumb.jpg'),
          read: p.join(tmp.path, '$stem.read.jpg'),
        );
        Map<String, Object?> file(String variant, String path, Uint8List bytes, int w, int h) {
          files[path] = bytes;
          return {'path': path, 'width': w, 'height': h, 'bytes': bytes.length, 'sha256': _sha(bytes)};
        }

        entries.add({
          'id': id,
          'title_zh': title,
          'title_en': title,
          'artist_zh': artist,
          'year': 1872,
          'date_display': '1872',
          'collection': '测试馆',
          'source_institution': 'Test',
          'license': 'Public domain (test)',
          'categories': cats,
          'files': {
            'thumb': file('thumb', 'thumb/$stem.jpg', File(p.join(tmp.path, '$stem.thumb.jpg')).readAsBytesSync(),
                dims['thumbWidth']!, dims['thumbHeight']!),
            'read': file('read', 'read/$stem.jpg', File(p.join(tmp.path, '$stem.read.jpg')).readAsBytesSync(),
                dims['readWidth']!, dims['readHeight']!),
            'original': file('original', 'original/$stem.png', originals[id]!, dims['width']!, dims['height']!),
          },
        });
      }
      final collection = utf8.encode(jsonEncode({
        'format': 'giornata-pack/1',
        'pack': _pack,
        'title': '测试包',
        'version': 1,
        'artworks': entries,
      }));
      List<(String, List<int>)> tarOf(String dir) => [
        ('collection.json', collection),
        for (final MapEntry(:key, :value) in files.entries)
          if (key.startsWith('$dir/')) (key, value),
      ];
      final std = _tar([...tarOf('thumb'), ...tarOf('read').skip(1)]);
      final hd = _tar(tarOf('original'));
      var badSha = false;
      String catalog() => jsonEncode({
        'format': 'giornata-catalog/1',
        'packs': [
          {
            'id': _pack,
            'title': '测试包',
            'version': 1,
            'artworks': 3,
            'collection': {'file': 'collection.json', 'bytes': collection.length, 'sha256': _sha(collection)},
            'variants': [
              {'file': 'std.tar', 'kind': 'standard', 'title': '标准版', 'bytes': std.length, 'sha256': badSha ? _sha([1]) : _sha(std)},
              {'file': 'hd.tar', 'kind': 'hd', 'title': '高清原图', 'bytes': hd.length, 'sha256': _sha(hd)},
            ],
          },
        ],
      });

      // Local server with Range support; counts requests per file.
      final hits = <String, int>{};
      final ranges = <String>[];
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((req) async {
        final name = req.uri.pathSegments.last;
        hits[name] = (hits[name] ?? 0) + 1;
        final body = switch (name) {
          'catalog.json' => utf8.encode(catalog()),
          'collection.json' => collection,
          'std.tar' => std,
          'hd.tar' => hd,
          _ => null,
        };
        if (body == null) {
          req.response.statusCode = 404;
        } else if (req.headers.value('range') case final r?) {
          ranges.add('$name $r');
          final from = int.parse(RegExp(r'bytes=(\d+)-').firstMatch(r)!.group(1)!);
          req.response
            ..statusCode = 206
            ..headers.set('content-range', 'bytes $from-${body.length - 1}/${body.length}')
            ..add(body.sublist(from));
        } else {
          req.response.add(body);
        }
        await req.response.close();
      });
      await state.prefs.setString(packCatalogUrlKey, 'http://127.0.0.1:${server.port}/catalog.json');

      Artwork byPackOrImport(String id) => state.byId(id) ?? state.byId(imported.id)!;
      try {
        // 1. 标准版: A updated in place, B and C added.
        final first = PackJob(state);
        await first.installFromCatalog('standard');
        expect(first.phase, PackPhase.done, reason: first.message);
        expect((first.updated, first.added, first.filled), (1, 2, 0));
        expect(state.artworks.length, before + 3);

        final a = state.byId(imported.id)!;
        expect(state.byId('test:a'), isNull, reason: 'A keeps its import ID');
        expect(a.title, '印象·日出');
        expect(a.artist, '克劳德·莫奈');
        expect(a.year, '1872');
        expect(a.sourceKind, SourceKind.officialPack);
        expect(facetValues(a, Facet.composition), ['horizontal', 'thirds']);
        expect(state.isFavorite(a.id), isTrue);
        for (final id in ['test:b', 'test:c']) {
          final art = state.byId(id)!;
          expect(art.sourceKind, SourceKind.officialPack);
          expect(art.assets.keys.toSet(), {AssetVariant.thumb, AssetVariant.read});
          for (final asset in art.assets.values) {
            final f = File(state.absolutePathFor(asset)!);
            expect(_sha(f.readAsBytesSync()), asset.sha256, reason: '$id ${asset.variant}');
            expect(p.isAbsolute(asset.path), isFalse);
          }
        }
        expect(facetValues(state.byId('test:b')!, Facet.genre), isEmpty);
        expect(hits['std.tar'], 1);

        // ignore: avoid_print
        print('pack_test: step done before: 2. Again: nothing');
        // 2. Again: nothing to download.
        final again = PackJob(state);
        await again.installFromCatalog('standard');
        expect(again.phase, PackPhase.done);
        expect((again.added, again.filled), (0, 0));
        expect(hits['std.tar'], 1);

        // ignore: avoid_print
        print('pack_test: step done before: 3. 高清原图, resuming');
        // 3. 高清原图, resuming a half download: originals for B and C only
        //    (A has its imported original).
        final dl = Directory(p.join(state.dataDir, 'packs', '.download'))..createSync(recursive: true);
        File(p.join(dl.path, 'hd.tar')).writeAsBytesSync(hd.sublist(0, hd.length ~/ 2));
        final hdJob = PackJob(state);
        await hdJob.installFromCatalog('hd');
        expect(hdJob.phase, PackPhase.done, reason: hdJob.message);
        expect(hdJob.filled, 2);
        expect(ranges, ['hd.tar bytes=${hd.length ~/ 2}-']);
        expect(File(p.join(dl.path, 'hd.tar')).existsSync(), isFalse, reason: 'tar removed after install');
        for (final id in ['test:b', 'test:c']) {
          final o = state.byId(id)!.assets[AssetVariant.original]!;
          expect(File(state.absolutePathFor(o)!).readAsBytesSync(), originals[id]);
        }
        expect(byPackOrImport('test:a').assets[AssetVariant.original]!.path, startsWith('imports/'));

        // ignore: avoid_print
        print('pack_test: step done before: 4. A tar that fai');
        // 4. A tar that fails its checksum: failed, library unchanged.
        await state.db.deleteArtwork('test:c');
        await state.reload();
        final count = state.artworks.length;
        badSha = true;
        final bad = PackJob(state);
        await bad.installFromCatalog('standard');
        expect(bad.phase, PackPhase.failed);
        expect(bad.message, contains('校验失败'));
        expect(state.artworks.length, count);
        expect(Directory(p.join(state.dataDir, 'packs', '.staging')).existsSync(), isFalse);

        // ignore: avoid_print
        print('pack_test: step done before: PackStatus counts');
        // PackStatus counts what is present.
        final st = (await PackStatus.load(state, _pack))!;
        expect((st.total, st.present, st.withOriginal), (3, 2, 2));
      } finally {
        await server.close(force: true);
        for (final id in ['test:b', 'test:c', imported.id]) {
          await state.db.deleteArtwork(id);
        }
        for (final d in [
          p.join(state.dataDir, 'packs', _pack),
          p.join(state.dataDir, 'packs', '.download'),
          p.join(state.dataDir, 'imports', imported.id.substring(5)),
        ]) {
          if (Directory(d).existsSync()) Directory(d).deleteSync(recursive: true);
        }
        await snapshot.restore();
        await prefs.restore();
        await state.reload();
        tmp.deleteSync(recursive: true);
      }
      expect(state.artworks.length, before);
      // ignore: avoid_print
      print('pack_test: all steps passed, library back to $before works');
    });
  });
}
