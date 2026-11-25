// Domain models. Field names follow guide §7 plus the plan §10 additions
// (source_kind, import_batch_id, original_filename, author_kind).

enum SourceKind { bundledSample, officialPack, userImport }

extension SourceKindDb on SourceKind {
  String get db => switch (this) {
    SourceKind.bundledSample => 'bundled_sample',
    SourceKind.officialPack => 'official_pack',
    SourceKind.userImport => 'user_import',
  };
  static SourceKind parse(String s) => switch (s) {
    'official_pack' => SourceKind.officialPack,
    'user_import' => SourceKind.userImport,
    _ => SourceKind.bundledSample,
  };
}

/// Image variant per guide §6.
enum AssetVariant { thumb, read, hd, original }

class ArtAsset {
  const ArtAsset({
    required this.variant,
    required this.path,
    required this.width,
    required this.height,
    this.bytes,
    this.sha256,
    this.license,
  });

  final AssetVariant variant;

  /// `bundle:<asset key>` for images shipped in the app, otherwise a path
  /// relative to the app data directory. Never absolute (guide §7).
  final String path;
  final int width;
  final int height;
  final int? bytes;
  final String? sha256;
  final String? license;

  bool get isBundled => path.startsWith('bundle:');
  double get aspect => height == 0 ? 1 : width / height;
}

class Artwork {
  const Artwork({
    required this.id,
    required this.sourceKind,
    required this.title,
    this.titleEn,
    this.artist,
    this.year,
    this.medium,
    this.collection,
    this.sourceInstitution,
    this.tags = const [],
    this.tip,
    this.tipStatus = 'draft',
    this.details = const [],
    this.summary,
    this.sourceNote,
    this.originalFilename,
    this.importBatchId,
    required this.assets,
    required this.createdAt,
  });

  /// Stable ID: `sample:01`, `cma:12345`, `user:<sha256 first 16>` ...
  final String id;
  final SourceKind sourceKind;
  final String title;
  final String? titleEn;
  final String? artist;
  final String? year;
  final String? medium;
  final String? collection;

  /// Where the image comes from (content packs): a museum or Wikimedia Commons.
  final String? sourceInstitution;

  /// Free tags plus pack categories as `<facet>:<key>` (categories.dart).
  final List<String> tags;

  /// Viewing tip (观画提示) and its editorial status.
  final String? tip;
  final String tipStatus;

  /// Three "details worth noticing".
  final List<String> details;
  final String? summary;
  final String? sourceNote;
  final String? originalFilename;
  final String? importBatchId;
  final Map<AssetVariant, ArtAsset> assets;
  final DateTime createdAt;

  ArtAsset get thumb => assets[AssetVariant.thumb] ?? read;
  ArtAsset get read =>
      assets[AssetVariant.read] ??
      assets[AssetVariant.original] ??
      assets.values.first;
  double get aspect => read.aspect;
  bool get isUserImport => sourceKind == SourceKind.userImport;

  Artwork copyWith({String? title, String? artist, String? year}) => Artwork(
    id: id,
    sourceKind: sourceKind,
    title: title ?? this.title,
    titleEn: titleEn,
    artist: artist ?? this.artist,
    year: year ?? this.year,
    medium: medium,
    collection: collection,
    sourceInstitution: sourceInstitution,
    tags: tags,
    tip: tip,
    tipStatus: tipStatus,
    details: details,
    summary: summary,
    sourceNote: sourceNote,
    originalFilename: originalFilename,
    importBatchId: importBatchId,
    assets: assets,
    createdAt: createdAt,
  );
}

class Note {
  const Note({
    required this.id,
    required this.artworkId,
    required this.body,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String artworkId;
  final String body;
  final DateTime createdAt;
  final DateTime updatedAt;
}

class ImportBatch {
  const ImportBatch({
    required this.id,
    required this.createdAt,
    required this.sourceType,
    required this.imported,
    required this.duplicates,
    required this.tooSmall,
    required this.failed,
  });

  final String id;
  final DateTime createdAt;

  /// `folder` | `files` | `photos`
  final String sourceType;
  final int imported;
  final int duplicates;
  final int tooSmall;
  final int failed;
}

/// Local calendar date as `YYYY-MM-DD` (plan §6.1: device time zone).
String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime parseDayKey(String k) {
  final p = k.substring(0, 10).split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}

/// How often the daily artwork changes (intro plan §3, D4).
enum RotationUnit { hour, day }

/// Rotation slot key (intro plan §3.2): `YYYY-MM-DD` for day rotation,
/// `YYYY-MM-DDTHH` (24 h, two digits) for hour rotation. String order is
/// time order: `2026-11-13` < `2026-11-13T00` < `2026-11-13T03` < `2026-11-14`.
String slotKey(DateTime start, RotationUnit unit) => switch (unit) {
      RotationUnit.day => dayKey(start),
      RotationUnit.hour => '${dayKey(start)}T${start.hour.toString().padLeft(2, '0')}',
    };

/// Start time of a slot key in either format (a day key starts at 0:00).
DateTime parseSlotKey(String k) {
  final d = parseDayKey(k);
  return isHourSlotKey(k) ? DateTime(d.year, d.month, d.day, int.parse(k.substring(11, 13))) : d;
}

bool isHourSlotKey(String k) => k.length == 13 && k[10] == 'T';

/// The `YYYY-MM-DD` part of a slot key.
String slotDayKey(String k) => k.substring(0, 10);

const _weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

/// 11月12日 周四
String formatDayLabel(DateTime d) =>
    '${d.month}月${d.day}日 ${_weekdays[d.weekday - 1]}';

/// 15:00
String formatClock(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// 11月13日 15:00
String formatSlotTime(DateTime d) => '${d.month}月${d.day}日 ${formatClock(d)}';

/// 11月11日–13日, or 10月30日–11月2日 across months.
String formatDayRange(DateTime a, DateTime b) => a.month == b.month && a.year == b.year
    ? '${a.month}月${a.day}日–${b.day}日'
    : '${a.month}月${a.day}日–${b.month}月${b.day}日';

String formatTimestamp(DateTime d) =>
    '${dayKey(d)} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
