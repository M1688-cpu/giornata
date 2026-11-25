// Header recognition for the importer: every supported format is found from
// its first bytes, whatever the file is called.

import 'dart:io';

import 'package:day_art/data/import_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

List<int> pad(List<int> h) => [...h, ...List.filled(16 - h.length, 0)];
List<int> ascii(String s) => s.codeUnits;

void main() {
  test('sniffFormat recognises each format', () {
    final cases = <String, List<int>>{
      'jpg': [0xFF, 0xD8, 0xFF, 0xE1],
      'png': [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A],
      'gif': ascii('GIF89a'),
      'webp': [...ascii('RIFF'), 1, 2, 3, 4, ...ascii('WEBPVP8 ')],
      'bmp': [...ascii('BM'), 0x36, 0x10, 0, 0, 0, 0, 0, 0, 0x36, 0],
      'psd': ascii('8BPS'),
      'exr': [0x76, 0x2F, 0x31, 0x01],
      'jp2': [0, 0, 0, 0x0C, 0x6A, 0x50, 0x20, 0x20, 0x0D, 0x0A, 0x87, 0x0A],
      'j2k': [0xFF, 0x4F, 0xFF, 0x51],
      'jxl': [0xFF, 0x0A],
      'raf': ascii('FUJIFILMCCD-RAW '),
      'orf': ascii('IIRO'),
      'rw2': [0x49, 0x49, 0x55, 0x00],
      'tif': [0x4D, 0x4D, 0x00, 0x2A],
      'heic': [0, 0, 0, 0x18, ...ascii('ftypheic')],
      'heif': [0, 0, 0, 0x18, ...ascii('ftypmif1')],
      'avif': [0, 0, 0, 0x1C, ...ascii('ftypavif')],
      'cr3': [0, 0, 0, 0x18, ...ascii('ftypcrx ')],
    };
    for (final MapEntry(key: ext, value: h) in cases.entries) {
      expect(sniffFormat(pad(h)), ext, reason: ext);
    }
    // Little-endian TIFF (also DNG, NEF, CR2, ARW…).
    expect(sniffFormat(pad([0x49, 0x49, 0x2A, 0x00])), 'tif');
  });

  test('sniffFormat rejects non-images', () {
    expect(sniffFormat(ascii('hello world!!!!!')), isNull);
    expect(sniffFormat(pad(ascii('%PDF-1.7'))), isNull);
    expect(sniffFormat(pad([0x50, 0x4B, 0x03, 0x04])), isNull); // zip
    expect(sniffFormat(pad([0, 0, 0, 0x18, ...ascii('ftypmp42')])), isNull);
    expect(sniffFormat(pad(ascii('BM'))..[6] = 1), isNull); // "BM…" text
    expect(sniffFormat([0xFF, 0xD8]), isNull); // too short
  });

  group('files on disk', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('dayart_fmt'));
    tearDown(() => dir.deleteSync(recursive: true));

    File put(String name, List<int> bytes) =>
        File(p.join(dir.path, name))..writeAsBytesSync(pad(bytes));

    test('the header decides, not the extension', () {
      final png = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
      expect(isImportable(put('no_extension', png)), isTrue);
      expect(isImportable(put('mislabelled.jpg', png)), isTrue);
      expect(isImportable(put('photo.PNG', png)), isTrue);
      expect(isImportable(put('fake.jpg', ascii('not a jpeg'))), isFalse);
      expect(isImportable(put('notes.txt', ascii('just text'))), isFalse);
      // TGA has no signature: taken by extension, checked again by ImageIO.
      expect(isImportable(put('scan.tga', [0, 0, 2])), isTrue);
    });

    test('originalExtension keeps known extensions, else sniffs', () {
      final tiff = [0x49, 0x49, 0x2A, 0x00];
      expect(originalExtension(put('shot.NEF', tiff).path), 'nef');
      expect(originalExtension(put('shot.dng', tiff).path), 'dng');
      expect(originalExtension(put('scan', tiff).path), 'tif');
      expect(
        originalExtension(put('export.data', [0xFF, 0xD8, 0xFF]).path),
        'jpg',
      );
    });
  });

  test('picker filter covers every sniffed format', () {
    for (final ext in [
      'jpg', 'png', 'gif', 'webp', 'bmp', 'psd', 'exr', 'jp2', 'j2k', //
      'jxl', 'raf', 'orf', 'rw2', 'tif', 'heic', 'heif', 'avif', 'cr3',
    ]) {
      expect(importExtensions, contains(ext));
    }
  });
}
