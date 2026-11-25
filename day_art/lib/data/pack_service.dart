// Content packs (guide §7 资源包, decided 2026-11-20): a catalog.json lists
// packs; each pack has one collection.json (works, categories, SHA-256 of
// every image) and variants as plain tar files — 标准版 (thumb + read) and
// 高清原图 (original). Published as GitHub Release assets.
//
// Install:
// 1. Read collection.json (downloaded and checked against the catalog, or
//    the first entry of a local tar).
// 2. Match works already in the library by ID, else by the original's
//    SHA-256 (a folder import of the same files), and update their facts and
//    categories in place: favorites, notes and history keep their IDs. User
//    edits survive: an imported work only takes the pack title while its
//    title is still the file name, and artist / year only where empty.
// 3. Only when files are missing: download the tar (resumable, Range), check
//    its size and SHA-256, check free space, extract just the needed entries
//    into packs/.staging verifying each file's SHA-256, then move them into
//    packs/<pack>/<work>/ and write the rows. A failure leaves the library as
//    it was (a half download is kept for the next try).
//
// Tar entries are trusted only when their path is one collection.json names
// (ASCII, relative, no `..`) and their hash matches.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../platform/mac_window.dart';
import 'app_state.dart';
import 'categories.dart';
import 'import_name.dart';
import 'models.dart';

/// Where catalog.json and the pack files are published: the newest GitHub
/// Release of the packs repository. `prefs[packCatalogUrlKey]` overrides it
/// (tests, a local server).
const defaultCatalogUrl = 'https://github.com/M1688-cpu/giornata/releases/latest/download/catalog.json';
const packCatalogUrlKey = 'packCatalogUrl';

// ---- catalog and collection ------------------------------------------------

class PackFile {
  const PackFile(this.file, this.bytes, this.sha256);
  final String file;
  final int bytes;
  final String sha256;

  static PackFile fromJson(Map<String, Object?> m) =>
      PackFile(m['file']! as String, (m['bytes']! as num).toInt(), m['sha256']! as String);
}

class PackVariant extends PackFile {
  const PackVariant(super.file, super.bytes, super.sha256, {required this.kind, required this.title, this.note});

  /// `standard` (thumb + read) or `hd` (original).
  final String kind;
  final String title;
  final String? note;
  bool get isHd => kind == 'hd';

  /// Image variants this tar carries.
  List<AssetVariant> get variants => isHd ? const [AssetVariant.original] : const [AssetVariant.thumb, AssetVariant.read];

  static PackVariant fromJson(Map<String, Object?> m) => PackVariant(
    m['file']! as String,
    (m['bytes']! as num).toInt(),
    m['sha256']! as String,
    kind: m['kind']! as String,
    title: m['title']! as String,
    note: m['note'] as String?,
  );
}

class PackInfo {
  const PackInfo({required this.id, required this.title, required this.version, required this.artworks, required this.collection, required this.variants});
  final String id;
  final String title;
  final int version;
  final int artworks;
  final PackFile collection;
  final List<PackVariant> variants;

  PackVariant? variant(String kind) => variants.where((v) => v.kind == kind).firstOrNull;

  static PackInfo fromJson(Map<String, Object?> m) => PackInfo(
    id: m['id']! as String,
    title: m['title']! as String,
    version: (m['version']! as num).toInt(),
    artworks: (m['artworks']! as num).toInt(),
    collection: PackFile.fromJson((m['collection']! as Map).cast()),
    variants: [for (final v in m['variants']! as List) PackVariant.fromJson((v as Map).cast())],
  );
}

class PackCatalog {
  const PackCatalog(this.url, this.packs);
  final Uri url;
  final List<PackInfo> packs;

  Uri resolve(String file) => url.resolve(file);

  static PackCatalog parse(Uri url, String body) {
    final m = (jsonDecode(body) as Map).cast<String, Object?>();
    if (m['format'] != 'giornata-catalog/1') throw const FormatException('不支持的目录格式');
    return PackCatalog(url, [for (final x in m['packs']! as List) PackInfo.fromJson((x as Map).cast())]);
  }
}

class PackImage {
  const PackImage(this.path, this.width, this.height, this.bytes, this.sha256);
  final String path;
  final int width;
  final int height;
  final int bytes;
  final String sha256;

  static PackImage fromJson(Map<String, Object?> m) {
    final path = m['path']! as String;
    if (!isSafeEntryPath(path)) throw FormatException('不安全的路径：$path');
    return PackImage(path, (m['width']! as num).toInt(), (m['height']! as num).toInt(), (m['bytes']! as num).toInt(), m['sha256']! as String);
  }
}

class PackArtwork {
  const PackArtwork({
    required this.id,
    required this.title,
    this.titleEn,
    this.artist,
    this.year,
    this.dateDisplay,
    this.collection,
    this.sourceInstitution,
    this.license,
    required this.categories,
    required this.files,
  });

  final String id;
  final String title;
  final String? titleEn;
  final String? artist;
  final int? year;
  final String? dateDisplay;
  final String? collection;
  final String? sourceInstitution;
  final String? license;
  final Map<String, List<String>> categories;
  final Map<AssetVariant, PackImage> files;

  List<String> get tags => categoryTags(categories);

  /// Folder of this work inside `packs/<pack>/`.
  String get folder => id.replaceAll(':', '_').replaceAll(RegExp(r'[^A-Za-z0-9_.-]'), '-');

  static PackArtwork fromJson(Map<String, Object?> m) {
    final files = (m['files']! as Map).cast<String, Object?>();
    return PackArtwork(
      id: m['id']! as String,
      title: m['title_zh']! as String,
      titleEn: m['title_en'] as String?,
      artist: m['artist_zh'] as String?,
      year: (m['year'] as num?)?.toInt(),
      dateDisplay: m['date_display'] as String? ?? (m['year'] as num?)?.toInt().toString(),
      collection: m['collection'] as String?,
      sourceInstitution: m['source_institution'] as String?,
      license: m['license'] as String?,
      categories: {
        for (final MapEntry(:key, :value) in ((m['categories'] as Map?) ?? const {}).cast<String, Object?>().entries)
          key: (value as List).cast<String>(),
      },
      files: {
        for (final v in AssetVariant.values)
          if (files[v.name] case final Map f) v: PackImage.fromJson(f.cast()),
      },
    );
  }
}

class PackCollection {
  const PackCollection({required this.pack, required this.title, required this.version, required this.artworks});
  final String pack;
  final String title;
  final int version;
  final List<PackArtwork> artworks;

  static PackCollection parse(String body) {
    final m = (jsonDecode(body) as Map).cast<String, Object?>();
    if (m['format'] != 'giornata-pack/1') throw const FormatException('不支持的作品包格式');
    final pack = m['pack']! as String;
    if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(pack)) throw FormatException('不安全的作品包名：$pack');
    return PackCollection(
      pack: pack,
      title: m['title']! as String,
      version: (m['version']! as num).toInt(),
      artworks: [for (final a in m['artworks']! as List) PackArtwork.fromJson((a as Map).cast())],
    );
  }
}

/// A tar entry path we accept: relative, ASCII letters / digits / `_.-/`,
/// no empty or dot segments.
bool isSafeEntryPath(String path) =>
    RegExp(r'^[A-Za-z0-9_.-]+(/[A-Za-z0-9_.-]+)*$').hasMatch(path) &&
    !path.split('/').any((s) => s == '.' || s == '..');

// ---- install job ------------------------------------------------------------

enum PackPhase { checking, downloading, verifying, extracting, installing, done, failed, cancelled }

class PackJob extends ChangeNotifier {
  PackJob(this.state);
  final AppState state;

  /// The job the settings page shows; survives leaving the page.
  static final current = ValueNotifier<PackJob?>(null);

  PackPhase phase = PackPhase.checking;
  String? message;
  int done = 0;
  int total = 0;

  /// Works whose facts were updated in place / newly added / given files.
  int updated = 0;
  int added = 0;
  int filled = 0;
  bool _cancel = false;
  HttpClient? _client;

  bool get busy => phase.index < PackPhase.done.index;
  bool get cancelling => _cancel && busy;

  void cancel() {
    _cancel = true;
    _client?.close(force: true);
    notifyListeners();
  }

  void _set(PackPhase ph, {int done = 0, int total = 0, String? message}) {
    phase = ph;
    this.done = done;
    this.total = total;
    this.message = message;
    notifyListeners();
  }

  String get catalogUrl => state.prefs.getString(packCatalogUrlKey) ?? defaultCatalogUrl;

  Directory get _packsDir => Directory(p.join(state.dataDir, 'packs'));

  /// Downloads [kind] of the first pack in the catalog, updating what is
  /// already in the library first.
  Future<void> installFromCatalog(String kind) => _guard(() async {
    _set(PackPhase.checking, message: '正在读取目录…');
    final url = Uri.parse(catalogUrl);
    final catalog = PackCatalog.parse(url, utf8.decode(await _getBytes(url, limit: 1 << 20)));
    if (catalog.packs.isEmpty) throw const FormatException('目录里没有作品包');
    final info = catalog.packs.first;
    final variant = info.variant(kind) ?? (throw FormatException('目录里没有 $kind'));
    final collBytes = await _getBytes(catalog.resolve(info.collection.file), limit: 64 << 20);
    if (sha256.convert(collBytes).toString() != info.collection.sha256) {
      throw const FormatException('作品清单校验失败');
    }
    final collection = PackCollection.parse(utf8.decode(collBytes));
    await _saveCollection(collection, collBytes);
    final need = await _prepare(collection, variant.variants);
    if (need.isEmpty) return _finish();
    final tar = await _download(catalog.resolve(variant.file), variant);
    await _extractAndInstall(collection, tar, variant.variants, need);
    if (await tar.exists()) await tar.delete();
    _finish();
  });

  /// Installs a pack tar picked in Finder (offline copy).
  Future<void> installFromFile(String path) => _guard(() async {
    _set(PackPhase.checking, message: '正在读取作品包…');
    final collBytes = await _isoReadCollection(path);
    if (collBytes == null) throw const FormatException('这个文件不是作品包（缺少 collection.json）');
    final collection = PackCollection.parse(utf8.decode(collBytes));
    await _saveCollection(collection, collBytes);
    final present = await _isoList(path);
    final variants = [
      for (final v in AssetVariant.values)
        if (collection.artworks.any((a) => present.contains(a.files[v]?.path))) v,
    ];
    final need = await _prepare(collection, variants);
    if (need.isNotEmpty) await _extractAndInstall(collection, File(path), variants, need);
    _finish();
  });

  Future<void> _guard(Future<void> Function() body) async {
    current.value = this;
    try {
      await body();
    } on Object catch (e) {
      if (_cancel) {
        _set(PackPhase.cancelled, message: '已取消。下载到一半的文件会保留，下次继续。');
      } else {
        _set(PackPhase.failed, message: e is FormatException ? e.message : '$e');
      }
    } finally {
      _client?.close(force: true);
      _client = null;
      await state.reload();
    }
  }

  // Isolate entry points: static, so the closures carry only their
  // arguments (never this job, its HttpClient or a ReceivePort).
  static Future<List<int>?> _isoReadCollection(String tar) =>
      Isolate.run(() => readTarEntry(tar, 'collection.json', limit: 64 << 20));
  static Future<Set<String>> _isoList(String tar) => Isolate.run(() => listTarEntries(tar));
  static Future<String> _isoSha(String path) => Isolate.run(() => _fileSha256(path));
  static Future<String?> _isoExtract(String tar, String dest, Map<String, String> wanted, SendPort progress) =>
      Isolate.run(() => extractTar(tar, dest, wanted, progress));

  void _finish() {
    final parts = [
      if (updated > 0) '更新资料 $updated 幅',
      if (added > 0) '新增 $added 幅',
      if (filled > 0) '补全图片 $filled 幅',
    ];
    _set(PackPhase.done, message: parts.isEmpty ? '已是最新。' : '${parts.join(' · ')}。');
  }

  Future<void> _saveCollection(PackCollection c, List<int> bytes) async {
    final dir = Directory(p.join(_packsDir.path, c.pack));
    await dir.create(recursive: true);
    await File(p.join(dir.path, 'collection.json')).writeAsBytes(bytes, flush: true);
  }

  /// Step 2: updates matched works in place; answers, per artwork that
  /// needs files, the variants to fetch (keyed by pack ID).
  Future<Map<String, List<AssetVariant>>> _prepare(PackCollection c, List<AssetVariant> variants) async {
    _set(PackPhase.checking, message: '正在比对画廊…', total: c.artworks.length);
    final need = <String, List<AssetVariant>>{};
    for (final (i, a) in c.artworks.indexed) {
      if (_cancel) throw StateError('cancelled');
      final sha = a.files[AssetVariant.original]?.sha256;
      final existing = await state.db.artworkRow(a.id) != null
          ? a.id
          : (sha == null ? null : await state.db.artworkIdForSha(sha));
      if (existing != null) {
        await _updateFacts(existing, a);
        updated++;
        final have = await state.db.variantsOf(existing);
        final missing = [for (final v in variants) if (!have.contains(v) && a.files[v] != null) v];
        if (missing.isNotEmpty) need[a.id] = missing;
      } else {
        final wanted = [for (final v in variants) if (a.files[v] != null) v];
        if (wanted.isNotEmpty) need[a.id] = wanted;
      }
      if (i % 25 == 0) _set(PackPhase.checking, message: '正在比对画廊…', done: i, total: c.artworks.length);
    }
    return need;
  }

  Future<void> _updateFacts(String id, PackArtwork a) async {
    final row = (await state.db.artworkRow(id))!;
    final kind = SourceKindDb.parse(row['source_kind']! as String);
    final title = row['title_zh'] as String?;
    final artist = row['artist'] as String?;
    final year = row['year_display'] as String?;
    final filename = row['original_filename'] as String?;
    // Keeps the user's own edits on imported works (guide §7: content
    // updates never overwrite user data).
    // "Untouched" = still what the importer derived from the file name.
    final base = filename == null ? null : p.basenameWithoutExtension(filename);
    final derived = base == null ? null : parseImportName(base);
    final untouchedTitle = kind != SourceKind.userImport ||
        (base != null && (title == base || title == derived!.title));
    final untouchedArtist = kind != SourceKind.userImport ||
        artist == null || artist.isEmpty || artist == derived?.artist;
    final untouchedYear = kind != SourceKind.userImport ||
        year == null || year.isEmpty || year == derived?.year;
    final keptTags = [
      for (final t in (jsonDecode(row['tags'] as String? ?? '[]') as List).cast<String>())
        if (!Facet.values.any((f) => f != Facet.artist && t.startsWith('${f.name}:'))) t,
    ];
    await state.db.updatePackFacts(id, {
      'source_kind': SourceKind.officialPack.db,
      'source_institution': a.sourceInstitution,
      'source_id': a.id,
      if (untouchedTitle) 'title_zh': a.title,
      'title_en': a.titleEn,
      if (untouchedArtist) 'artist': a.artist,
      if (untouchedYear) 'year_display': a.dateDisplay,
      'year_start': a.year,
      'collection': a.collection,
      'tags': jsonEncode([...keptTags, ...a.tags]),
    }, license: a.license);
  }

  Future<List<int>> _getBytes(Uri url, {required int limit}) async {
    final client = _client ??= HttpClient()..connectionTimeout = const Duration(seconds: 20);
    final req = await client.getUrl(url);
    final res = await req.close();
    if (res.statusCode != 200) throw HttpException('下载失败（HTTP ${res.statusCode}）', uri: url);
    final out = BytesBuilder(copy: false);
    await for (final chunk in res) {
      out.add(chunk);
      if (out.length > limit) throw const FormatException('文件过大');
    }
    return out.takeBytes();
  }

  /// Step 3a: resumable download into packs/.download, then size and hash.
  Future<File> _download(Uri url, PackVariant v) async {
    final dir = Directory(p.join(_packsDir.path, '.download'));
    await dir.create(recursive: true);
    final file = File(p.join(dir.path, v.file));
    var have = await file.exists() ? await file.length() : 0;
    if (have > v.bytes) {
      await file.delete();
      have = 0;
    }
    await _checkSpace(v.bytes - have, v);
    if (have < v.bytes) {
      final client = _client ??= HttpClient()..connectionTimeout = const Duration(seconds: 20);
      final req = await client.getUrl(url);
      if (have > 0) req.headers.set(HttpHeaders.rangeHeader, 'bytes=$have-');
      final res = await req.close();
      final IOSink sink;
      if (res.statusCode == 206) {
        sink = file.openWrite(mode: FileMode.append);
      } else if (res.statusCode == 200) {
        have = 0;
        sink = file.openWrite();
      } else {
        throw HttpException('下载失败（HTTP ${res.statusCode}）', uri: url);
      }
      var got = have;
      var lastTick = 0;
      _set(PackPhase.downloading, done: got, total: v.bytes);
      try {
        await for (final chunk in res) {
          if (_cancel) throw StateError('cancelled');
          sink.add(chunk);
          got += chunk.length;
          if (got - lastTick > (1 << 20)) {
            lastTick = got;
            _set(PackPhase.downloading, done: got, total: v.bytes);
          }
        }
      } finally {
        await sink.close();
      }
    }
    _set(PackPhase.verifying, message: '正在校验下载…');
    final len = await file.length();
    final digest = await _isoSha(file.path);
    if (len != v.bytes || digest != v.sha256) {
      await file.delete();
      throw const FormatException('下载的文件校验失败，已删除，请重试。');
    }
    return file;
  }

  Future<void> _checkSpace(int download, PackVariant v) async {
    final free = await MacWindow.freeSpace(state.dataDir);
    if (free == null) return;
    // Download plus the extracted copies, with 200 MB to spare.
    final want = download + v.bytes + (200 << 20);
    if (free < want) {
      throw FormatException('磁盘空间不足：需要约 ${_gb(want)}，可用 ${_gb(free)}。');
    }
  }

  static String _gb(int b) => '${(b / 1e9).toStringAsFixed(1)} GB';

  /// Step 3b: extract the needed entries with hash checks, then move each
  /// work's files into place and write its rows.
  Future<void> _extractAndInstall(
    PackCollection c,
    File tar,
    List<AssetVariant> variants,
    Map<String, List<AssetVariant>> need,
  ) async {
    final byId = {for (final a in c.artworks) a.id: a};
    final wanted = <String, String>{
      for (final MapEntry(:key, :value) in need.entries)
        for (final v in value) byId[key]!.files[v]!.path: byId[key]!.files[v]!.sha256,
    };
    final staging = Directory(p.join(_packsDir.path, '.staging'));
    if (await staging.exists()) await staging.delete(recursive: true);
    await staging.create(recursive: true);
    try {
      _set(PackPhase.extracting, total: wanted.length);
      final port = ReceivePort();
      final sub = port.listen((m) {
        if (m is int) _set(PackPhase.extracting, done: m, total: wanted.length);
      });
      final String? error;
      try {
        error = await _isoExtract(tar.path, staging.path, wanted, port.sendPort);
      } finally {
        await sub.cancel();
        port.close();
      }
      if (error != null) throw FormatException(error);
      if (_cancel) throw StateError('cancelled');

      _set(PackPhase.installing, total: need.length);
      var i = 0;
      for (final MapEntry(:key, :value) in need.entries) {
        if (_cancel) throw StateError('cancelled');
        await _installOne(c, byId[key]!, value, staging);
        _set(PackPhase.installing, done: ++i, total: need.length);
      }
    } finally {
      if (await staging.exists()) await staging.delete(recursive: true);
    }
  }

  Future<void> _installOne(PackCollection c, PackArtwork a, List<AssetVariant> variants, Directory staging) async {
    final sha = a.files[AssetVariant.original]?.sha256;
    final existing = await state.db.artworkRow(a.id) != null
        ? a.id
        : (sha == null ? null : await state.db.artworkIdForSha(sha));
    final folder = p.join('packs', c.pack, a.folder);
    final dest = Directory(p.join(state.dataDir, folder));
    await dest.create(recursive: true);

    final assets = <AssetVariant, ArtAsset>{};
    for (final v in variants) {
      final f = a.files[v]!;
      final name = '${v.name}${p.extension(f.path)}';
      await File(p.join(staging.path, f.path)).rename(p.join(dest.path, name));
      assets[v] = ArtAsset(
        variant: v,
        path: p.join(folder, name),
        width: f.width,
        height: f.height,
        bytes: f.bytes,
        sha256: f.sha256,
        license: a.license,
      );
    }

    if (existing != null) {
      for (final asset in assets.values) {
        await state.db.upsertAsset(existing, asset);
      }
      filled++;
      return;
    }

    // A new work from the HD pack alone: make its thumbnail and reading
    // image here, as the importer does.
    final o = assets[AssetVariant.original];
    if (!assets.containsKey(AssetVariant.read) && o != null) {
      final dims = await MacWindow.makeDerivatives(
        src: p.join(state.dataDir, o.path),
        thumb: p.join(dest.path, 'thumb.jpg'),
        read: p.join(dest.path, 'read.jpg'),
      );
      assets[AssetVariant.read] = ArtAsset(
        variant: AssetVariant.read,
        path: p.join(folder, 'read.jpg'),
        width: dims['readWidth']!,
        height: dims['readHeight']!,
        license: a.license,
      );
      assets[AssetVariant.thumb] = ArtAsset(
        variant: AssetVariant.thumb,
        path: p.join(folder, 'thumb.jpg'),
        width: dims['thumbWidth']!,
        height: dims['thumbHeight']!,
        license: a.license,
      );
    }
    await state.db.upsertArtwork(Artwork(
      id: a.id,
      sourceKind: SourceKind.officialPack,
      title: a.title,
      titleEn: a.titleEn,
      artist: a.artist,
      year: a.dateDisplay,
      collection: a.collection,
      sourceInstitution: a.sourceInstitution,
      tags: a.tags,
      importBatchId: 'pack:${c.pack}:${c.version}',
      assets: assets,
      createdAt: DateTime.now(),
    ));
    await state.db.updatePackFacts(a.id, {'source_id': a.id, 'year_start': a.year});
    added++;
  }
}

/// What the library holds of a pack, from its saved collection.json.
class PackStatus {
  const PackStatus({required this.title, required this.total, required this.present, required this.withOriginal});
  final String title;
  final int total;
  final int present;
  final int withOriginal;

  static Future<PackStatus?> load(AppState s, String pack) async {
    final f = File(p.join(s.dataDir, 'packs', pack, 'collection.json'));
    if (!await f.exists()) return null;
    final c = PackCollection.parse(await f.readAsString());
    final bySha = <String, Artwork>{
      for (final a in s.artworks)
        ?a.assets[AssetVariant.original]?.sha256: a,
    };
    var present = 0, original = 0;
    for (final pa in c.artworks) {
      final art = s.byId(pa.id) ?? bySha[pa.files[AssetVariant.original]?.sha256];
      if (art == null) continue;
      present++;
      if (art.assets.containsKey(AssetVariant.original)) original++;
    }
    return PackStatus(title: c.title, total: c.artworks.length, present: present, withOriginal: original);
  }
}

// ---- tar (POSIX ustar, regular files only) -----------------------------------

class _TarHeader {
  _TarHeader(this.name, this.size, this.type);
  final String name;
  final int size;
  final int type;
}

/// Parses one 512-byte header; null for an end-of-archive (zero) block.
_TarHeader? _parseHeader(Uint8List h) {
  if (h.every((b) => b == 0)) return null;
  String str(int o, int n) {
    final end = h.indexOf(0, o);
    return latin1.decode(h.sublist(o, end < 0 || end > o + n ? o + n : end));
  }

  var sum = 0;
  for (var i = 0; i < 512; i++) {
    sum += (i >= 148 && i < 156) ? 0x20 : h[i];
  }
  final stored = int.tryParse(str(148, 8).trim(), radix: 8);
  if (stored != sum) throw const FormatException('作品包已损坏（tar 头校验失败）');
  final size = int.tryParse(str(124, 12).trim(), radix: 8) ?? (throw const FormatException('作品包已损坏（大小字段）'));
  final prefix = str(345, 155);
  final name = str(0, 100);
  return _TarHeader(prefix.isEmpty ? name : '$prefix/$name', size, h[156]);
}

/// Walks a tar: calls [onEntry] for each regular file with a reader that
/// must consume exactly `size` bytes (or skip).
void _walkTar(String path, bool Function(_TarHeader h, RandomAccessFile f) onEntry) {
  final f = File(path).openSync();
  try {
    final length = f.lengthSync();
    while (f.positionSync() + 512 <= length) {
      final h = _parseHeader(f.readSync(512));
      if (h == null) break;
      final start = f.positionSync();
      final padded = (h.size + 511) & ~511;
      final regular = h.type == 0 || h.type == 0x30; // '\0' or '0'
      if (regular && !onEntry(h, f)) return;
      f.setPositionSync(start + padded);
    }
  } finally {
    f.closeSync();
  }
}

@visibleForTesting
List<int>? readTarEntry(String tar, String name, {required int limit}) {
  List<int>? out;
  _walkTar(tar, (h, f) {
    if (h.name != name) return true;
    if (h.size > limit) throw const FormatException('文件过大');
    out = f.readSync(h.size);
    return false;
  });
  return out;
}

@visibleForTesting
Set<String> listTarEntries(String tar) {
  final out = <String>{};
  _walkTar(tar, (h, f) {
    out.add(h.name);
    return true;
  });
  return out;
}

/// Extracts the entries named in [wanted] (path → SHA-256) under [dest],
/// checking each hash; sends the running count to [progress]. Answers an
/// error message, or null when every wanted entry was found and matched.
@visibleForTesting
String? extractTar(String tar, String dest, Map<String, String> wanted, SendPort? progress) {
  final seen = <String>{};
  String? error;
  _walkTar(tar, (h, f) {
    final expected = wanted[h.name];
    if (expected == null || !isSafeEntryPath(h.name) || seen.contains(h.name)) return true;
    final out = File(p.join(dest, h.name));
    out.parent.createSync(recursive: true);
    final sink = out.openSync(mode: FileMode.write);
    final hasher = _Sha256Sink();
    try {
      var left = h.size;
      while (left > 0) {
        final chunk = f.readSync(left < (1 << 20) ? left : (1 << 20));
        if (chunk.isEmpty) throw const FormatException('作品包不完整');
        sink.writeFromSync(chunk);
        hasher.add(chunk);
        left -= chunk.length;
      }
    } finally {
      sink.closeSync();
    }
    if (hasher.close() != expected) {
      error = '图片校验失败：${h.name}';
      return false;
    }
    seen.add(h.name);
    progress?.send(seen.length);
    return true;
  });
  if (error != null) return error;
  final missing = wanted.keys.where((k) => !seen.contains(k)).toList();
  if (missing.isNotEmpty) return '作品包缺少 ${missing.length} 个文件（如 ${missing.first}）';
  return null;
}

class _Sha256Sink {
  final _out = _DigestSink();
  late final ByteConversionSink _in = sha256.startChunkedConversion(_out);
  void add(List<int> b) => _in.add(b);
  String close() {
    _in.close();
    return _out.value.toString();
  }
}

class _DigestSink implements Sink<Digest> {
  late Digest value;
  @override
  void add(Digest data) => value = data;
  @override
  void close() {}
}

Future<String> _fileSha256(String path) async => (await sha256.bind(File(path).openRead()).first).toString();
