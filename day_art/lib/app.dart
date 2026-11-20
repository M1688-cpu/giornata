// App root: theme, macOS menu bar with shortcuts, shell + daily intro.

import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'data/app_state.dart';
import 'data/models.dart';
import 'platform/mac_window.dart';
import 'theme/tokens.dart';
import 'ui/info_pane.dart';
import 'ui/intro.dart';
import 'ui/launch_glass.dart';
import 'ui/pages.dart';
import 'ui/pane_controller.dart';
import 'ui/shell.dart';
import 'ui/viewer.dart';
import 'ui/widgets.dart';

class DayArtApp extends StatefulWidget {
  const DayArtApp({super.key, required this.state, this.launch = LaunchKind.none});
  final AppState state;

  /// What this cold start plays (decided in main.dart).
  final LaunchKind launch;

  @override
  State<DayArtApp> createState() => _DayArtAppState();
}

class _DayArtAppState extends State<DayArtApp> {
  late final panes = PaneLayoutController(widget.state.prefs);
  final _navKey = GlobalKey<NavigatorState>();
  final _searchFocus = FocusNode();

  AppState get s => widget.state;

  /// Decided once per cold start (intro plan §2.2): later changes to the
  /// mode or to `intro_last_shown_date` apply to the next launch.
  bool get _introAtLaunch => widget.launch == LaunchKind.intro;

  @override
  void initState() {
    super.initState();
    MacWindow.state.addListener(_onWindow);
    if (_introAtLaunch) IntroPage.prepare();
    IntroPage.visible.addListener(_onIntro);
    _onIntro();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  /// The shell may not be built under the opaque intro route, so the app
  /// hides the native toolbar itself while the intro is up.
  void _onIntro() {
    if (IntroPage.visible.value) MacWindow.sendToolbar(const {'visible': false});
  }

  @override
  void dispose() {
    MacWindow.state.removeListener(_onWindow);
    IntroPage.visible.removeListener(_onIntro);
    HardwareKeyboard.instance.removeHandler(_onKey);
    panes.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _onWindow() => panes.setFullScreen(MacWindow.state.value.fullScreen);

  bool get _reduceMotion => ui.PlatformDispatcher.instance.accessibilityFeatures.disableAnimations;

  void _replayIntro() {
    final art = s.currentArtwork;
    if (art == null) return;
    s.showToday();
    IntroPage.prepare();
    _navKey.currentState?.push(introRouteFor(art, reduceMotion: _reduceMotion));
  }

  /// Giornata › 设置… (⌘,): the settings page, scrolled to 每日一画.
  void _openSettings() {
    s.go(Section.settings);
    SettingsPage.reveal(SettingsAnchor.intro);
  }

  /// 文件 › 搜索 (⌘F, as in Finder and Notes). A post-frame callback alone
  /// never ran when the sidebar was already open: nothing scheduled a frame,
  /// so the field only took focus after the next unrelated repaint.
  void _focusSearch() {
    if (IntroPage.visible.value) return;
    if (!panes.sidebarExpanded) panes.toggleSidebar();
    WidgetsBinding.instance.addPostFrameCallback((_) => _searchFocus.requestFocus());
    WidgetsBinding.instance.scheduleFrame();
  }

  static const _searchKey = SingleActivator(LogicalKeyboardKey.keyF, meta: true);

  /// Backstop for ⌘F when the menu item does not take the key equivalent
  /// (it normally does, and then this never sees the event).
  bool _onKey(KeyEvent e) {
    if (e is! KeyDownEvent || !MacWindow.isMac) return false;
    if (!_searchKey.accepts(e, HardwareKeyboard.instance)) return false;
    _focusSearch();
    return true;
  }

  void _prevSlot() {
    if (s.previousSlot case final k?) s.showSlot(k);
  }

  void _nextSlot() {
    if (s.nextSlot case final k?) s.showSlot(k);
  }

  Route<void> _shellRoute() => PageRouteBuilder<void>(
        settings: const RouteSettings(name: '/'),
        pageBuilder: (_, _, _) =>
            Shell(searchFocus: _searchFocus, onReplayIntro: _replayIntro, onPreviewLaunch: LaunchGlass.preview),
        transitionDuration: Duration.zero,
      );

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: s,
      child: PaneScope(
        controller: panes,
        child: ListenableBuilder(
          listenable: s,
          builder: (context, _) => _menuBar(
            child: MaterialApp(
              title: 'Giornata',
              debugShowCheckedModeBanner: false,
              navigatorKey: _navKey,
              theme: buildTheme(s.palette),
              themeAnimationDuration: const Duration(milliseconds: 200),
              // Gives every route a DefaultTextStyle and ink surface.
              builder: (context, child) => Material(
                type: MaterialType.transparency,
                child: LaunchGlassOverlay(kind: widget.launch, child: child!),
              ),
              onGenerateRoute: (_) => _shellRoute(),
              onGenerateInitialRoutes: (_) {
                final today = s.currentArtwork;
                return [
                  _shellRoute(),
                  if (_introAtLaunch && today != null) introRouteFor(today, reduceMotion: _reduceMotion),
                ];
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _menuBar({required Widget child}) {
    if (!MacWindow.isMac) return child;
    final art = s.viewerArtwork;
    PlatformMenuItem item(String label, MenuSerializableShortcut? shortcut, VoidCallback? onSelected) =>
        PlatformMenuItem(label: label, shortcut: shortcut, onSelected: onSelected);
    final ctx = _navKey.currentContext;
    final hourly = s.rotation.unit == RotationUnit.hour;
    final onToday = s.section == Section.today && s.openedArtworkId == null;

    return PlatformMenuBar(
      menus: [
        PlatformMenu(label: 'Giornata', menus: [
          const PlatformMenuItemGroup(members: [
            PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.about),
          ]),
          PlatformMenuItemGroup(members: [
            item('设置…', const SingleActivator(LogicalKeyboardKey.comma, meta: true), _openSettings),
          ]),
          const PlatformMenuItemGroup(members: [
            PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.servicesSubmenu),
          ]),
          const PlatformMenuItemGroup(members: [
            PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.hide),
            PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.hideOtherApplications),
            PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.showAllApplications),
          ]),
          const PlatformMenuItemGroup(members: [
            PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.quit),
          ]),
        ]),
        PlatformMenu(label: '文件', menus: [
          item('导入作品…', const SingleActivator(LogicalKeyboardKey.keyI, meta: true, shift: true),
              () => SettingsPage.open(s, SettingsAnchor.import)),
          item('搜索', _searchKey, _focusSearch),
        ]),
        PlatformMenu(label: '显示', menus: [
          PlatformMenuItemGroup(members: [
            item('切换侧栏', const SingleActivator(LogicalKeyboardKey.keyS, meta: true, control: true),
                panes.toggleSidebar),
            item('切换介绍栏', const SingleActivator(LogicalKeyboardKey.keyI, meta: true, alt: true),
                art == null ? null : panes.toggleInfo),
          ]),
          PlatformMenuItemGroup(members: [
            item('放大', const SingleActivator(LogicalKeyboardKey.equal, meta: true),
                art == null ? null : ViewerCommands.zoomIn),
            item('缩小', const SingleActivator(LogicalKeyboardKey.minus, meta: true),
                art == null ? null : ViewerCommands.zoomOut),
            item('适合 / 100%', const SingleActivator(LogicalKeyboardKey.digit0, meta: true),
                art == null ? null : ViewerCommands.toggleFit),
          ]),
          PlatformMenuItemGroup(members: [
            item('进入全屏', const SingleActivator(LogicalKeyboardKey.keyF, meta: true, control: true),
                MacWindow.toggleFullScreen),
          ]),
        ]),
        PlatformMenu(label: '画作', menus: [
          PlatformMenuItemGroup(members: [
            item('今日一画', const SingleActivator(LogicalKeyboardKey.keyT, meta: true), s.showToday),
            item(hourly ? '上一幅' : '前一天', const SingleActivator(LogicalKeyboardKey.arrowLeft, meta: true),
                onToday && s.previousSlot != null ? _prevSlot : null),
            item(hourly ? '下一幅' : '后一天', const SingleActivator(LogicalKeyboardKey.arrowRight, meta: true),
                onToday && s.nextSlot != null ? _nextSlot : null),
          ]),
          PlatformMenuItemGroup(members: [
            item(art != null && s.isFavorite(art.id) ? '取消收藏' : '收藏',
                const SingleActivator(LogicalKeyboardKey.keyD, meta: true),
                art == null ? null : () => s.toggleFavorite(art.id)),
            item('写笔记…', const SingleActivator(LogicalKeyboardKey.keyN, meta: true),
                art == null || ctx == null ? null : () => showNoteEditor(_navKey.currentContext!, art.id)),
          ]),
          PlatformMenuItemGroup(members: [
            item('重播开场', null, _replayIntro),
          ]),
        ]),
        const PlatformMenu(label: '窗口', menus: [
          PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.minimizeWindow),
          PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.zoomWindow),
        ]),
      ],
      child: child,
    );
  }
}
