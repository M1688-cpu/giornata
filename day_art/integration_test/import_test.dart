// Import pipeline on the real macOS build (plan §7.4, first row, adapted):
// a folder with nested subfolders, one duplicate, one text file and one
// image whose short edge is under 400 px. Uses ImageIO through the native
// channel. Everything imported is removed again at the end.

import 'dart:io';

import 'package:day_art/data/app_state.dart';
import 'package:day_art/data/import_service.dart';
import 'package:day_art/data/models.dart';
import 'package:day_art/platform/mac_window.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('folder import: nested, duplicate, txt, too small, cancel-safe', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await MacWindow.init();
      final state = await AppState.load();
      final before = state.artworks.length;

      final tmp = await getTemporaryDirectory();
      final root = Directory(p.join(tmp.path, 'import_fixture'));
      if (root.existsSync()) root.deleteSync(recursive: true);
      Future<void> put(String asset, String rel) async {
        final bytes = await rootBundle.load('assets/samples/$asset');
        final f = File(p.join(root.path, rel))..createSync(recursive: true);
        f.writeAsBytesSync(bytes.buffer.asUint8List());
      }

      await put('monet.jpg', 'a/monet.jpg');
      await put('scream.jpg', 'a/b/scream.jpg');
      await put('chess.jpg', 'a/b/chess.jpg');
      await put('strawberries.jpg', 'strawberries.jpg');
      await put('haulers.jpg', 'a/haulers.jpg'); // 600 × 278: too small
      await put('monet.jpg', 'a/b/monet copy.jpg'); // duplicate
      File(p.join(root.path, 'notes.txt')).writeAsStringSync('not an image');
      File(p.join(root.path, 'fake.jpg'))
          .writeAsStringSync('not really a jpeg');
      File(p.join(root.path, '.hidden.jpg')).writeAsStringSync('hidden');

      final job = ImportJob(state, 'folder');
      final importedIds = <String>[];
      try {
        await job.scanFolder(root.path);
        expect(job.candidates.length, 6);
        expect(job.skippedOther, 2); // notes.txt and fake.jpg (header check)

        await job.run();
        expect(job.phase, ImportPhase.done);
        expect(
          job.count(ImportOutcome.imported),
          4,
          reason: [
            for (final r in job.results)
              '${r.name}: ${r.outcome.name} ${r.message ?? ''}',
          ].join('\n'),
        );
        expect(job.count(ImportOutcome.duplicate), 1);
        expect(job.count(ImportOutcome.tooSmall), 1);
        expect(job.count(ImportOutcome.failed), 0);

        final imported = state.artworks
            .where((a) => a.importBatchId == job.batchId)
            .toList();
        expect(imported.length, 4);
        for (final a in imported) {
          expect(a.id, startsWith('user:'));
          expect(a.sourceKind, SourceKind.userImport);
          for (final v in [
            AssetVariant.thumb,
            AssetVariant.read,
            AssetVariant.original,
          ]) {
            final asset = a.assets[v]!;
            expect(
              File(state.absolutePathFor(asset)!).existsSync(),
              isTrue,
              reason: '${a.id} $v',
            );
            expect(p.isAbsolute(asset.path), isFalse);
          }
          expect(
            a.read.aspect,
            closeTo(a.assets[AssetVariant.original]!.aspect, 0.01),
          );
        }
        final scream = imported.firstWhere((a) => a.title == 'scream');
        expect(scream.read.width, 484);
        expect(scream.read.height, 600);

        // Subject data from Vision on import (intro plan §1.2, §8 step 4).
        importedIds.addAll(imported.map((a) => a.id));
        for (final a in imported) {
          expect(await state.db.loadFocus(a.id), isNotNull, reason: a.id);
        }
        final chess = imported.firstWhere((a) => a.title == 'chess');
        final chessFocus = (await state.db.loadFocus(chess.id))!;
        expect(chessFocus.source, 'vision');
        expect(chessFocus.faces.length, 4);
        // The bundled sample of the same painting was computed the same way.
        final bundled = (await state.db.loadFocus('sample:03'))!;
        var diff = 0;
        for (var i = 0; i < 1024; i++) {
          diff += (chessFocus.saliency[i] - bundled.saliency[i]).abs();
        }
        // ignore: avoid_print
        print(
          'chess saliency mean |Δ| = ${(diff / 1024 / 255).toStringAsFixed(4)}',
        );
        expect(diff / 1024 / 255, lessThan(0.05));

        // "仍然加入": force-import the too-small item.
        final small = job.results
            .where((r) => r.outcome == ImportOutcome.tooSmall)
            .map((r) => r.path)
            .toList();
        await job.run(force: true, only: small);
        expect(job.count(ImportOutcome.imported), 5);

        // Re-importing the same folder yields only duplicates.
        final again = ImportJob(state, 'folder');
        await again.scanFolder(root.path);
        await again.run();
        expect(again.count(ImportOutcome.imported), 0);
        expect(again.count(ImportOutcome.duplicate), 6);

        // Originals can disappear; the library copy still opens.
        root.deleteSync(recursive: true);
        final any = state.artworks.firstWhere(
          (a) => a.importBatchId == job.batchId,
        );
        expect(File(state.absolutePathFor(any.read)!).existsSync(), isTrue);

        // No staging leftovers.
        expect(
          Directory(p.join(state.dataDir, 'imports', '.staging')).existsSync(),
          isFalse,
        );
      } finally {
        // Only what this test imported; never touch the user's own imports.
        for (final a
            in state.artworks
                .where((a) => a.importBatchId == job.batchId)
                .toList()) {
          await state.removeImported(a.id);
        }
        if (root.existsSync()) root.deleteSync(recursive: true);
      }
      expect(state.artworks.length, before);
      // Subject rows go with the artwork (ON DELETE CASCADE).
      for (final id in importedIds) {
        expect(await state.db.loadFocus(id), isNull, reason: id);
      }
    });
  });
  testWidgets('folder import: every format, named or not', (tester) async {
    await tester.runAsync(() async {
      await MacWindow.init();
      final state = await AppState.load();
      final before = state.artworks.length;

      final tmp = await getTemporaryDirectory();
      final root = Directory(p.join(tmp.path, 'import_formats'));
      if (root.existsSync()) root.deleteSync(recursive: true);
      root.createSync(recursive: true);
      Future<String> sample(String asset) async {
        final bytes = await rootBundle.load('assets/samples/$asset');
        final f = File(p.join(tmp.path, 'src_$asset'))
          ..writeAsBytesSync(bytes.buffer.asUint8List());
        return f.path;
      }

      final monet = await sample('monet.jpg');
      // Everything ImageIO can write that the importer accepts.
      const encodings = {
        'png': 'public.png',
        'gif': 'com.compuserve.gif',
        'tiff': 'public.tiff',
        'jp2': 'public.jpeg-2000',
        'heic': 'public.heic',
        'avif': 'public.avif',
        'bmp': 'com.microsoft.bmp',
        'psd': 'com.adobe.photoshop-image',
        'tga': 'com.truevision.tga-image',
        'exr': 'com.ilm.openexr-image',
      };
      var i = 0;
      for (final MapEntry(key: ext, value: uti) in encodings.entries) {
        final dst = p.join(root.path, 'level${i++ % 3}', 'deep', 'monet.$ext');
        Directory(p.dirname(dst)).createSync(recursive: true);
        expect(
          await MacWindow.debugEncode(monet, dst, uti),
          isTrue,
          reason: ext,
        );
      }
      // A PNG with no extension and one wearing a .jpg name.
      expect(
        await MacWindow.debugEncode(
          await sample('scream.jpg'),
          p.join(root.path, 'untitled'),
          'public.png',
        ),
        isTrue,
      );
      expect(
        await MacWindow.debugEncode(
          await sample('chess.jpg'),
          p.join(root.path, 'mislabelled.jpg'),
          'public.png',
        ),
        isTrue,
      );
      File(p.join(root.path, 'readme.md')).writeAsStringSync('# not an image');
      File(p.join(root.path, 'clip.mov')).writeAsBytesSync(List.filled(64, 7));

      final job = ImportJob(state, 'folder');
      try {
        await job.scanPaths([root.path]);
        expect(job.candidates.length, encodings.length + 2);
        expect(job.skippedOther, 2);

        await job.run();
        final report = [
          for (final r in job.results)
            '${r.name}: ${r.outcome.name} ${r.message ?? ''}',
        ].join('\n');
        // ignore: avoid_print
        print(report);
        expect(
          job.count(ImportOutcome.imported),
          encodings.length + 2,
          reason: report,
        );

        final imported = state.artworks
            .where((a) => a.importBatchId == job.batchId)
            .toList();
        for (final a in imported) {
          final read = File(state.absolutePathFor(a.read)!);
          expect(read.existsSync(), isTrue, reason: a.originalFilename);
          expect(
            a.read.aspect,
            closeTo(a.assets[AssetVariant.original]!.aspect, 0.01),
            reason: a.originalFilename,
          );
        }
        final untitled = imported.firstWhere(
          (a) => a.originalFilename == 'untitled',
        );
        expect(
          untitled.assets[AssetVariant.original]!.path,
          endsWith('original.png'),
        );
        final tga = imported.firstWhere(
          (a) => a.originalFilename == 'monet.tga',
        );
        expect(
          tga.assets[AssetVariant.original]!.path,
          endsWith('original.tga'),
        );
      } finally {
        for (final a
            in state.artworks
                .where((a) => a.importBatchId == job.batchId)
                .toList()) {
          await state.removeImported(a.id);
        }
        if (root.existsSync()) root.deleteSync(recursive: true);
      }
      expect(state.artworks.length, before);
    });
  });
}
