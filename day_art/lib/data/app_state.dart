// App-wide state: artworks, user data, daily assignment and settings.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/tokens.dart';
import '../platform/mac_window.dart';
import 'database.dart';
import 'focus.dart';
import 'models.dart';
import 'rotation.dart';
import 'samples.dart';

/// Pages reachable from the sidebar.
enum Section {
  today,
  gallery,
  favorites,
  notes,
  history,
  settings,
}

/// When the intro plays (intro plan §2.1, D3).
enum IntroMode { firstLaunch, everyLaunch, off }

extension IntroModeDb on IntroMode {
  String get db => switch (this) {
    IntroMode.firstLaunch => 'first_launch',
    IntroMode.everyLaunch => 'every_launch',
    IntroMode.off => 'off',
  };

  static IntroMode? parse(String? s) => switch (s) {
    'first_launch' => IntroMode.firstLaunch,
    'every_launch' => IntroMode.everyLaunch,
    'off' => IntroMode.off,
    _ => null,
  };
}

class AppState extends ChangeNotifier {
  AppState._(this.db, this.prefs, this.dataDir, this.now);

  /// Widget tests: settings live in [prefs]; content tables stay empty and
  /// [db] is never queried unless the test calls something that needs it.
  @visibleForTesting
  AppState.forTest(this.db, this.prefs, {this.dataDir = '', DateTime Function()? now})
      : now = now ?? DateTime.now;

  final DayArtDatabase db;
  final SharedPreferences prefs;

  /// App data directory; asset paths in the database are relative to it.
  final String dataDir;

  /// Clock for slots and timestamps; tests can replace it.
  final DateTime Function() now;

  /// Rows written by rule v2 (intro plan §3.2); older rows keep 1.
  static const dailyRuleVersion = Rotation.ruleVersion;

  static Future<AppState> load({DateTime Function() now = DateTime.now}) async {
    final support = await getApplicationSupportDirectory();
    final dataDir = support.path;
    await Directory(dataDir).create(recursive: true);
    final db = await DayArtDatabase.open(dataDir);
    final prefs = await SharedPreferences.getInstance();
    await migrateIntroMode(prefs);
    await syncPaletteWall(prefs); // installs from before palette_wall
    final s = AppState._(db, prefs, dataDir, now);
    await s._seedSamples();
    await s.reload();
    await s._repairRotationAnchor();
    await s.ensureAssignment();
    s.viewSlot = s.currentRowKey ?? s.currentSlotKey;
    s._scheduleNextSlot();
    return s;
  }

  // ---- slot rollover ----------------------------------------------------

  Timer? _slotTimer;

  /// The app can stay open across a slot boundary: assign the new slot's
  /// artwork then (one second late), and move the viewer forward if it was
  /// showing the current slot. No intro pops up (§2.2).
  void _scheduleNextSlot() {
    _slotTimer?.cancel();
    final t = now();
    final followed = currentRowKey;
    final next = Rotation.nextBoundary(t, rotation);
    _slotTimer = Timer(
      next.difference(t) + const Duration(seconds: 1),
      () async {
        await ensureAssignment();
        if (viewSlot == followed) viewSlot = currentRowKey ?? viewSlot;
        notifyListeners();
        _scheduleNextSlot();
      },
    );
  }

  @override
  void dispose() {
    _slotTimer?.cancel();
    super.dispose();
  }

  // ---- data -------------------------------------------------------------

  List<Artwork> artworks = const [];
  Map<String, Artwork> _byId = const {};
  Map<String, DateTime> favorites = const {};
  List<Note> notes = const [];
  Map<String, String> assignments = const {};
  Map<String, DateTime> history = const {};

  Artwork? byId(String id) => _byId[id];

  /// Widget tests: content without a database.
  @visibleForTesting
  void debugSetArtworks(List<Artwork> list) {
    artworks = list;
    _byId = {for (final a in list) a.id: a};
    notifyListeners();
  }

  Future<void> _seedSamples() async {
    final now = DateTime(2026, 11, 12);
    final existing = {for (final a in await db.loadArtworks()) a.id: a};
    final replaced = <String>{};
    for (final (i, s) in sampleSeeds.indexed) {
      final old = existing[s.id];
      if (!sampleNeedsSeed(old, s)) continue;
      // A replaced slot keeps its ID, so favourites, notes and history stay;
      // the row, its texts and its subject data are rewritten.
      await db.upsertArtwork(sampleToArtwork(s, old?.createdAt ?? now.add(Duration(seconds: i))));
      if (old != null) replaced.add(s.id);
    }
    // Subject data for the intro, computed ahead with Apple Vision (§1.2).
    final withFocus = await db.focusIds();
    for (final s in sampleSeeds) {
      if (withFocus.contains(s.id) && !replaced.contains(s.id)) continue;
      final name = s.file.replaceAll(RegExp(r'\.\w+$'), '');
      final json = await rootBundle.loadString('assets/focus/$name.json');
      await db.upsertFocus(s.id, FocusData.fromJson((jsonDecode(json) as Map).cast()));
    }
  }

  /// Subject data for the intro layout: stored, or computed now with
  /// Vision for an image that has none yet (e.g. imported by an older
  /// version). Null when it cannot be computed.
  Future<FocusData?> focusFor(Artwork art) async {
    final stored = await db.loadFocus(art.id);
    if (stored != null) return stored;
    final path = absolutePathFor(art.read);
    if (path == null || !MacWindow.isMac) return null;
    try {
      final f = await MacWindow.computeFocus(path);
      await db.upsertFocus(art.id, f);
      return f;
    } on Object catch (e) {
      debugPrint('focus for ${art.id} failed: $e');
      return null;
    }
  }

  Future<void> reload() async {
    artworks = await db.loadArtworks();
    _byId = {for (final a in artworks) a.id: a};
    favorites = await db.loadFavorites();
    notes = await db.loadNotes();
    assignments = await db.loadAssignments();
    history = await db.loadHistory();
    notifyListeners();
  }

  ImageProvider imageFor(ArtAsset asset) => asset.isBundled
      ? AssetImage(asset.path.substring('bundle:'.length))
      : FileImage(File(p.join(dataDir, asset.path)));

  String? absolutePathFor(ArtAsset asset) =>
      asset.isBundled ? null : p.join(dataDir, asset.path);

  // ---- rotation and slot assignment (intro plan §3) -------------------

  RotationSetting get rotation => RotationSetting.fromMap({
    RotationSetting.unitKey: prefs.getString(RotationSetting.unitKey),
    RotationSetting.valueKey: prefs.getInt(RotationSetting.valueKey),
    RotationSetting.anchorKey: prefs.getString(RotationSetting.anchorKey),
  });

  Future<void> _writeRotation(RotationSetting r) async {
    await prefs.setString(RotationSetting.unitKey, r.unit.name);
    await prefs.setInt(RotationSetting.valueKey, r.value);
    if (r.anchor == null) {
      await prefs.remove(RotationSetting.anchorKey);
    } else {
      await prefs.setString(RotationSetting.anchorKey, dayKey(r.anchor!));
    }
  }

  /// Day rotation with N > 1 needs an anchor to keep its periods; one may be
  /// missing after a restore. Start a period today.
  Future<void> _repairRotationAnchor() async {
    final r = rotation;
    if (r.unit == RotationUnit.day && r.value > 1 && r.anchor == null) {
      await _writeRotation(r.withAnchor(Rotation.dateOf(now())));
    }
  }

  /// Changes the interval without replacing the current artwork (§3.2).
  Future<void> setRotation(RotationUnit unit, int value) async {
    final from = rotation;
    final to = RotationSetting(unit, value).normalized();
    if (from.sameInterval(to)) return;
    final t = now();
    final shownKey = currentRowKey;
    final change = Rotation.change(
      assignments: assignments,
      now: t,
      from: from,
      to: to,
      currentArtworkId: shownKey == null ? null : assignments[shownKey],
    );
    for (final MapEntry(:key, :value) in change.writes.entries) {
      await db.insertAssignment(key, value, dailyRuleVersion);
    }
    assignments = {...change.writes, ...assignments};
    await _writeRotation(change.setting);
    await ensureAssignment(); // e.g. no artwork was shown before
    if (viewSlot == shownKey) viewSlot = currentRowKey ?? viewSlot;
    _scheduleNextSlot();
    notifyListeners();
  }

  /// Makes sure the current slot has an artwork (§3.2). Returns its id.
  Future<String?> ensureAssignment() async {
    final w = Rotation.ensure(
      assignments: assignments,
      artworkIds: [for (final a in artworks) a.id],
      now: now(),
      setting: rotation,
    );
    if (w != null) {
      await db.insertAssignment(w.key, w.value, dailyRuleVersion);
      assignments = {...assignments, w.key: w.value};
      notifyListeners();
    }
    return currentArtwork?.id;
  }

  DateTime get today => Rotation.dateOf(now());

  /// Start of the current slot (hour slot, or day period).
  DateTime get currentSlotStart => Rotation.slotStart(now(), rotation);

  /// Key of the current slot: `YYYY-MM-DDTHH` or today's `YYYY-MM-DD`.
  String get currentSlotKey => Rotation.currentKey(now(), rotation);

  /// When the next artwork appears.
  DateTime get nextSlotStart => Rotation.nextSlotStart(now(), rotation);

  /// Row holding the artwork shown now: the latest one in the current slot.
  String? get currentRowKey =>
      Rotation.currentRowKey(_liveAssignments, now(), rotation);

  Artwork? get currentArtwork => artworkForSlot(currentRowKey);

  Map<String, String> get _liveAssignments => {
    for (final e in assignments.entries)
      if (_byId.containsKey(e.value)) e.key: e.value,
  };

  Artwork? artworkForSlot(String? key) {
    final id = key == null ? null : assignments[key];
    return id == null ? null : _byId[id];
  }

  /// Every slot key with an assignment, oldest first.
  List<String> get assignedSlots => _liveAssignments.keys.toList()..sort();

  /// One entry per artwork shown (consecutive rows merged), oldest first.
  List<({String key, String last, String artworkId})> get slotRuns =>
      Rotation.runs(_liveAssignments);

  /// Since when the current artwork has been shown: the first row of its run.
  DateTime? get currentRunStart {
    final cur = currentRowKey;
    if (cur == null) return null;
    final run = slotRuns.lastWhere(
      (r) => r.key.compareTo(cur) <= 0,
      orElse: () => (key: cur, last: cur, artworkId: ''),
    );
    return parseSlotKey(run.key);
  }

  /// Artworks shown per calendar day (`YYYY-MM-DD` → count of runs on that
  /// day), for the calendar popover.
  Map<String, int> get artworksPerDay {
    final out = <String, int>{};
    String? lastDay;
    String? lastId;
    for (final k in assignedSlots) {
      final day = slotDayKey(k);
      final id = assignments[k];
      if (day != lastDay || id != lastId) out[day] = (out[day] ?? 0) + 1;
      lastDay = day;
      lastId = id;
    }
    return out;
  }

  /// Label for a slot in the toolbar: 「11月13日 15:00」 for an hour slot,
  /// 「11月11日–13日」 for a multi-day period, otherwise 「11月13日 周五」.
  String slotLabel(String key) {
    if (isHourSlotKey(key)) return formatSlotTime(parseSlotKey(key));
    final day = parseDayKey(key);
    final r = rotation;
    if (r.unit == RotationUnit.day && r.value > 1) {
      final run = slotRuns.where(
        (x) => x.key.compareTo(key) <= 0 && x.last.compareTo(key) >= 0,
      );
      if (run.isNotEmpty) {
        var first = parseDayKey(run.first.key);
        var last = parseDayKey(run.first.last);
        if (key == currentRowKey) {
          final p = currentSlotStart;
          if (p.isBefore(first)) first = p;
          last = Rotation.addDays(p, r.value - 1);
        }
        if (first != last) return formatDayRange(first, last);
      }
    }
    return formatDayLabel(day);
  }

  /// Date line of the intro (§1.5): 「11月13日 周五 · 今日一画」, or
  /// 「11月13日 15:00 · 今日一画」 with hour rotation.
  String get introDateLine {
    final start = currentSlotStart;
    return rotation.unit == RotationUnit.hour
        ? '${formatSlotTime(start)} · 今日一画'
        : '${formatDayLabel(today)} · 今日一画';
  }

  // ---- navigation -------------------------------------------------------

  Section section = Section.today;

  /// Slot shown on the "today" viewer (can move back through history).
  String viewSlot = '';

  /// Artwork opened from the gallery / favorites / history, if any.
  String? openedArtworkId;
  String searchQuery = '';

  void go(Section s) {
    section = s;
    if (s == Section.today) {
      openedArtworkId = null;
    }
    notifyListeners();
  }

  void openArtwork(String id) {
    openedArtworkId = id;
    markRead(id);
    notifyListeners();
  }

  void closeArtwork() {
    openedArtworkId = null;
    notifyListeners();
  }

  void setSearch(String q) {
    searchQuery = q;
    if (q.isNotEmpty && section != Section.gallery) {
      section = Section.gallery;
      openedArtworkId = null;
    }
    notifyListeners();
  }

  /// Artwork currently shown in the viewer, or null if the section is a list.
  Artwork? get viewerArtwork {
    if (openedArtworkId != null) return _byId[openedArtworkId!];
    if (section == Section.today) return artworkForSlot(viewSlot);
    return null;
  }

  /// First row of the previous different artwork (consecutive rows of the
  /// same artwork are skipped, §3.2).
  String? get previousSlot {
    final runs = slotRuns;
    final i = runs.lastIndexWhere((r) => r.key.compareTo(viewSlot) <= 0);
    return i > 0 ? runs[i - 1].key : null;
  }

  /// First row of the next different artwork, up to the one shown now.
  String? get nextSlot {
    final runs = slotRuns;
    final i = runs.lastIndexWhere((r) => r.key.compareTo(viewSlot) <= 0);
    if (i < 0 || i + 1 >= runs.length) return null;
    final current = currentRowKey;
    final next = runs[i + 1];
    if (current == null || next.key.compareTo(current) > 0) return null;
    // The run holding the current artwork opens on the current row.
    return next.last.compareTo(current) >= 0 ? current : next.key;
  }

  void showSlot(String key) {
    viewSlot = key;
    section = Section.today;
    openedArtworkId = null;
    final a = artworkForSlot(viewSlot);
    if (a != null) markRead(a.id);
    notifyListeners();
  }

  /// 今日一画: the current slot (assigning it first if a boundary passed).
  Future<void> showToday() async {
    await ensureAssignment();
    showSlot(currentRowKey ?? currentSlotKey);
  }

  // ---- user data --------------------------------------------------------

  bool isFavorite(String id) => favorites.containsKey(id);

  Future<void> toggleFavorite(String id) async {
    final on = !isFavorite(id);
    await db.setFavorite(id, on);
    favorites = {...favorites}..removeWhere((k, _) => k == id);
    if (on) favorites[id] = now();
    notifyListeners();
  }

  List<Note> notesFor(String id) =>
      notes.where((n) => n.artworkId == id).toList();

  Future<void> saveNote(String artworkId, String body, {Note? existing}) async {
    final t = now();
    final note = Note(
      id: existing?.id ?? 'note:${t.microsecondsSinceEpoch.toRadixString(36)}',
      artworkId: artworkId,
      body: body.trim(),
      createdAt: existing?.createdAt ?? t,
      updatedAt: t,
    );
    await db.upsertNote(note);
    notes = await db.loadNotes();
    notifyListeners();
  }

  Future<void> deleteNote(String id) async {
    await db.deleteNote(id);
    notes = await db.loadNotes();
    notifyListeners();
  }

  Future<void> markRead(String id) async {
    final t = now();
    history = {...history, id: t};
    await db.touchHistory(id, t);
  }

  Future<void> updateFacts(
    String id, {
    String? title,
    String? artist,
    String? year,
  }) async {
    await db.updateArtworkFacts(id, title: title, artist: artist, year: year);
    await reload();
  }

  /// Removes a user-imported artwork and its files. Bundled samples stay.
  Future<void> removeImported(String id) async {
    final art = _byId[id];
    if (art == null || !art.isUserImport) return;
    final folders = {
      for (final a in art.assets.values)
        if (!a.isBundled) p.dirname(p.join(dataDir, a.path)),
    };
    await db.deleteArtwork(id);
    for (final f in folders) {
      final d = Directory(f);
      if (await d.exists()) await d.delete(recursive: true);
    }
    if (openedArtworkId == id) openedArtworkId = null;
    await reload();
  }

  // ---- settings (plan §10 new settings) ---------------------------------

  DayArtPalette get palette => DayArtPaletteName.parse(prefs.getString(paletteKey));

  set palette(DayArtPalette p) {
    prefs.setString(paletteKey, p.name);
    syncPaletteWall(prefs);
    notifyListeners();
  }

  static const paletteKey = 'palette';

  /// Wall colour of the saved palette as ARGB, read by MainFlutterWindow
  /// before the first frame so no theme flashes a different colour at a
  /// cold start (settings plan §4.4).
  static const paletteWallKey = 'palette_wall';

  /// Writes [paletteWallKey] for the saved palette when it differs.
  static Future<void> syncPaletteWall(SharedPreferences prefs) async {
    final wall = DayArtColors.forPalette(DayArtPaletteName.parse(prefs.getString(paletteKey))).bg.toARGB32();
    if (prefs.getInt(paletteWallKey) != wall) await prefs.setInt(paletteWallKey, wall);
  }

  IntroMode get introMode =>
      IntroModeDb.parse(prefs.getString(introModeKey)) ?? IntroMode.firstLaunch;
  set introMode(IntroMode m) {
    prefs.setString(introModeKey, m.db);
    notifyListeners();
  }

  /// Plays the launch glass (intro plan §4) on cold starts without an intro.
  bool get launchAnimationEnabled => prefs.getBool(launchAnimationKey) ?? true;
  set launchAnimationEnabled(bool v) {
    prefs.setBool(launchAnimationKey, v);
    notifyListeners();
  }

  /// Slot key of the last intro shown (intro plan §2.2).
  String? get introLastShownDate => prefs.getString(introLastShownKey);

  /// Whether this cold start plays the intro (§2.2). Evaluate once, before
  /// the first frame.
  bool get shouldShowIntro => decideIntro(
    mode: introMode,
    hasArtwork: currentArtwork != null,
    lastShownSlot: introLastShownDate,
    currentSlot: currentSlotKey,
  );

  /// Settings carried by the user backup so two devices rotate alike
  /// (intro plan §10): rotation unit, value and anchor, and the intro mode.
  /// The backup file itself is not built yet (导入与导出 › 备份).
  Map<String, Object?> backupSettings() => {
    ...rotation.toMap(),
    introModeKey: introMode.db,
  };

  Future<void> restoreBackupSettings(Map<String, Object?> m) async {
    if (IntroModeDb.parse(m[introModeKey] as String?) case final mode?) {
      await prefs.setString(introModeKey, mode.db);
    }
    if (m.containsKey(RotationSetting.unitKey)) {
      await _writeRotation(RotationSetting.fromMap(m));
      await _repairRotationAnchor();
      await ensureAssignment();
      _scheduleNextSlot();
    }
    notifyListeners();
  }

  void markIntroShown() => prefs.setString(introLastShownKey, currentSlotKey);

  static const introModeKey = 'intro_mode';
  static const legacyIntroEnabledKey = 'intro_enabled';
  static const launchAnimationKey = 'launch_animation_enabled';
  static const introLastShownKey = 'intro_last_shown_date';

  /// §2.2 migration: without `intro_mode`, derive it from the old
  /// `intro_enabled` (true / missing → first launch, false → off) and write
  /// it. The old key stays until the next version.
  static Future<IntroMode> migrateIntroMode(SharedPreferences prefs) async {
    final current = IntroModeDb.parse(prefs.getString(introModeKey));
    if (current != null) return current;
    final mode = prefs.getBool(legacyIntroEnabledKey) == false
        ? IntroMode.off
        : IntroMode.firstLaunch;
    await prefs.setString(introModeKey, mode.db);
    return mode;
  }

  /// §2.2 decision table.
  static bool decideIntro({
    required IntroMode mode,
    required bool hasArtwork,
    required String? lastShownSlot,
    required String currentSlot,
  }) {
    if (!hasArtwork) return false;
    return switch (mode) {
      IntroMode.off => false,
      IntroMode.everyLaunch => true,
      IntroMode.firstLaunch => lastShownSlot != currentSlot,
    };
  }
}
