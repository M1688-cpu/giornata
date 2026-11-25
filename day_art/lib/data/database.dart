// SQLite storage (guide §7). Content tables (artworks, assets, texts) are
// kept apart from user tables (favorites, notes, daily_assignments,
// reading_history) so a content update never touches user data.

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'focus.dart';
import 'import_name.dart';
import 'models.dart';

class DayArtDatabase {
  DayArtDatabase._(this.db);

  /// Widget tests wrap a stand-in [Database].
  @visibleForTesting
  DayArtDatabase.wrap(this.db);

  final Database db;

  /// 2: artwork_focus (intro plan §1.2, §10).
  /// 3: imported titles `艺术家《作品名》` split into artist / title / year.
  static const _version = 3;

  /// Subject data per artwork (intro plan §10). Derived content: rebuilt
  /// from the image when missing; `manual` rows are user data.
  static const _focusTable = '''
    CREATE TABLE artwork_focus (
      artwork_id TEXT PRIMARY KEY REFERENCES artworks(id) ON DELETE CASCADE,
      version INTEGER NOT NULL,
      source TEXT NOT NULL,
      saliency BLOB NOT NULL,
      luminance BLOB NOT NULL,
      busyness BLOB NOT NULL,
      rgb BLOB NOT NULL,
      faces TEXT NOT NULL DEFAULT '[]',
      computed_at INTEGER NOT NULL
    )''';

  static Future<DayArtDatabase> open(String dataDir) async {
    final db = await openDatabase(
      p.join(dataDir, 'day_art.sqlite'),
      version: _version,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onUpgrade: (db, from, to) async {
        if (from < 2) await db.execute(_focusTable);
        if (from < 3) await splitImportNames(db);
      },
      onCreate: (db, _) async {
        final b = db.batch();
        b.execute('''
          CREATE TABLE artworks (
            id TEXT PRIMARY KEY,
            source_kind TEXT NOT NULL,
            source_institution TEXT,
            source_id TEXT,
            title_zh TEXT NOT NULL,
            title_en TEXT,
            artist TEXT,
            year_display TEXT,
            year_start INTEGER,
            year_end INTEGER,
            medium TEXT,
            dimensions TEXT,
            collection TEXT,
            tags TEXT NOT NULL DEFAULT '[]',
            import_batch_id TEXT,
            original_filename TEXT,
            created_at INTEGER NOT NULL
          )''');
        b.execute('''
          CREATE TABLE assets (
            artwork_id TEXT NOT NULL REFERENCES artworks(id) ON DELETE CASCADE,
            variant TEXT NOT NULL,
            rel_path TEXT NOT NULL,
            original_url TEXT,
            width INTEGER NOT NULL,
            height INTEGER NOT NULL,
            bytes INTEGER,
            sha256 TEXT,
            license TEXT,
            PRIMARY KEY (artwork_id, variant)
          )''');
        b.execute('CREATE INDEX assets_sha ON assets(sha256)');
        b.execute('''
          CREATE TABLE texts (
            artwork_id TEXT NOT NULL REFERENCES artworks(id) ON DELETE CASCADE,
            lang TEXT NOT NULL,
            kind TEXT NOT NULL,
            body TEXT NOT NULL,
            source_url TEXT,
            license TEXT,
            attribution TEXT,
            status TEXT NOT NULL DEFAULT 'draft',
            author_kind TEXT NOT NULL DEFAULT 'editor',
            revision INTEGER NOT NULL DEFAULT 1,
            PRIMARY KEY (artwork_id, lang, kind)
          )''');
        b.execute('''
          CREATE TABLE favorites (
            artwork_id TEXT PRIMARY KEY,
            created_at INTEGER NOT NULL
          )''');
        b.execute('''
          CREATE TABLE notes (
            id TEXT PRIMARY KEY,
            artwork_id TEXT NOT NULL,
            body TEXT NOT NULL,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL
          )''');
        // `date` holds a rotation slot key: `YYYY-MM-DD`, or `YYYY-MM-DDTHH`
        // with hour rotation (intro plan §3.2). Rows are never rewritten.
        b.execute('''
          CREATE TABLE daily_assignments (
            date TEXT PRIMARY KEY,
            artwork_id TEXT NOT NULL,
            rule_version INTEGER NOT NULL
          )''');
        b.execute('''
          CREATE TABLE reading_history (
            artwork_id TEXT PRIMARY KEY,
            last_read_at INTEGER NOT NULL
          )''');
        b.execute('''
          CREATE TABLE import_batches (
            id TEXT PRIMARY KEY,
            created_at INTEGER NOT NULL,
            source_type TEXT NOT NULL,
            imported INTEGER NOT NULL,
            duplicates INTEGER NOT NULL,
            too_small INTEGER NOT NULL,
            failed INTEGER NOT NULL
          )''');
        b.execute(_focusTable);
        await b.commit(noResult: true);
      },
    );
    return DayArtDatabase._(db);
  }

  // ---- content ----------------------------------------------------------

  Future<void> upsertArtwork(Artwork a, {String authorKind = 'editor'}) async {
    await db.transaction((tx) async {
      await tx.insert('artworks', {
        'id': a.id,
        'source_kind': a.sourceKind.db,
        'source_institution': a.sourceInstitution,
        'title_zh': a.title,
        'title_en': a.titleEn,
        'artist': a.artist,
        'year_display': a.year,
        'medium': a.medium,
        'collection': a.collection,
        'tags': jsonEncode(a.tags),
        'import_batch_id': a.importBatchId,
        'original_filename': a.originalFilename,
        'created_at': a.createdAt.millisecondsSinceEpoch,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      for (final asset in a.assets.values) {
        await tx.insert('assets', {
          'artwork_id': a.id,
          'variant': asset.variant.name,
          'rel_path': asset.path,
          'width': asset.width,
          'height': asset.height,
          'bytes': asset.bytes,
          'sha256': asset.sha256,
          'license': asset.license,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      Future<void> text(String kind, String? body) async {
        if (body == null) return;
        await tx.insert('texts', {
          'artwork_id': a.id,
          'lang': 'zh',
          'kind': kind,
          'body': body,
          'status': a.tipStatus,
          'author_kind': authorKind,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }

      await text('tip', a.tip);
      await text('details', a.details.isEmpty ? null : jsonEncode(a.details));
      await text('summary', a.summary);
      await text('source_note', a.sourceNote);
    });
  }

  /// Splits `艺术家《作品名》` titles of imported works whose title is
  /// still the bare file name and whose artist is empty (user edits kept).
  @visibleForTesting
  static Future<int> splitImportNames(DatabaseExecutor db) async {
    final rows = await db.query(
      'artworks',
      columns: ['id', 'title_zh', 'artist', 'year_display', 'original_filename'],
      where: "source_kind = 'user_import' AND (artist IS NULL OR artist = '')",
    );
    var n = 0;
    for (final r in rows) {
      final filename = r['original_filename'] as String?;
      if (filename == null) continue;
      final base = p.basenameWithoutExtension(filename);
      if (r['title_zh'] != base) continue;
      final f = parseImportName(base);
      if (f.artist == null) continue;
      final year = r['year_display'] as String?;
      await db.update(
        'artworks',
        {
          'title_zh': f.title,
          'artist': f.artist,
          if ((year == null || year.isEmpty) && f.year != null) 'year_display': f.year,
        },
        where: 'id = ?',
        whereArgs: [r['id']],
      );
      n++;
    }
    return n;
  }

  Future<void> updateArtworkFacts(
    String id, {
    String? title,
    String? artist,
    String? year,
  }) => db.update(
    'artworks',
    {'title_zh': ?title, 'artist': ?artist, 'year_display': ?year},
    where: 'id = ?',
    whereArgs: [id],
  );

  Future<List<Artwork>> loadArtworks() async {
    final rows = await db.query('artworks', orderBy: 'created_at, id');
    final assetRows = await db.query('assets');
    final textRows = await db.query('texts', where: "lang = 'zh'");

    final assets = <String, Map<AssetVariant, ArtAsset>>{};
    for (final r in assetRows) {
      final v = AssetVariant.values.byName(r['variant'] as String);
      (assets[r['artwork_id'] as String] ??= {})[v] = ArtAsset(
        variant: v,
        path: r['rel_path'] as String,
        width: r['width'] as int,
        height: r['height'] as int,
        bytes: r['bytes'] as int?,
        sha256: r['sha256'] as String?,
        license: r['license'] as String?,
      );
    }
    final texts = <String, Map<String, Map<String, Object?>>>{};
    for (final r in textRows) {
      (texts[r['artwork_id'] as String] ??= {})[r['kind'] as String] = r;
    }

    return [
      for (final r in rows)
        if (assets[r['id']] case final a? when a.isNotEmpty)
          _artworkFromRow(r, a, texts[r['id']] ?? const {}),
    ];
  }

  Artwork _artworkFromRow(
    Map<String, Object?> r,
    Map<AssetVariant, ArtAsset> assets,
    Map<String, Map<String, Object?>> texts,
  ) {
    String? body(String kind) => texts[kind]?['body'] as String?;
    final details = body('details');
    return Artwork(
      id: r['id'] as String,
      sourceKind: SourceKindDb.parse(r['source_kind'] as String),
      title: r['title_zh'] as String,
      titleEn: r['title_en'] as String?,
      artist: r['artist'] as String?,
      year: r['year_display'] as String?,
      medium: r['medium'] as String?,
      collection: r['collection'] as String?,
      sourceInstitution: r['source_institution'] as String?,
      tags: (jsonDecode(r['tags'] as String) as List).cast<String>(),
      tip: body('tip'),
      tipStatus: (texts['tip']?['status'] as String?) ?? 'draft',
      details: details == null
          ? const []
          : (jsonDecode(details) as List).cast<String>(),
      summary: body('summary'),
      sourceNote: body('source_note'),
      originalFilename: r['original_filename'] as String?,
      importBatchId: r['import_batch_id'] as String?,
      assets: assets,
      createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at'] as int),
    );
  }

  /// Removes an artwork with its assets, texts and user data.
  Future<void> deleteArtwork(String id) => db.transaction((tx) async {
    for (final t in ['favorites', 'reading_history']) {
      await tx.delete(t, where: 'artwork_id = ?', whereArgs: [id]);
    }
    await tx.delete('notes', where: 'artwork_id = ?', whereArgs: [id]);
    await tx.delete(
      'daily_assignments',
      where: 'artwork_id = ?',
      whereArgs: [id],
    );
    await tx.delete('artworks', where: 'id = ?', whereArgs: [id]); // cascades
  });

  // ---- content packs (pack_service.dart) --------------------------------

  /// The artwork that owns an asset with this SHA-256 (any variant).
  Future<String?> artworkIdForSha(String sha) async {
    final r = await db.query(
      'assets',
      columns: ['artwork_id'],
      where: 'sha256 = ?',
      whereArgs: [sha],
      limit: 1,
    );
    return r.isEmpty ? null : r.first['artwork_id'] as String;
  }

  /// Row facts the pack update decides on: kind, title, artist, edits.
  Future<Map<String, Object?>?> artworkRow(String id) async {
    final r = await db.query(
      'artworks',
      columns: ['source_kind', 'title_zh', 'artist', 'year_display', 'original_filename', 'tags'],
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return r.isEmpty ? null : r.first;
  }

  /// Variants already stored for an artwork.
  Future<Set<AssetVariant>> variantsOf(String id) async => {
    for (final r in await db.query(
      'assets',
      columns: ['variant'],
      where: 'artwork_id = ?',
      whereArgs: [id],
    ))
      AssetVariant.values.byName(r['variant'] as String),
  };

  /// Updates an artwork's content columns in place (UPDATE, never REPLACE:
  /// a replace would cascade-delete its assets and subject data). Image
  /// licences are filled where still empty.
  Future<void> updatePackFacts(
    String id,
    Map<String, Object?> columns, {
    String? license,
  }) => db.transaction((tx) async {
    await tx.update('artworks', columns, where: 'id = ?', whereArgs: [id]);
    if (license != null) {
      await tx.update(
        'assets',
        {'license': license},
        where: 'artwork_id = ? AND license IS NULL',
        whereArgs: [id],
      );
    }
  });

  Future<void> upsertAsset(String artworkId, ArtAsset a) => db.insert('assets', {
    'artwork_id': artworkId,
    'variant': a.variant.name,
    'rel_path': a.path,
    'width': a.width,
    'height': a.height,
    'bytes': a.bytes,
    'sha256': a.sha256,
    'license': a.license,
  }, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<bool> hasSha(String sha) async {
    final r = await db.query(
      'assets',
      columns: ['artwork_id'],
      where: 'sha256 = ?',
      whereArgs: [sha],
      limit: 1,
    );
    return r.isNotEmpty;
  }

  Future<void> insertImportBatch(ImportBatch b) => db.insert('import_batches', {
    'id': b.id,
    'created_at': b.createdAt.millisecondsSinceEpoch,
    'source_type': b.sourceType,
    'imported': b.imported,
    'duplicates': b.duplicates,
    'too_small': b.tooSmall,
    'failed': b.failed,
  }, conflictAlgorithm: ConflictAlgorithm.replace); // re-runs update the counts

  // ---- subject data (intro plan §1.2) -----------------------------------

  Future<void> upsertFocus(String artworkId, FocusData f) =>
      db.insert('artwork_focus', {
        'artwork_id': artworkId,
        'version': f.version,
        'source': f.source,
        'saliency': f.saliency,
        'luminance': f.luminance,
        'busyness': f.busyness,
        'rgb': f.rgb,
        'faces': f.facesJson(),
        'computed_at': DateTime.now().millisecondsSinceEpoch,
      }, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<FocusData?> loadFocus(String artworkId) async {
    final rows = await db.query(
      'artwork_focus',
      where: 'artwork_id = ?',
      whereArgs: [artworkId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final r = rows.first;
    return FocusData(
      saliency: r['saliency'] as Uint8List,
      luminance: r['luminance'] as Uint8List,
      busyness: r['busyness'] as Uint8List,
      rgb: r['rgb'] as Uint8List,
      faces: FocusData.parseFaces(r['faces'] as String),
      source: r['source'] as String,
      version: r['version'] as int,
    );
  }

  Future<Set<String>> focusIds() async => {
    for (final r in await db.query('artwork_focus', columns: ['artwork_id']))
      r['artwork_id'] as String,
  };

  // ---- user data --------------------------------------------------------

  Future<Map<String, DateTime>> loadFavorites() async {
    final rows = await db.query('favorites');
    return {
      for (final r in rows)
        r['artwork_id'] as String: DateTime.fromMillisecondsSinceEpoch(
          r['created_at'] as int,
        ),
    };
  }

  Future<void> setFavorite(String id, bool on) async {
    if (on) {
      await db.insert('favorites', {
        'artwork_id': id,
        'created_at': DateTime.now().millisecondsSinceEpoch,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    } else {
      await db.delete('favorites', where: 'artwork_id = ?', whereArgs: [id]);
    }
  }

  Future<List<Note>> loadNotes() async {
    final rows = await db.query('notes', orderBy: 'updated_at DESC');
    return [
      for (final r in rows)
        Note(
          id: r['id'] as String,
          artworkId: r['artwork_id'] as String,
          body: r['body'] as String,
          createdAt: DateTime.fromMillisecondsSinceEpoch(
            r['created_at'] as int,
          ),
          updatedAt: DateTime.fromMillisecondsSinceEpoch(
            r['updated_at'] as int,
          ),
        ),
    ];
  }

  Future<void> upsertNote(Note n) => db.insert('notes', {
    'id': n.id,
    'artwork_id': n.artworkId,
    'body': n.body,
    'created_at': n.createdAt.millisecondsSinceEpoch,
    'updated_at': n.updatedAt.millisecondsSinceEpoch,
  }, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> deleteNote(String id) =>
      db.delete('notes', where: 'id = ?', whereArgs: [id]);

  Future<Map<String, String>> loadAssignments() async {
    final rows = await db.query('daily_assignments');
    return {
      for (final r in rows) r['date'] as String: r['artwork_id'] as String,
    };
  }

  Future<void> insertAssignment(
    String date,
    String artworkId,
    int ruleVersion,
  ) => db.insert('daily_assignments', {
    'date': date,
    'artwork_id': artworkId,
    'rule_version': ruleVersion,
  }, conflictAlgorithm: ConflictAlgorithm.ignore);

  Future<Map<String, DateTime>> loadHistory() async {
    final rows = await db.query('reading_history');
    return {
      for (final r in rows)
        r['artwork_id'] as String: DateTime.fromMillisecondsSinceEpoch(
          r['last_read_at'] as int,
        ),
    };
  }

  Future<void> touchHistory(String id, DateTime at) => db.insert(
    'reading_history',
    {'artwork_id': id, 'last_read_at': at.millisecondsSinceEpoch},
    conflictAlgorithm: ConflictAlgorithm.replace,
  );
}
