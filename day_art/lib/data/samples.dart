// The five bundled samples (guide §1.2). Years and media are illustrative
// (Set A footnote); collection stays 待核 until sourced.
//
// sample:02 was Hopper's 夜游者 (1942) until 2026-11-25. Its US copyright
// status is unclear, so the slot now holds Repin's 伏尔加河上的纤夫, taken
// from the public-domain masterpieces-500 set; [sampleNeedsSeed] rewrites
// the row in existing libraries.

import 'models.dart';

const _previewNote = '预览图取自原 App 安装包（指南 §1.2），仅作本地样本；正式题名、馆藏与授权待核。';

class SampleSeed {
  const SampleSeed(
    this.id,
    this.file,
    this.w,
    this.h,
    this.title,
    this.artist,
    this.year,
    this.tip,
    this.details, {
    this.collection = '待核',
    this.license = '待核',
    this.sourceInstitution,
    this.sourceNote = _previewNote,
  });
  final String id;
  final String file;
  final int w;
  final int h;
  final String title;
  final String artist;
  final String year;
  final String tip;
  final List<String> details;
  final String collection;
  final String license;
  final String? sourceInstitution;
  final String sourceNote;

  String get assetPath => 'bundle:assets/samples/$file';
}

const sampleSeeds = [
  SampleSeed(
    'sample:01',
    'monet.jpg',
    600,
    465,
    '印象·日出',
    '克劳德·莫奈',
    '1872',
    '看太阳和水面倒影，再找远处船只的轮廓。',
    ['太阳与水面上几笔橙色的倒影', '雾中船只与烟囱的灰蓝轮廓', '前景小船近乎剪影的深色'],
  ),
  SampleSeed(
    'sample:02',
    'haulers.jpg',
    600,
    278,
    '伏尔加河上的纤夫',
    '伊利亚·列宾',
    '1870–1873',
    '顺着纤夫的队伍看过去，谁抬起了头？',
    ['领头几人压低的身体与胸前的纤绳', '队伍中间抬头的年轻人', '身后被拖着走的货船'],
    collection: '俄罗斯国家博物馆',
    license: '公有领域',
    sourceInstitution: 'Wikimedia Commons',
    sourceNote: '预览图由维基共享资源的公有领域翻拍图（Google Art Project）缩小而成，四边各裁去 16 px 扫描边。',
  ),
  SampleSeed(
    'sample:03',
    'chess.jpg',
    600,
    455,
    '棋局',
    '索福尼斯巴·安圭索拉',
    '1555',
    '从棋盘抬眼，依次跟随人物的视线。',
    ['棋盘与桌毯的纹样', '三姐妹之间传递的目光', '右侧探身的年长侍女'],
  ),
  SampleSeed(
    'sample:04',
    'scream.jpg',
    484,
    600,
    '呐喊',
    '爱德华·蒙克',
    '1893',
    '比较桥栏的直线与天空的曲线。',
    ['桥栏笔直的透视线', '天空与峡湾的波状曲线', '远处两个直立的人影'],
  ),
  SampleSeed(
    'sample:05',
    'strawberries.jpg',
    600,
    429,
    '草莓静物（暂名）',
    '路易丝·穆瓦永',
    '年代待核',
    '找出最亮的一处高光，观察它如何表现果实的体积。',
    ['果实上最亮的一点高光', '篮筐编织的明暗交替', '桌沿的那条分界线'],
  ),
];

/// Sample pack metadata shown in the sidebar footer.
const samplePackLabel = '样本包 v0.1';

/// True when the library has no row for [s] yet, or the row still points at
/// an image this slot no longer bundles (sample:02 before 2026-11-25).
bool sampleNeedsSeed(Artwork? existing, SampleSeed s) =>
    existing == null || existing.read.path != s.assetPath;

Artwork sampleToArtwork(SampleSeed s, DateTime createdAt) {
  final asset = ArtAsset(
    variant: AssetVariant.read,
    path: s.assetPath,
    width: s.w,
    height: s.h,
    license: s.license,
  );
  return Artwork(
    id: s.id,
    sourceKind: SourceKind.bundledSample,
    sourceInstitution: s.sourceInstitution,
    title: s.title,
    artist: s.artist,
    year: s.year,
    medium: '布面油画',
    collection: s.collection,
    tip: s.tip,
    details: s.details,
    sourceNote: s.sourceNote,
    assets: {
      AssetVariant.read: asset,
      AssetVariant.thumb: ArtAsset(
        variant: AssetVariant.thumb,
        path: asset.path,
        width: s.w,
        height: s.h,
      ),
    },
    createdAt: createdAt,
  );
}
