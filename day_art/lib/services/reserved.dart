// Reserved interfaces (plan §7.2, §7.3). This build sends no network
// requests; settings shows both entries as disabled placeholders.

import '../data/models.dart';

// ---- User-supplied AI (plan §7.2) -----------------------------------------

enum ProviderKind { openaiCompatible, anthropic, custom }

class ProviderConfig {
  const ProviderConfig({
    required this.kind,
    required this.baseUrl,
    required this.model,
    required this.apiKeyRef,
  });

  final ProviderKind kind;
  final String baseUrl;
  final String model;

  /// Name of the key in the system keychain (Mac Keychain / Android
  /// Keystore). The key itself is never stored in the database.
  final String apiKeyRef;
}

class EnrichOptions {
  const EnrichOptions({this.language = 'zh', this.includeViewingTips = true});
  final String language;
  final bool includeViewingTips;
}

/// AI output is always a draft (`author_kind = ai:<provider>`); the user
/// confirms before it becomes the shown text. Attributions are guesses.
class EnrichmentDraft {
  const EnrichmentDraft({
    this.title,
    this.artist,
    this.year,
    this.tags = const [],
    this.summary,
    this.viewingTips = const [],
    required this.confidence,
    required this.rawResponse,
  });

  final String? title;
  final String? artist;
  final String? year;
  final List<String> tags;
  final String? summary;
  final List<String> viewingTips;
  final double confidence;
  final String rawResponse;
}

abstract class ArtworkEnricher {
  /// Callers must obtain per-batch consent showing image count and endpoint
  /// before calling.
  Future<EnrichmentDraft> enrich(Artwork art, ArtAsset image, EnrichOptions opts);
}

// ---- Official sample library (plan §7.3) ----------------------------------

class ContentPackManifest {
  const ContentPackManifest({
    required this.formatVersion,
    required this.contentVersion,
    required this.artworkCount,
    required this.totalBytes,
    required this.files,
  });

  final int formatVersion;
  final String contentVersion;
  final int artworkCount;
  final int totalBytes;

  /// Relative path → SHA-256. Absolute paths and `..` are rejected.
  final Map<String, String> files;
}

abstract class ContentPackSource {
  Future<ContentPackManifest> fetchManifest();

  /// Resumable download; each file verified by SHA-256; unpacked into a temp
  /// directory and switched only when everything passes. Failure keeps the
  /// old content.
  Stream<double> download(ContentPackManifest manifest, String tempDir);
}
