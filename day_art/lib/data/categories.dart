// Gallery facets (画家 / 流派 / 题材 / 构图) and their vocabulary.
//
// Content packs (pack_service.dart) store categories in artworks.tags as
// `<facet>:<key>`, e.g. `movement:baroque`, `composition:diagonal`. The keys
// and their display order match masterpieces-500/tools/10_pack.py; a key the
// app does not know is shown as it is. 画家 comes from artworks.artist.
//
// Movement and genre come from Wikidata (P135 / P136, grouped); composition
// was labelled by eye (KU-PCP's nine classes) and is an editorial draft
// (guide §5: labels not in the source data are marked as editorial).

import 'models.dart';

enum Facet { artist, movement, genre, composition }

extension FacetInfo on Facet {
  String get label => switch (this) {
    Facet.artist => '画家',
    Facet.movement => '流派',
    Facet.genre => '题材',
    Facet.composition => '构图',
  };

  /// Display name and order of each key; null for 画家 (free text).
  List<(String, String)>? get vocabulary => switch (this) {
    Facet.artist => null,
    Facet.movement => movementVocabulary,
    Facet.genre => genreVocabulary,
    Facet.composition => compositionVocabulary,
  };

  String nameOf(String key) {
    for (final (k, zh) in vocabulary ?? const <(String, String)>[]) {
      if (k == key) return zh;
    }
    return key;
  }
}

const movementVocabulary = [
  ('gothic', '哥特与早期文艺复兴'),
  ('northern', '北方文艺复兴'),
  ('renaissance', '文艺复兴盛期'),
  ('venetian', '威尼斯画派'),
  ('mannerism', '风格主义'),
  ('baroque', '巴洛克'),
  ('dutch', '荷兰黄金时代'),
  ('rococo', '洛可可'),
  ('neoclassicism', '新古典主义'),
  ('romanticism', '浪漫主义'),
  ('academic', '学院派'),
  ('realism', '现实主义'),
  ('symbolism', '象征主义与前拉斐尔派'),
  ('impressionism', '印象派'),
  ('postimpressionism', '后印象派'),
  ('modern', '表现主义与现代'),
  ('ukiyoe', '浮世绘'),
];

const genreVocabulary = [
  ('religious', '宗教'),
  ('mythology', '神话'),
  ('history', '历史'),
  ('portrait', '肖像'),
  ('genre', '风俗'),
  ('landscape', '风景'),
  ('stilllife', '静物'),
  ('nude', '裸体'),
  ('allegory', '寓意'),
  ('animal', '动物'),
];

const compositionVocabulary = [
  ('center', '中心'),
  ('thirds', '三分法'),
  ('symmetric', '对称'),
  ('diagonal', '对角线'),
  ('triangle', '三角形'),
  ('horizontal', '水平'),
  ('vertical', '垂直'),
  ('curved', '曲线'),
  ('pattern', '重复图案'),
];

/// The values [a] has for [f]: category keys, or the artist name.
List<String> facetValues(Artwork a, Facet f) {
  if (f == Facet.artist) {
    final name = a.artist?.trim();
    return name == null || name.isEmpty ? const [] : [name];
  }
  final prefix = '${f.name}:';
  return [
    for (final t in a.tags)
      if (t.startsWith(prefix)) t.substring(prefix.length),
  ];
}

/// Tags for a pack artwork's categories, in facet order.
List<String> categoryTags(Map<String, List<String>> categories) => [
  for (final f in Facet.values)
    if (f != Facet.artist)
      for (final k in categories[f.name] ?? const <String>[]) '${f.name}:$k',
];

/// Facet values over [list] with their counts: vocabulary order for the
/// category facets, most works first (then name) for 画家.
List<(String key, int count)> facetCounts(Iterable<Artwork> list, Facet f) {
  final counts = <String, int>{};
  for (final a in list) {
    for (final v in facetValues(a, f)) {
      counts[v] = (counts[v] ?? 0) + 1;
    }
  }
  final vocab = f.vocabulary;
  final keys = counts.keys.toList();
  if (vocab == null) {
    keys.sort((a, b) {
      final c = counts[b]!.compareTo(counts[a]!);
      return c != 0 ? c : a.compareTo(b);
    });
  } else {
    int rank(String k) {
      final i = vocab.indexWhere((e) => e.$1 == k);
      return i < 0 ? vocab.length : i;
    }

    keys.sort((a, b) {
      final c = rank(a).compareTo(rank(b));
      return c != 0 ? c : a.compareTo(b);
    });
  }
  return [for (final k in keys) (k, counts[k]!)];
}
