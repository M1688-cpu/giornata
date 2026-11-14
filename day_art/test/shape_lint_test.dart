// Plan §2.3: components reference shape tokens only. No literal
// `BorderRadius.circular(` anywhere in lib/, and no RoundedRectangleBorder
// with a radius (artwork uses the square DayArtShapes.artwork).

import 'dart:io';

import 'package:day_art/data/import_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('no BorderRadius.circular in lib/', () {
    final offenders = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      final lines = f.readAsLinesSync();
      for (final (i, l) in lines.indexed) {
        if (l.contains('BorderRadius.circular(') || l.contains('RoundedRectangleBorder(borderRadius')) {
          offenders.add('${f.path}:${i + 1}');
        }
      }
    }
    expect(offenders, isEmpty);
  });

  test('literal radii only in tokens.dart', () {
    final offenders = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart') || f.path.endsWith('tokens.dart')) continue;
      final src = f.readAsStringSync();
      if (RegExp(r'Radius\.circular\(\s*\d').hasMatch(src)) offenders.add(f.path);
    }
    expect(offenders, isEmpty);
  });

  test('file header sniffing', () {
    expect(sniffBytes([0xFF, 0xD8, 0xFF, 0xE0, 0, 0, 0, 0, 0, 0, 0, 0]), isTrue);
    expect(sniffBytes([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 0]), isTrue);
    expect(sniffBytes([0, 0, 0, 0x18, ...'ftypheic'.codeUnits]), isTrue);
    expect(sniffBytes('hello world!'.codeUnits), isFalse);
  });
}
