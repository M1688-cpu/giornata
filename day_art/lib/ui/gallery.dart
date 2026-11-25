// Gallery, favorites and history: justified rows, never cropped (R7).

import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../data/categories.dart';
import '../data/import_service.dart';
import '../data/models.dart';
import '../gallery/justified_layout.dart';
import '../platform/mac_window.dart';
import '../theme/tokens.dart';
import 'glass.dart';
import 'icons.dart';
import 'open_flight.dart';
import 'widgets.dart';

/// Source chips. 名画 shows only once a content pack is installed.
enum GalleryFilter { all, pack, samples, imports, favorites }

/// History page: artworks read, or the daily artwork per slot (intro plan
/// §3.2: one entry per slot, with its time under hour rotation).
enum HistoryView { read, daily }

/// One tile: an artwork, or a daily slot showing that artwork.
class _Entry {
  const _Entry(this.art, [this.slot]);
  final Artwork art;

  /// First slot key of the run, for daily history.
  final String? slot;
  String get key => slot ?? art.id;
}

class GalleryPage extends StatefulWidget {
  const GalleryPage({super.key, required this.section});
  final Section section;

  @override
  State<GalleryPage> createState() => _GalleryPageState();
}

class _GalleryPageState extends State<GalleryPage> {
  GalleryFilter _filter = GalleryFilter.all;
  HistoryView _history = HistoryView.read;

  /// Facet filters (画家 / 流派 / 题材 / 构图): one value each, gallery only.
  Map<Facet, String> _facets = const {};
  final _scroll = ScrollController();
  double _layoutWidth = 0;

  static const _captionHeight = 52.0;
  static const _hPad = 32.0;

  /// Title row, plus the facet row in the gallery.
  double get _header => widget.section == Section.gallery ? 164.0 : 120.0;

  // The page is rebuilt after every visit to the viewer: the filter and the
  // scroll offset (PageStorageKey below) come back from page storage, so the
  // back flight lands on the tile where it was.
  String get _storageId => 'gallery-${widget.section.name}';

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() => setState(() {}));
    final saved = PageStorage.maybeOf(context)
        ?.readState(context, identifier: _storageId);
    if (saved case (GalleryFilter f, HistoryView h, Map<Facet, String> m)) {
      _filter = f;
      _history = h;
      _facets = m;
    }
  }

  void _setView({
    GalleryFilter? filter,
    HistoryView? history,
    Map<Facet, String>? facets,
  }) {
    setState(() {
      _filter = filter ?? _filter;
      _history = history ?? _history;
      _facets = facets ?? _facets;
    });
    PageStorage.maybeOf(context)?.writeState(context, (
      _filter,
      _history,
      _facets,
    ), identifier: _storageId);
  }

  void _setFacet(Facet f, String? value) => _setView(
    facets: {
      for (final e in _facets.entries)
        if (e.key != f) e.key: e.value,
      f: ?value,
    },
  );

  /// Source filter of the gallery, before facets.
  Iterable<Artwork> _sourceFiltered(AppState s) => switch (_filter) {
    GalleryFilter.all => s.artworks,
    GalleryFilter.pack => s.artworks.where(
      (a) => a.sourceKind == SourceKind.officialPack,
    ),
    GalleryFilter.samples => s.artworks.where(
      (a) => a.sourceKind == SourceKind.bundledSample,
    ),
    GalleryFilter.imports => s.artworks.where((a) => a.isUserImport),
    GalleryFilter.favorites => s.artworks.where((a) => s.isFavorite(a.id)),
  };

  /// [list] narrowed by every facet except [except].
  Iterable<Artwork> _facetFiltered(Iterable<Artwork> list, {Facet? except}) {
    for (final MapEntry(key: f, value: v) in _facets.entries) {
      if (f == except) continue;
      list = list.where((a) => facetValues(a, f).contains(v));
    }
    return list;
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  List<_Entry> _items(AppState s) {
    if (widget.section == Section.history && _history == HistoryView.daily) {
      return [
        for (final r in s.slotRuns.reversed)
          if (s.byId(r.artworkId) case final a?) _Entry(a, r.key),
      ];
    }
    Iterable<Artwork> list = s.artworks;
    switch (widget.section) {
      case Section.favorites:
        list = list.where((a) => s.isFavorite(a.id)).toList()
          ..sort((a, b) => s.favorites[b.id]!.compareTo(s.favorites[a.id]!));
      case Section.history:
        list = list.where((a) => s.history.containsKey(a.id)).toList()
          ..sort((a, b) => s.history[b.id]!.compareTo(s.history[a.id]!));
      default:
        list = _facetFiltered(_sourceFiltered(s));
    }
    final q = s.searchQuery.trim().toLowerCase();
    if (q.isNotEmpty) {
      list = list.where(
        (a) =>
            a.title.toLowerCase().contains(q) ||
            (a.artist ?? '').toLowerCase().contains(q) ||
            (a.titleEn ?? '').toLowerCase().contains(q) ||
            a.id.toLowerCase().contains(q),
      );
    }
    return [for (final a in list) _Entry(a)];
  }

  String get _title => switch (widget.section) {
    Section.favorites => '收藏',
    Section.history => '足迹',
    _ => '画廊',
  };

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = DayArtColors.of(context);
    final panes = PaneScope.of(context);
    final items = _items(s);
    final sidebarHidden = !panes.sidebarExpanded || panes.sidebarOverlay;
    final topLeftInset = sidebarHidden && !MacWindow.state.value.fullScreen
        ? DayArtSizes.trafficLightInset
        : 0.0;

    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth - _hPad * 2;
        // Wait for pane animations to finish before re-laying out (plan §4.1);
        // window resizes re-lay out every frame.
        if (!panes.animating.value || _layoutWidth == 0) _layoutWidth = width;
        final config = JustifiedLayoutConfig(
          width: _layoutWidth,
          captionHeight: _captionHeight,
          rowGap: 8,
          devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
        );
        final wantAdd =
            widget.section == Section.gallery &&
            _filter != GalleryFilter.favorites &&
            _filter != GalleryFilter.pack &&
            _facets.isEmpty &&
            s.searchQuery.isEmpty;
        final layout = computeJustifiedLayout(
          [for (final e in items) e.art.thumb.aspect],
          config,
          wantPlaceholder: wantAdd,
        );
        // The ＋ sits in the trailing slot; a full last row puts it at the
        // start of a row of its own.
        final addSlot = !wantAdd
            ? null
            : layout.placeholder ??
                  Rect.fromLTWH(
                    0,
                    layout.totalHeight + config.effectiveRowGap,
                    config.targetHeight,
                    config.targetHeight,
                  );
        final gridHeight =
            addSlot == null || addSlot.bottom < layout.totalHeight
            ? layout.totalHeight
            : addSlot.bottom;

        final viewTop = _scroll.hasClients ? _scroll.offset - _header : 0.0;
        final viewBottom = viewTop + box.maxHeight + 400;
        final dpr = MediaQuery.devicePixelRatioOf(context);

        return ValueListenableBuilder(
          valueListenable: panes.animating,
          builder: (context, animating, _) {
            if (!animating && _layoutWidth != width) {
              WidgetsBinding.instance.addPostFrameCallback(
                (_) => mounted ? setState(() {}) : null,
              );
            }
            return CustomScrollView(
              key: PageStorageKey(_storageId),
              controller: _scroll,
              slivers: [
                SliverToBoxAdapter(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onPanStart: (_) => MacWindow.startDrag(),
                    onDoubleTap: MacWindow.zoomWindow,
                    child: SizedBox(
                      height: _header,
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          _hPad + topLeftInset * 0,
                          44,
                          _hPad,
                          16,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  _title,
                                  style: DayArtType.serifStyle(28, 32, c.t1),
                                ),
                                const SizedBox(width: 12),
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: Text(
                                    '${items.length} 幅',
                                    style: DayArtType.monoStyle(12, c.t3),
                                  ),
                                ),
                                if (s.searchQuery.isNotEmpty) ...[
                                  const SizedBox(width: 12),
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 2),
                                    child: DayChip(
                                      label: '搜索：${s.searchQuery}  ×',
                                      selected: true,
                                      onTap: () => s.setSearch(''),
                                    ),
                                  ),
                                ],
                                const Spacer(),
                                if (widget.section == Section.history)
                                  for (final (v, label) in const [
                                    (HistoryView.read, '浏览记录'),
                                    (HistoryView.daily, '每日一画'),
                                  ]) ...[
                                    const SizedBox(width: 4),
                                    DayChip(
                                      label: label,
                                      selected: _history == v,
                                      onTap: () => _setView(history: v),
                                    ),
                                  ],
                                if (widget.section == Section.gallery)
                                  for (final f in GalleryFilter.values)
                                    if (f != GalleryFilter.pack ||
                                        s.artworks.any(
                                          (a) =>
                                              a.sourceKind ==
                                              SourceKind.officialPack,
                                        )) ...[
                                      const SizedBox(width: 4),
                                      DayChip(
                                        label: switch (f) {
                                          GalleryFilter.all => '全部',
                                          GalleryFilter.pack => '名画',
                                          GalleryFilter.samples => '样本',
                                          GalleryFilter.imports => '我导入的',
                                          GalleryFilter.favorites => '已收藏',
                                        },
                                        selected: _filter == f,
                                        onTap: () => _setView(filter: f),
                                      ),
                                    ],
                              ],
                            ),
                            if (widget.section == Section.gallery) ...[
                              const SizedBox(height: 12),
                              _FacetBar(
                                base: _sourceFiltered(s),
                                selected: _facets,
                                narrowed: (f) => _facetFiltered(
                                  _sourceFiltered(s),
                                  except: f,
                                ),
                                onSelected: _setFacet,
                                onClear: () => _setView(facets: const {}),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (items.isEmpty && addSlot == null)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Text(switch (widget.section) {
                        Section.favorites => '还没有收藏。在赏画页点 ♡ 收藏作品。',
                        Section.history => '还没有浏览记录。',
                        _ => '没有符合条件的作品。',
                      }, style: TextStyle(fontSize: 13, color: c.t3)),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(_hPad, 0, _hPad, 48),
                    sliver: SliverToBoxAdapter(
                      child: SizedBox(
                        height: gridHeight,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            for (final t in layout.tiles)
                              if (t.rect.bottom + _captionHeight >= viewTop &&
                                  t.rect.top <= viewBottom)
                                AnimatedPositioned(
                                  key: ValueKey(items[t.index].key),
                                  duration: const Duration(milliseconds: 250),
                                  curve: Curves.easeOutCubic,
                                  left: t.rect.left,
                                  top: t.rect.top,
                                  width: t.rect.width,
                                  height: t.rect.height + _captionHeight,
                                  child: _Tile(
                                    art: items[t.index].art,
                                    slot: items[t.index].slot,
                                    tag: items[t.index].key,
                                    cacheWidth: (t.rect.width * dpr).round(),
                                  ),
                                ),
                            if (addSlot case final p?)
                              AnimatedPositioned(
                                key: const ValueKey('placeholder'),
                                duration: const Duration(milliseconds: 250),
                                curve: Curves.easeOutCubic,
                                left: p.left,
                                top: p.top,
                                width: p.width,
                                height: p.height,
                                child: const _AddButton(),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}

/// 画家 · 流派 · 题材 · 构图: system pop-up menus listing the values with
/// their counts (counted over the gallery narrowed by the other facets).
class _FacetBar extends StatelessWidget {
  const _FacetBar({
    required this.base,
    required this.selected,
    required this.narrowed,
    required this.onSelected,
    required this.onClear,
  });

  final Iterable<Artwork> base;
  final Map<Facet, String> selected;
  final Iterable<Artwork> Function(Facet f) narrowed;
  final void Function(Facet f, String? value) onSelected;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final facets = [
      for (final f in Facet.values)
        if (selected.containsKey(f) ||
            base.any((a) => facetValues(a, f).isNotEmpty))
          f,
    ];
    if (facets.isEmpty) {
      return const SizedBox(height: DayArtShapes.controlHeight);
    }
    return SizedBox(
      height: DayArtShapes.controlHeight,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final f in facets) ...[
            DayPopUpButton(
              key: ValueKey('facet-${f.name}'),
              label: switch (selected[f]) {
                final v? => '${f.label}：${f.nameOf(v)}',
                null => f.label,
              },
              items: [
                MenuEntry(
                  '',
                  '全部${f.label}',
                  checked: !selected.containsKey(f),
                ),
                const MenuEntry.separator(),
                for (final (key, count) in facetCounts(narrowed(f), f))
                  MenuEntry(
                    key,
                    '${f.nameOf(key)}　$count',
                    checked: selected[f] == key,
                  ),
              ],
              onSelected: (id) => onSelected(f, id.isEmpty ? null : id),
            ),
            const SizedBox(width: 8),
          ],
          if (selected.isNotEmpty)
            DayChip(label: '清除筛选', selected: false, onTap: onClear),
        ],
      ),
    );
  }
}

class _Tile extends StatefulWidget {
  const _Tile({
    required this.art,
    this.slot,
    required this.tag,
    required this.cacheWidth,
  });
  final Artwork art;

  /// The entry key, so the viewer can fly back to this tile.
  final String tag;

  /// Daily history: the slot this tile opens, shown in the caption.
  final String? slot;
  final int cacheWidth;

  @override
  State<_Tile> createState() => _TileState();
}

class _TileState extends State<_Tile> {
  bool _hover = false;
  final _imageKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.read(context);
    final c = DayArtColors.of(context);
    final a = widget.art;
    final fav = s.isFavorite(a.id);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: () => OpenFlight.run(
          _imageKey.currentContext ?? context,
          a,
          () => widget.slot == null
              ? s.openArtwork(a.id)
              : s.showSlot(widget.slot!),
          thumb: ResizeImage(
            s.imageFor(a.thumb),
            width: widget.cacheWidth,
            policy: ResizeImagePolicy.fit,
          ),
          tag: widget.tag,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Expanded, not a fixed height: AnimatedPositioned animates the
            // tile height during reflow and the image must follow it. Full
            // width even before the thumbnail decodes (the back flight
            // reads this box).
            Expanded(
              child: SizedBox(
                width: double.infinity,
                child: AnimatedScale(
                  duration: const Duration(milliseconds: 160),
                  scale: _hover ? 1.01 : 1,
                  child: FlightTarget(
                    tag: widget.tag,
                    artId: a.id,
                    child: HungArtwork(
                      key: _imageKey,
                      image: s.imageFor(a.thumb),
                      cacheWidth: widget.cacheWidth,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: _GalleryPageState._captionHeight - 8,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          a.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            height: 20 / 14,
                            color: c.t1,
                          ),
                        ),
                      ),
                      if (fav)
                        DayIcon(
                          DIcon.heart,
                          size: 12,
                          color: c.accent,
                          filled: true,
                        ),
                    ],
                  ),
                  if (widget.slot case final slot?)
                    Text(
                      s.slotLabel(slot),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: DayArtType.monoStyle(12, c.t3),
                    )
                  else
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: a.artist?.isNotEmpty == true
                                ? a.artist
                                : '画家未知',
                          ),
                          if (a.year?.isNotEmpty == true) ...[
                            const TextSpan(text: ' · '),
                            TextSpan(
                              text: a.year,
                              style: DayArtType.monoStyle(12, c.t3),
                            ),
                          ],
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        height: 16 / 12,
                        color: c.t3,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The gallery's ＋ (trailing slot): picks images in Finder and imports them
/// straight away. Folders and the result details stay in 设置 › 导入作品.
class _AddButton extends StatefulWidget {
  const _AddButton();

  static const size = 56.0;

  @override
  State<_AddButton> createState() => _AddButtonState();
}

class _AddButtonState extends State<_AddButton> {
  /// Survives the page being rebuilt (viewer round trips, section changes).
  static final _job = ValueNotifier<ImportJob?>(null);
  static final _note = ValueNotifier<String?>(null);
  static Timer? _noteTimer;

  bool _hover = false;
  bool _down = false;

  static bool _busy(ImportJob? j) =>
      j != null &&
      (j.phase == ImportPhase.scanning || j.phase == ImportPhase.running);

  static void _say(String? text) {
    _noteTimer?.cancel();
    _note.value = text;
    if (text != null) {
      _noteTimer = Timer(const Duration(seconds: 5), () => _note.value = null);
    }
  }

  Future<void> _pick() async {
    if (_busy(_job.value)) return;
    final s = AppScope.read(context);
    _say(null);
    // macOS: one panel for images and folders together; folders are walked
    // recursively and their images recognised from the file header.
    final paths = MacWindow.isMac
        ? await MacWindow.pickImportSources()
        : [
            for (final f in await openFiles(
              acceptedTypeGroups: [
                XTypeGroup(
                  label: '图片',
                  extensions: importExtensions.toList(),
                  uniformTypeIdentifiers: const ['public.image'],
                ),
              ],
              confirmButtonText: '导入',
            ))
              f.path,
          ];
    if (paths.isEmpty || !mounted) return;
    final anyFolder = paths.any(FileSystemEntity.isDirectorySync);
    final j = ImportJob(s, anyFolder ? 'folder' : 'files');
    _job.value = j;
    try {
      await j.scanPaths(paths);
      if (j.candidates.isEmpty) {
        _say('没有可导入的图片');
        return;
      }
      await j.run();
    } finally {
      _job.value = null;
    }
    final parts = [
      for (final (o, label) in const [
        (ImportOutcome.duplicate, '重复'),
        (ImportOutcome.tooSmall, '过小'),
        (ImportOutcome.failed, '无法读取'),
      ])
        if (j.count(o) > 0) '$label ${j.count(o)}',
    ];
    // New tiles are their own confirmation; only skipped files need words.
    if (parts.isNotEmpty) {
      _say(['已导入 ${j.count(ImportOutcome.imported)}', ...parts].join(' · '));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = DayArtColors.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([_job, _note]),
      builder: (context, _) {
        final job = _job.value;
        return ListenableBuilder(
          listenable: job ?? _note,
          builder: (context, _) {
            final busy = _busy(job);
            final total = job?.candidates.length ?? 0;
            final glyph = busy
                ? SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      value: job!.phase == ImportPhase.running && total > 0
                          ? job.processed / total
                          : null,
                      color: c.t1,
                      backgroundColor: c.line,
                    ),
                  )
                : DayIcon(DIcon.plus, size: 24, color: c.t1);
            final button = Tooltip(
              message: '导入图片或文件夹',
              child: MouseRegion(
                cursor: busy
                    ? SystemMouseCursors.basic
                    : SystemMouseCursors.click,
                onEnter: (_) => setState(() => _hover = true),
                onExit: (_) => setState(() => _hover = false),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (_) => setState(() => _down = true),
                  onTapUp: (_) => setState(() => _down = false),
                  onTapCancel: () => setState(() => _down = false),
                  onTap: busy ? null : _pick,
                  child: AnimatedScale(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutBack,
                    scale: _down && !busy ? 0.92 : (_hover && !busy ? 1.06 : 1),
                    child: SizedBox.square(
                      dimension: _AddButton.size,
                      child: NativeGlass(
                        radius: _AddButton.size / 2,
                        child: Center(child: glyph),
                      ),
                    ),
                  ),
                ),
              ),
            );
            final note = _note.value;
            return Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                button,
                if (note != null)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Text(
                      note,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        height: 16 / 12,
                        color: c.t3,
                      ),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}

/// Notes list.
class NotesPage extends StatelessWidget {
  const NotesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = DayArtColors.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(32, 44, 32, 48),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text('笔记', style: DayArtType.serifStyle(28, 32, c.t1)),
            const SizedBox(width: 12),
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '${s.notes.length} 条',
                style: DayArtType.monoStyle(12, c.t3),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        if (s.notes.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 80),
            child: Center(
              child: Text(
                '还没有笔记。在赏画页点「写笔记」。',
                style: TextStyle(fontSize: 13, color: c.t3),
              ),
            ),
          ),
        for (final n in s.notes)
          if (s.byId(n.artworkId) case final art?)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () => OpenFlight.run(
                    GlobalObjectKey(art).currentContext ?? context,
                    art,
                    () => s.openArtwork(art.id),
                    thumb: ResizeImage(
                      s.imageFor(art.thumb),
                      width: 200,
                      policy: ResizeImagePolicy.fit,
                    ),
                  ),
                  child: DayCard(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          key: GlobalObjectKey(art),
                          width: 96,
                          height: 96 / art.thumb.aspect.clamp(0.6, 2.0),
                          child: FlightTarget(
                            tag: art.id,
                            artId: art.id,
                            child: HungArtwork(
                              image: s.imageFor(art.thumb),
                              cacheWidth: 200,
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      art.title,
                                      style: DayArtType.serifStyle(
                                        17,
                                        24,
                                        c.t1,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    formatTimestamp(n.updatedAt),
                                    style: DayArtType.monoStyle(12, c.t3),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                n.body,
                                style: TextStyle(
                                  fontSize: 13,
                                  height: 20 / 13,
                                  color: c.t2,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
      ],
    );
  }
}
