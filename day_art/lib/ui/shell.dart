// Three-pane shell: sidebar | wall | info (Set A Mac, plan §4).

import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../platform/mac_window.dart';
import '../theme/tokens.dart';
import '../data/models.dart';
import 'calendar.dart';
import 'gallery.dart';
import 'icons.dart';
import 'info_pane.dart';
import 'intro.dart';
import 'launch_glass.dart';
import 'open_flight.dart';
import 'pages.dart';
import 'pane_controller.dart';
import 'sidebar.dart';
import 'viewer.dart';
import 'wall_toolbar.dart';
import 'widgets.dart';

class Shell extends StatefulWidget {
  const Shell({super.key, required this.searchFocus, required this.onReplayIntro, this.onPreviewLaunch});
  final FocusNode searchFocus;
  final VoidCallback onReplayIntro;
  final VoidCallback? onPreviewLaunch;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  static const _curve = Curves.easeOutCubic;
  final _sidebarKey = GlobalKey();

  /// Last artwork in the viewer: the info pane keeps showing its label while
  /// it slides away after the viewer closes.
  Artwork? _lastViewerArt;

  /// Artwork of the inline info pane on the previous build.
  Artwork? _inlineArt;

  /// Copy of the inline info pane sliding out over a list page (see build).
  Artwork? _exitArt;
  int _exitSerial = 0;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final panes = PaneScope.of(context);
    final c = DayArtColors.of(context);
    final viewerArt = s.viewerArtwork;
    const dur = PaneLayoutController.animation;

    return LayoutBuilder(builder: (context, box) {
      panes.updateWidth(box.maxWidth);
      final showInfo = viewerArt != null;
      final sidebarInline = panes.sidebarExpanded && !panes.sidebarOverlay;
      final infoInline = showInfo && panes.infoExpanded && !panes.infoOverlay;
      final sidebarFloating = panes.sidebarExpanded && panes.sidebarOverlay;
      final infoFloating = showInfo && panes.infoExpanded && panes.infoOverlay;

      // Leaving the viewer with the info pane inline: the inline pane goes at
      // once, so the list page lays out at its final width from the first
      // frame (no reflow while the pane closes), and a copy of the pane
      // slides out over it.
      if (!showInfo && _inlineArt != null) {
        _exitArt = _inlineArt;
        _exitSerial++;
      }
      _inlineArt = infoInline ? viewerArt : null;
      if (viewerArt != null) _lastViewerArt = viewerArt;

      // During the intro exit both panes slide in 24 pt and fade (§5.1).
      final sidebar = _IntroReveal(dx: -24, child: Sidebar(key: _sidebarKey, searchFocus: widget.searchFocus));
      final info = _IntroReveal(dx: 24, child: InfoPane(artwork: viewerArt ?? _lastViewerArt));

      return ColoredBox(
        color: c.bg,
        child: Stack(children: [
          Row(children: [
            _AnimatedPane(
              width: sidebarInline ? DayArtSizes.sidebarWidth : 0,
              fullWidth: DayArtSizes.sidebarWidth,
              alignment: Alignment.centerRight,
              child: panes.sidebarOverlay ? const SizedBox() : sidebar,
            ),
            Expanded(child: ClipRect(child: _content(context, s))),
            _AnimatedPane(
              width: infoInline ? DayArtSizes.infoWidth : 0,
              fullWidth: DayArtSizes.infoWidth,
              alignment: Alignment.centerLeft,
              animate: showInfo,
              child: panes.infoOverlay ? const SizedBox() : info,
            ),
          ]),
          if (_exitArt case final art?)
            _InfoExit(
              key: ValueKey(_exitSerial),
              onDone: () => setState(() => _exitArt = null),
              child: InfoPane(artwork: art),
            ),

          // Scrim that closes overlay panes.
          if (sidebarFloating || infoFloating)
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: panes.collapseOverlays,
                child: const ColoredBox(color: Color(0x0A000000)),
              ),
            ),

          // Overlay panes (do not squeeze the wall).
          AnimatedPositioned(
            duration: dur,
            curve: _curve,
            top: 0,
            bottom: 0,
            left: sidebarFloating ? 0 : -DayArtSizes.sidebarWidth - 32,
            width: DayArtSizes.sidebarWidth,
            child: _OverlayFrame(visible: sidebarFloating, child: panes.sidebarOverlay ? sidebar : const SizedBox()),
          ),
          AnimatedPositioned(
            duration: dur,
            curve: _curve,
            top: 0,
            bottom: 0,
            right: infoFloating ? 0 : -DayArtSizes.infoWidth - 32,
            width: DayArtSizes.infoWidth,
            child: _OverlayFrame(visible: infoFloating, child: panes.infoOverlay ? info : const SizedBox()),
          ),

          // Wall toolbar: native NSToolbar on macOS (renders nothing here),
          // Flutter glass elsewhere.
          Positioned(
            left: sidebarInline
                ? DayArtSizes.sidebarWidth + 16
                : (MacWindow.state.value.fullScreen ? 16 : DayArtSizes.trafficLightInset),
            right: (infoInline ? DayArtSizes.infoWidth : 0) + 16,
            top: 16,
            child: ValueListenableBuilder(
              valueListenable: ViewerStatus.current,
              // Hidden under the intro and the launch glass (§4.4, §5.1).
              builder: (context, status, _) => ListenableBuilder(
                listenable: Listenable.merge([IntroPage.visible, LaunchGlass.active]),
                builder: (context, _) => WallToolbar(
                  spec: _spec(context, s, panes, status,
                      sidebarInline: sidebarInline,
                      infoInline: infoInline,
                      introVisible: IntroPage.visible.value || LaunchGlass.active.value),
                  onAction: (a, {anchor}) => _onAction(context, a, anchor),
                ),
              ),
            ),
          ),
        ]),
      );
    });
  }

  ToolbarSpec _spec(BuildContext context, AppState s, PaneLayoutController panes, ViewerStatus? status,
      {required bool sidebarInline, required bool infoInline, required bool introVisible}) {
    final art = s.viewerArtwork;
    final mode = art == null
        ? ToolbarMode.page
        : (s.openedArtworkId == null ? ToolbarMode.today : ToolbarMode.opened);
    final original = art?.assets[AssetVariant.original];
    return ToolbarSpec(
      mode: mode,
      visible: !introVisible,
      leadingX: sidebarInline ? DayArtSizes.sidebarWidth + 16 : 0,
      trailingInset: infoInline ? DayArtSizes.infoWidth : 0,
      sidebarExpanded: panes.sidebarExpanded,
      infoExpanded: panes.infoExpanded,
      dateLabel: s.slotLabel(s.viewSlot),
      canPrev: s.previousSlot != null,
      canNext: s.nextSlot != null,
      backLabel: switch (s.section) {
        Section.favorites => '收藏',
        Section.history => '足迹',
        Section.notes => '笔记',
        _ => '画廊',
      },
      zoomLabel: status?.zoomLabel ?? '适合',
      canZoomIn: status?.canZoomIn ?? false,
      canZoomOut: status?.canZoomOut ?? false,
      overArtwork: status?.overArtwork ?? false,
      favorite: art != null && s.isFavorite(art.id),
      fullScreen: MacWindow.state.value.fullScreen,
      colors: DayArtColors.of(context),
      moreItems: [
        const ToolbarMenuItem('note', '写笔记', symbol: 'square.and.pencil', icon: DIcon.note),
        const ToolbarMenuItem('source', '来源说明', symbol: 'info.circle', icon: DIcon.info),
        ToolbarMenuItem('reveal', '在访达中显示',
            symbol: 'folder', icon: DIcon.folder, enabled: art?.isUserImport == true && original != null),
        if (art?.isUserImport == true) ...[
          const ToolbarMenuItem.separator(),
          const ToolbarMenuItem('remove', '从画廊移除…', symbol: 'trash', icon: DIcon.trash),
        ],
      ],
    );
  }

  void _onAction(BuildContext context, String action, Rect? anchor) {
    final s = AppScope.read(context);
    final panes = PaneScope.of(context);
    final art = s.viewerArtwork;
    switch (action) {
      case 'sidebar':
        panes.toggleSidebar();
      case 'info':
        panes.toggleInfo();
      case 'back':
        OpenFlight.back(context, s.closeArtwork);
      case 'prev':
        if (s.previousSlot case final k?) s.showSlot(k);
      case 'next':
        if (s.nextSlot case final k?) s.showSlot(k);
      case 'date':
        _openCalendar(context, anchor ?? const Rect.fromLTWH(300, 0, 120, 48));
      case 'zoomOut':
        ViewerCommands.zoomOut();
      case 'zoom':
        ViewerCommands.toggleFit();
      case 'zoomIn':
        ViewerCommands.zoomIn();
      case 'favorite':
        if (art != null) s.toggleFavorite(art.id);
      case 'fullScreen':
        MacWindow.toggleFullScreen();
      case 'more:note':
        if (art != null) showNoteEditor(context, art.id);
      case 'more:source':
        if (art != null) showSourceInfo(context, art);
      case 'more:reveal':
        final original = art?.assets[AssetVariant.original];
        if (original != null) MacWindow.revealInFinder(s.absolutePathFor(original)!);
      case 'more:remove':
        if (art != null) showRemoveDialog(context, art);
    }
  }

  void _openCalendar(BuildContext context, Rect anchor) {
    final s = AppScope.read(context);
    showPopover<void>(
      context: context,
      anchor: anchor,
      width: 296,
      builder: (ctx) => CalendarPopover(
        initialMonth: parseDayKey(s.viewSlot),
        slotsPerDay: s.artworksPerDay,
        selected: parseDayKey(s.viewSlot),
        today: s.today,
        onPick: (d) {
          Navigator.of(ctx).pop();
          // The day's first slot (§3.2).
          final key = dayKey(d);
          s.showSlot(s.assignedSlots.firstWhere((k) => slotDayKey(k) == key, orElse: () => key));
        },
      ),
    );
  }

  Widget _content(BuildContext context, AppState s) {
    final c = DayArtColors.of(context);
    final art = s.viewerArtwork;
    if (art != null) {
      return ViewerPage(key: const ValueKey('viewer'), artwork: art);
    }
    return switch (s.section) {
      Section.today => Center(
          child: Text('今天还没有分配作品。先导入一些作品吧。', style: TextStyle(fontSize: 13, color: c.t3)),
        ),
      Section.gallery || Section.favorites || Section.history =>
        GalleryPage(key: ValueKey(s.section), section: s.section),
      Section.notes => const NotesPage(),
      Section.settings => SettingsPage(onReplayIntro: widget.onReplayIntro, onPreviewLaunch: widget.onPreviewLaunch),
    };
  }
}

/// Pane reveal driven by the intro exit: offset [dx] and transparent at 0.
class _IntroReveal extends StatelessWidget {
  const _IntroReveal({required this.dx, required this.child});
  final double dx;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double>(
        valueListenable: IntroStage.panes,
        child: child,
        builder: (context, q, child) => q >= 1
            ? child!
            : Opacity(opacity: q, child: Transform.translate(offset: Offset(dx * (1 - q), 0), child: child)),
      );
}

/// Width-animated inline pane; the child keeps its full width so its content
/// does not reflow during the animation.
class _AnimatedPane extends StatelessWidget {
  const _AnimatedPane({
    required this.width,
    required this.fullWidth,
    required this.alignment,
    required this.child,
    this.animate = true,
  });
  final double width;
  final double fullWidth;
  final Alignment alignment;
  final Widget child;

  /// False jumps to [width] at once.
  final bool animate;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: animate ? PaneLayoutController.animation : Duration.zero,
        curve: Curves.easeOutCubic,
        width: width,
        child: ClipRect(
          child: OverflowBox(
            alignment: alignment,
            minWidth: fullWidth,
            maxWidth: fullWidth,
            child: child,
          ),
        ),
      );
}

/// The inline info pane leaving with the viewer: slides out to the right
/// over the list page, which already has the full width.
class _InfoExit extends StatefulWidget {
  const _InfoExit({super.key, required this.child, required this.onDone});
  final Widget child;
  final VoidCallback onDone;

  @override
  State<_InfoExit> createState() => _InfoExitState();
}

class _InfoExitState extends State<_InfoExit> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: PaneLayoutController.animation)
    ..addStatusListener((st) {
      if (st == AnimationStatus.completed) widget.onDone();
    })
    ..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Positioned(
        top: 0,
        bottom: 0,
        right: 0,
        width: DayArtSizes.infoWidth,
        child: IgnorePointer(
          child: ClipRect(
            child: SlideTransition(
              position: Tween(begin: Offset.zero, end: const Offset(1, 0))
                  .animate(CurvedAnimation(parent: _c, curve: Curves.easeOutCubic)),
              child: widget.child,
            ),
          ),
        ),
      );
}

class _OverlayFrame extends StatelessWidget {
  const _OverlayFrame({required this.visible, required this.child});
  final bool visible;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = DayArtColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.bg,
        boxShadow: visible
            ? const [BoxShadow(color: Color(0x29000000), blurRadius: 32, offset: Offset(0, 8))]
            : const [],
      ),
      child: child,
    );
  }
}
