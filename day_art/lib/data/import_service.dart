// Import into the library by copying (plan §7.1, decided 2026-11-12).
//
// 1. Walk the folder (skip hidden files, packages and system folders).
// 2. Recognise images from the file header (JPEG, PNG, GIF, BMP, TIFF, WebP,
//    HEIC/HEIF/AVIF, JPEG 2000, JPEG XL, PSD, EXR, camera RAW), whatever the
//    extension says; TGA by extension. Everything else counts as skipped.
// 3. SHA-256; skip anything already in the library ("重复").
// 4. Generate thumbnail + reading image (ImageIO on macOS: HEIC, TIFF, EXIF
//    orientation); short edge < 400 px counts as "过小" and is skipped
//    unless the user adds it from the result page.
// 5. Copy the original, write the database row (source_kind user_import).
//
// Every file is staged in imports/.staging/<id> and renamed into place only
// when complete, so cancelling never leaves partial files.

import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../platform/mac_window.dart';
import 'app_state.dart';
import 'import_name.dart';
import 'models.dart';

/// Formats ImageIO decodes on macOS that suit artwork (checked against
/// CGImageSourceCopyTypeIdentifiers on macOS 27). Icons, textures and DICOM
/// are left out. A file is recognised by its header, so a wrong or missing
/// extension still imports; this list feeds the file picker filter and the
/// formats without a header signature (TGA).
const importExtensions = {
  'jpg', 'jpeg', 'jpe', 'png', 'gif', 'bmp', 'tif', 'tiff', 'webp', //
  'heic', 'heif', 'hif', 'avif', 'jp2', 'j2k', 'jpf', 'jxl', 'psd', //
  'exr', 'tga',
  // Camera RAW.
  'dng', 'cr2', 'cr3', 'crw', 'nef', 'nrw', 'arw', 'srf', 'sr2', 'raf', //
  'orf', 'rw2', 'pef', 'srw', 'erf', 'dcr', 'mrw', 'iiq', '3fr', 'fff', 'rwl',
};

/// Recognised by extension alone (no reliable header signature).
const _extensionOnly = {'tga'};
const minShortEdge = 400;

enum ImportOutcome { imported, duplicate, tooSmall, failed }

class ImportItem {
  ImportItem(this.path, this.outcome, {this.message});
  final String path;
  final ImportOutcome outcome;
  final String? message;
  String get name => p.basename(path);
}

enum ImportPhase { scanning, ready, running, done, cancelled }

class ImportJob extends ChangeNotifier {
  ImportJob(this.state, this.sourceType);

  final AppState state;

  /// `folder` | `files`
  final String sourceType;

  ImportPhase phase = ImportPhase.scanning;
  List<String> candidates = const [];
  int skippedOther = 0;
  int estimatedBytes = 0;
  int processed = 0;
  String? current;
  final results = <ImportItem>[];
  bool _cancel = false;
  late final String batchId =
      'batch:${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}';

  int count(ImportOutcome o) => results.where((r) => r.outcome == o).length;

  /// Step 1–2 for a folder.
  Future<void> scanFolder(String dir) async {
    final r = await Isolate.run(() => _scan([dir], recursive: true));
    _setCandidates(r);
  }

  /// Step 2 for an explicit file list.
  Future<void> scanFiles(List<String> files) async {
    final r = await Isolate.run(() => _scan(files, recursive: false));
    _setCandidates(r);
  }

  /// Step 1–2 for a mixed selection: folders are walked recursively, files
  /// are taken as they are.
  Future<void> scanPaths(List<String> paths) async {
    final r = await Isolate.run(() => _scan(paths, recursive: true));
    _setCandidates(r);
  }

  void _setCandidates(_ScanResult r) {
    candidates = r.files;
    skippedOther = r.skipped;
    estimatedBytes = (r.bytes * 1.25).round(); // original + derivatives
    phase = ImportPhase.ready;
    notifyListeners();
  }

  void cancel() {
    _cancel = true;
    notifyListeners();
  }

  bool get cancelling => _cancel && phase == ImportPhase.running;

  Future<void> run({bool force = false, List<String>? only}) async {
    final list = only ?? candidates;
    phase = ImportPhase.running;
    _cancel = false;
    processed = 0;
    if (only != null) results.removeWhere((r) => only.contains(r.path));
    notifyListeners();

    final staging = Directory(p.join(state.dataDir, 'imports', '.staging'));
    final seen = <String>{};

    for (final path in list) {
      if (_cancel) break;
      current = p.basename(path);
      notifyListeners();
      try {
        results.add(await _importOne(path, staging, seen, force: force));
      } catch (e) {
        results.add(ImportItem(path, ImportOutcome.failed, message: '$e'));
      }
      processed++;
      notifyListeners();
    }

    if (await staging.exists()) await staging.delete(recursive: true);
    current = null;
    phase = _cancel ? ImportPhase.cancelled : ImportPhase.done;
    await state.db.insertImportBatch(
      ImportBatch(
        id: batchId,
        createdAt: DateTime.now(),
        sourceType: sourceType,
        imported: count(ImportOutcome.imported),
        duplicates: count(ImportOutcome.duplicate),
        tooSmall: count(ImportOutcome.tooSmall),
        failed: count(ImportOutcome.failed),
      ),
    );
    await state.reload();
    notifyListeners();
  }

  Future<ImportItem> _importOne(
    String path,
    Directory staging,
    Set<String> seen, {
    required bool force,
  }) async {
    final sha = await Isolate.run(() => _sha256(path));
    if (seen.contains(sha) || await state.db.hasSha(sha)) {
      return ImportItem(path, ImportOutcome.duplicate);
    }
    seen.add(sha);

    final id = 'user:${sha.substring(0, 16)}';
    final folder = sha.substring(0, 16);
    final stage = Directory(p.join(staging.path, folder));
    if (await stage.exists()) await stage.delete(recursive: true);
    await stage.create(recursive: true);

    final ext = originalExtension(path);
    final dims = await MacWindow.makeDerivatives(
      src: path,
      thumb: p.join(stage.path, 'thumb.jpg'),
      read: p.join(stage.path, 'read.jpg'),
    );
    final w = dims['width']!, h = dims['height']!;
    if (!force && (w < h ? w : h) < minShortEdge) {
      await stage.delete(recursive: true);
      return ImportItem(path, ImportOutcome.tooSmall, message: '$w × $h');
    }
    final original = File(p.join(stage.path, 'original.$ext'));
    await File(path).copy(original.path);
    final bytes = await original.length();

    // Atomically move the finished folder into place.
    final finalDir = Directory(p.join(state.dataDir, 'imports', folder));
    if (await finalDir.exists()) await finalDir.delete(recursive: true);
    await stage.rename(finalDir.path);

    String rel(String f) => p.join('imports', folder, f);
    final facts = parseImportName(p.basenameWithoutExtension(path));
    final art = Artwork(
      id: id,
      sourceKind: SourceKind.userImport,
      title: facts.title,
      artist: facts.artist,
      year: facts.year,
      originalFilename: p.basename(path),
      importBatchId: batchId,
      createdAt: DateTime.now(),
      assets: {
        AssetVariant.original: ArtAsset(
          variant: AssetVariant.original,
          path: rel('original.$ext'),
          width: w,
          height: h,
          bytes: bytes,
          sha256: sha,
        ),
        AssetVariant.read: ArtAsset(
          variant: AssetVariant.read,
          path: rel('read.jpg'),
          width: dims['readWidth']!,
          height: dims['readHeight']!,
        ),
        AssetVariant.thumb: ArtAsset(
          variant: AssetVariant.thumb,
          path: rel('thumb.jpg'),
          width: dims['thumbWidth']!,
          height: dims['thumbHeight']!,
        ),
      },
    );
    await state.db.upsertArtwork(art);
    // Subject data for the intro (intro plan §1.2). Not fatal: the intro
    // computes it on first use if this fails.
    try {
      final focus = await MacWindow.computeFocus(
        p.join(finalDir.path, 'read.jpg'),
      );
      await state.db.upsertFocus(id, focus);
    } on Object catch (e) {
      debugPrint('computeFocus failed for $id: $e');
    }
    return ImportItem(path, ImportOutcome.imported);
  }
}

class _ScanResult {
  _ScanResult(this.files, this.skipped, this.bytes);
  final List<String> files;
  final int skipped;
  final int bytes;
}

const _skipDirSuffixes = [
  '.photoslibrary',
  '.app',
  '.bundle',
  '.framework',
  '.lrlibrary',
  '.xcassets',
];

_ScanResult _scan(List<String> roots, {required bool recursive}) {
  final files = <String>[];
  var skipped = 0;
  var bytes = 0;

  void consider(File f) {
    final name = p.basename(f.path);
    if (name.startsWith('.')) return;
    if (!isImportable(f)) {
      skipped++;
      return;
    }
    files.add(f.path);
    bytes += f.lengthSync();
  }

  void walk(Directory d) {
    List<FileSystemEntity> entries;
    try {
      entries = d.listSync(followLinks: false);
    } on FileSystemException {
      return;
    }
    entries.sort((a, b) => a.path.compareTo(b.path));
    for (final e in entries) {
      final name = p.basename(e.path);
      if (name.startsWith('.')) continue;
      if (e is Directory) {
        if (_skipDirSuffixes.any(name.toLowerCase().endsWith)) continue;
        if (name == '__MACOSX' || name == r'$RECYCLE.BIN') continue;
        if (recursive) walk(e);
      } else if (e is File) {
        consider(e);
      }
    }
  }

  for (final r in roots) {
    final type = FileSystemEntity.typeSync(r);
    if (type == FileSystemEntityType.directory) {
      walk(Directory(r));
    } else if (type == FileSystemEntityType.file) {
      consider(File(r));
    }
  }
  return _ScanResult(files, skipped, bytes);
}

String _ext(String path) =>
    p.extension(path).toLowerCase().replaceFirst('.', '');

/// An image the importer takes: recognised from its header, or a TGA by
/// extension. The extension itself does not decide (a PNG saved as .jpg, or
/// a file with no extension, still imports; text named .jpg does not).
bool isImportable(File f) =>
    _sniffFile(f) != null || _extensionOnly.contains(_ext(f.path));

/// Extension for the library copy: the file's own when it is a known image
/// extension (keeps RAW variants such as .nef), otherwise the sniffed one.
String originalExtension(String path) {
  final ext = _ext(path);
  if (importExtensions.contains(ext)) return ext;
  return _sniffFile(File(path)) ?? (ext.isEmpty ? 'img' : ext);
}

String? _sniffFile(File f) {
  try {
    final raf = f.openSync();
    try {
      return sniffFormat(raf.readSync(16));
    } finally {
      raf.closeSync();
    }
  } on FileSystemException {
    return null;
  }
}

/// Whether the header is a recognised image.
bool sniffImage(File f) => _sniffFile(f) != null;

@visibleForTesting
bool sniffBytes(List<int> h) => sniffFormat(h) != null;

/// Image format from the first 16 bytes, as a file extension, or null.
@visibleForTesting
String? sniffFormat(List<int> h) {
  if (h.length < 12) return null;
  bool at(int o, List<int> sig) {
    if (o + sig.length > h.length) return false;
    for (var i = 0; i < sig.length; i++) {
      if (h[o + i] != sig[i]) return false;
    }
    return true;
  }

  bool ascii(int o, String s) => at(o, s.codeUnits);

  if (at(0, [0xFF, 0xD8, 0xFF])) return 'jpg';
  if (at(0, [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) return 'png';
  if (ascii(0, 'GIF87a') || ascii(0, 'GIF89a')) return 'gif';
  if (ascii(0, 'RIFF') && ascii(8, 'WEBP')) return 'webp';
  // BMP: "BM", file size, then four reserved zero bytes.
  if (ascii(0, 'BM') && at(6, [0, 0, 0, 0])) return 'bmp';
  if (ascii(0, '8BPS')) return 'psd';
  if (at(0, [0x76, 0x2F, 0x31, 0x01])) return 'exr';
  // JPEG 2000: JP2 box or bare codestream.
  if (at(0, [0, 0, 0, 0x0C, 0x6A, 0x50, 0x20, 0x20, 0x0D, 0x0A, 0x87, 0x0A])) {
    return 'jp2';
  }
  if (at(0, [0xFF, 0x4F, 0xFF, 0x51])) return 'j2k';
  // JPEG XL: bare codestream or ISO-BMFF container.
  if (at(0, [0xFF, 0x0A])) return 'jxl';
  if (at(0, [0, 0, 0, 0x0C, 0x4A, 0x58, 0x4C, 0x20, 0x0D, 0x0A, 0x87, 0x0A])) {
    return 'jxl';
  }
  // RAW formats with their own magic (before plain TIFF).
  if (ascii(0, 'FUJIFILM')) return 'raf';
  if (ascii(0, 'IIRO') || ascii(0, 'IIRS') || ascii(0, 'MMOR')) return 'orf';
  if (at(0, [0x49, 0x49, 0x55, 0x00])) return 'rw2';
  // TIFF, which also covers DNG, CR2, NEF, ARW, PEF and most other RAW.
  if (at(0, [0x49, 0x49, 0x2A, 0x00]) || at(0, [0x4D, 0x4D, 0x00, 0x2A])) {
    return 'tif';
  }
  if (ascii(4, 'ftyp')) {
    return switch (String.fromCharCodes(h.sublist(8, 12))) {
      'heic' || 'heix' || 'hevc' || 'hevx' || 'heim' || 'heis' => 'heic',
      'mif1' || 'msf1' || 'heif' => 'heif',
      'avif' || 'avis' => 'avif',
      'crx ' => 'cr3',
      _ => null,
    };
  }
  return null;
}

Future<String> _sha256(String path) async {
  final digest = await sha256.bind(File(path).openRead()).first;
  return digest.toString();
}

String formatBytes(int b) {
  if (b < 1024) return '$b B';
  if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(0)} KB';
  if (b < 1024 * 1024 * 1024) {
    return '${(b / 1024 / 1024).toStringAsFixed(1)} MB';
  }
  return '${(b / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
}
