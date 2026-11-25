import 'package:day_art/data/import_name.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('artist《title》 splits into artist and title', () {
    final f = parseImportName('乔瓦尼·贝利尼《圣母子与圣凯瑟琳及圣玛达莱娜》');
    expect(f.title, '圣母子与圣凯瑟琳及圣玛达莱娜');
    expect(f.artist, '乔瓦尼·贝利尼');
    expect(f.year, isNull);
  });

  test('a trailing year becomes the year', () {
    final f = parseImportName('伦勃朗《自画像》（1660）');
    expect(f.title, '自画像');
    expect(f.artist, '伦勃朗');
    expect(f.year, '1660');
    expect(parseImportName('埃德加·德加《舞蹈课》(1874)').year, '1874');
  });

  test('other names stay the title', () {
    for (final n in ['IMG_0042', '《无题》', '呐喊', '莫奈《睡莲》备份']) {
      final f = parseImportName(n);
      expect(f.title, n);
      expect(f.artist, isNull);
    }
  });
}
