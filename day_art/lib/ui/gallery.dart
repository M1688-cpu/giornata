// Gallery, favorites and history: justified rows, never cropped (R7).

import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../data/models.dart';
import '../data/samples.dart';
import '../gallery/justified_layout.dart';
import '../platform/mac_window.dart';
import '../theme/tokens.dart';
import 'icons.dart';
import 'pages.dart';
import 'widgets.dart';

enum GalleryFilter { all, samples, imports, favorites }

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
  final _scroll = ScrollController();
  double _layoutWidth = 0;

  static const _captionHeight = 52.0;
  static const _hPad = 32.0;
  static const _header = 120.0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() => setState(() {}));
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
        list = switch (_filter) {
          GalleryFilter.all => list,
          GalleryFilter.samples => list.where((a) => !a.isUserImport),
          GalleryFilter.imports => list.where((a) => a.isUserImport),
          GalleryFilter.favorites => list.where((a) => s.isFavorite(a.id)),
        };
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
    Section.history => '历史',
    _ => '画库',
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
        final layout = computeJustifiedLayout(
          [for (final e in items) e.art.thumb.aspect],
          JustifiedLayoutConfig(
            width: _layoutWidth,
            captionHeight: _captionHeight,
            rowGap: 8,
            devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
          ),
          wantPlaceholder:
              widget.section == Section.gallery &&
              _filter != GalleryFilter.favorites &&
              s.searchQuery.isEmpty,
        );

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
                        child: Row(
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
                                  onTap: () => setState(() => _history = v),
                                ),
                              ],
                            if (widget.section == Section.gallery)
                              for (final f in GalleryFilter.values) ...[
                                const SizedBox(width: 4),
                                DayChip(
                                  label: switch (f) {
                                    GalleryFilter.all => '全部',
                                    GalleryFilter.samples => '样本',
                                    GalleryFilter.imports => '我导入的',
                                    GalleryFilter.favorites => '已收藏',
                                  },
                                  selected: _filter == f,
                                  onTap: () => setState(() => _filter = f),
                                ),
                              ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (items.isEmpty && layout.placeholder == null)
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
                        height: layout.totalHeight,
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
                                    cacheWidth: (t.rect.width * dpr).round(),
                                  ),
                                ),
                            if (layout.placeholder case final p?)
                              AnimatedPositioned(
                                key: const ValueKey('placeholder'),
                                duration: const Duration(milliseconds: 250),
                                curve: Curves.easeOutCubic,
                                left: p.left,
                                top: p.top,
                                width: p.width,
                                height: p.height,
                                child: _Placeholder(count: s.artworks.length),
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

class _Tile extends StatefulWidget {
  const _Tile({required this.art, this.slot, required this.cacheWidth});
  final Artwork art;

  /// Daily history: the slot this tile opens, shown in the caption.
  final String? slot;
  final int cacheWidth;

  @override
  State<_Tile> createState() => _TileState();
}

class _TileState extends State<_Tile> {
  bool _hover = false;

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
        onTap: () => widget.slot == null
            ? s.openArtwork(a.id)
            : s.showSlot(widget.slot!),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Expanded, not a fixed height: AnimatedPositioned animates the
            // tile height during reflow and the image must follow it.
            Expanded(
              child: AnimatedScale(
                duration: const Duration(milliseconds: 160),
                scale: _hover ? 1.01 : 1,
                child: HungArtwork(
                  image: s.imageFor(a.thumb),
                  cacheWidth: widget.cacheWidth,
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

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final c = DayArtColors.of(context);
    final s = AppScope.read(context);
    return DashedContainer(
      onTap: () => SettingsPage.open(s, SettingsAnchor.import),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              samplePackLabel.replaceAll('样本包', '内容包'),
              style: TextStyle(fontSize: 13, color: c.t2),
            ),
            const SizedBox(height: 4),
            Text(
              '$count 幅作品。导入更多作品后显示在这里',
              style: TextStyle(fontSize: 13, color: c.t3),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                DayIcon(DIcon.folder, size: 16, color: c.t2),
                const SizedBox(width: 6),
                Text(
                  '导入作品',
                  style: TextStyle(
                    fontSize: 13,
                    color: c.t2,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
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
                  onTap: () => s.openArtwork(art.id),
                  child: DayCard(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 96,
                          height: 96 / art.thumb.aspect.clamp(0.6, 2.0),
                          child: HungArtwork(
                            image: s.imageFor(art.thumb),
                            cacheWidth: 200,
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
