// The wall toolbar (plan §5): one description, two renderers.
//
// - macOS: a native NSToolbar (macos/Runner/MainFlutterWindow.swift,
//   DayArtToolbar). macOS 27 draws its items as Liquid Glass. This widget
//   renders nothing and only pushes the spec over the channel.
// - Elsewhere (Android tablet, later): the same spec drawn with the Flutter
//   glass in glass.dart.
//
// Callers build a ToolbarSpec and handle actions by name; they never know
// which renderer is active.

import 'dart:convert';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../platform/mac_window.dart';
import '../theme/tokens.dart';
import 'glass.dart';
import 'icons.dart';
import 'widgets.dart';

enum ToolbarMode { page, today, opened }

class ToolbarMenuItem {
  const ToolbarMenuItem(this.id, this.title, {this.symbol, this.icon, this.enabled = true});
  const ToolbarMenuItem.separator()
      : id = '',
        title = '',
        symbol = null,
        icon = null,
        enabled = false;

  final String id;
  final String title;

  /// SF Symbol name for the native menu.
  final String? symbol;

  /// Icon for the Flutter popover.
  final DIcon? icon;
  final bool enabled;
  bool get isSeparator => id.isEmpty;

  Map<String, Object?> toMap() => isSeparator
      ? {'separator': true}
      : {'id': id, 'title': title, 'symbol': symbol, 'enabled': enabled};
}

class ToolbarSpec {
  const ToolbarSpec({
    required this.mode,
    this.visible = true,
    this.leadingX = 0,
    this.trailingInset = 0,
    this.sidebarExpanded = true,
    this.infoExpanded = true,
    this.dateLabel = '',
    this.canPrev = false,
    this.canNext = false,
    this.backLabel = '',
    this.zoomLabel = '适合',
    this.canZoomIn = false,
    this.canZoomOut = false,
    this.favorite = false,
    this.fullScreen = false,
    this.overArtwork = false,
    this.moreItems = const [],
    required this.colors,
  });

  final ToolbarMode mode;
  final bool visible;

  /// Window x where the wall's first group should start (0: right after the
  /// sidebar toggle).
  final double leadingX;

  /// Width of the inline info pane on the right (0 when collapsed).
  final double trailingInset;
  final bool sidebarExpanded;
  final bool infoExpanded;
  final String dateLabel;
  final bool canPrev;
  final bool canNext;
  final String backLabel;
  final String zoomLabel;
  final bool canZoomIn;
  final bool canZoomOut;
  final bool favorite;
  final bool fullScreen;

  /// Zoomed artwork runs under the toolbar: Flutter glass turns more opaque.
  final bool overArtwork;
  final List<ToolbarMenuItem> moreItems;
  final DayArtColors colors;

  bool get isViewer => mode != ToolbarMode.page;

  Map<String, Object?> toMap() => {
        'mode': mode.name,
        'visible': visible,
        'leadingX': leadingX,
        'trailingInset': trailingInset,
        'sidebarExpanded': sidebarExpanded,
        'infoExpanded': infoExpanded,
        'dateLabel': dateLabel,
        'canPrev': canPrev,
        'canNext': canNext,
        'backLabel': backLabel,
        'zoomLabel': zoomLabel,
        'canZoomIn': canZoomIn,
        'canZoomOut': canZoomOut,
        'favorite': favorite,
        'fullScreen': fullScreen,
        'dark': colors.brightness == Brightness.dark,
        'accent': colors.accent.toARGB32(),
        'background': colors.bg.toARGB32(),
        'moreItems': [for (final m in moreItems) m.toMap()],
      };
}

/// `date` carries the anchor rect for the calendar popover.
typedef ToolbarActionHandler = void Function(String action, {Rect? anchor});

class WallToolbar extends StatelessWidget {
  const WallToolbar({super.key, required this.spec, required this.onAction});
  final ToolbarSpec spec;
  final ToolbarActionHandler onAction;

  @override
  Widget build(BuildContext context) {
    if (MacWindow.isMac) {
      NativeToolbar.push(spec, onAction);
      return const SizedBox.shrink();
    }
    return _FlutterGlassToolbar(spec: spec, onAction: onAction);
  }
}

/// Pushes specs to the native toolbar (deduplicated, once per frame).
class NativeToolbar {
  NativeToolbar._();
  static ToolbarActionHandler? _handler;
  static Map<String, Object?>? _pending;
  static String? _lastSent;
  static bool _scheduled = false;

  static void push(ToolbarSpec spec, ToolbarActionHandler handler) {
    _handler = handler;
    _pending = spec.toMap();
    if (_scheduled) return;
    _scheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      final map = _pending!;
      final encoded = jsonEncode(map);
      if (encoded == _lastSent) return;
      _lastSent = encoded;
      MacWindow.sendToolbar(map);
    });
  }

  /// Called by MacWindow for `toolbarAction`.
  static void handle(Map<Object?, Object?> args) {
    final action = args['action'] as String?;
    if (action == null) return;
    Rect? anchor;
    if (args['anchor'] case final Map a when a.isNotEmpty) {
      anchor = Rect.fromLTWH((a['x'] as num).toDouble(), (a['y'] as num).toDouble(),
          (a['w'] as num).toDouble(), (a['h'] as num).toDouble());
    }
    _handler?.call(action, anchor: anchor);
  }
}

/// Flutter-drawn renderer (non-Mac). Positioned by the caller over the wall.
class _FlutterGlassToolbar extends StatelessWidget {
  _FlutterGlassToolbar({required this.spec, required this.onAction});
  final ToolbarSpec spec;
  final ToolbarActionHandler onAction;
  final _dateKey = GlobalKey();
  final _moreKey = GlobalKey();

  Rect _rectOf(GlobalKey k) {
    final box = k.currentContext!.findRenderObject()! as RenderBox;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  @override
  Widget build(BuildContext context) {
    if (!spec.visible) return const SizedBox.shrink();
    final c = spec.colors;
    final o = spec.overArtwork;
    VoidCallback act(String a) => () => onAction(a);

    final sidebar = GlassButtonGroup(opaque: o, children: [
      GlassIconButton(
        icon: DIcon.sidebar,
        tooltip: spec.sidebarExpanded ? '收起侧栏' : '显示侧栏',
        onPressed: act('sidebar'),
      ),
    ]);
    if (!spec.isViewer) return Row(children: [sidebar]);

    final nav = spec.mode == ToolbarMode.today
        ? GlassButtonGroup(opaque: o, children: [
            GlassIconButton(icon: DIcon.left, tooltip: '前一天', onPressed: spec.canPrev ? act('prev') : null),
            KeyedSubtree(
              key: _dateKey,
              child: GlassLabelButton(
                label: spec.dateLabel,
                emphasis: true,
                tooltip: '选择日期',
                onPressed: () => onAction('date', anchor: _rectOf(_dateKey)),
              ),
            ),
            GlassIconButton(icon: DIcon.right, tooltip: '后一天', onPressed: spec.canNext ? act('next') : null),
          ])
        : GlassButtonGroup(opaque: o, children: [
            GlassIconButton(icon: DIcon.back, tooltip: '返回', onPressed: act('back')),
            GlassLabelButton(label: spec.backLabel, emphasis: true, onPressed: act('back')),
          ]);

    return Row(children: [
      sidebar,
      const SizedBox(width: 8),
      Flexible(child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: nav)),
      const Spacer(),
      GlassButtonGroup(opaque: o, children: [
        GlassIconButton(icon: DIcon.minus, tooltip: '缩小', onPressed: spec.canZoomOut ? act('zoomOut') : null),
        GlassLabelButton(label: spec.zoomLabel, mono: true, minWidth: 56, tooltip: '适合 / 100%', onPressed: act('zoom')),
        GlassIconButton(icon: DIcon.plus, tooltip: '放大', onPressed: spec.canZoomIn ? act('zoomIn') : null),
      ]),
      const SizedBox(width: 8),
      GlassButtonGroup(opaque: o, children: [
        GlassIconButton(
          icon: DIcon.heart,
          tooltip: spec.favorite ? '取消收藏' : '收藏',
          color: c.accent,
          filled: spec.favorite,
          onPressed: act('favorite'),
        ),
        GlassIconButton(icon: DIcon.max, tooltip: spec.fullScreen ? '退出全屏' : '全屏', onPressed: act('fullScreen')),
      ]),
      const SizedBox(width: 8),
      GlassButtonGroup(opaque: o, children: [
        GlassIconButton(icon: DIcon.panel, tooltip: spec.infoExpanded ? '收起介绍' : '显示介绍', onPressed: act('info')),
        KeyedSubtree(
          key: _moreKey,
          child: GlassIconButton(
            icon: DIcon.more,
            tooltip: '更多',
            onPressed: () => showPopover<void>(
              context: context,
              anchor: _rectOf(_moreKey),
              width: 220,
              alignRight: true,
              builder: (ctx) => Padding(
                padding: const EdgeInsets.all(6),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  for (final m in spec.moreItems)
                    if (m.isSeparator)
                      Divider(height: 9, color: c.line)
                    else
                      PopoverItem(
                        icon: m.icon,
                        label: m.title,
                        onTap: m.enabled
                            ? () {
                                Navigator.of(ctx).pop();
                                onAction('more:${m.id}');
                              }
                            : null,
                      ),
                ]),
              ),
            ),
          ),
        ),
      ]),
    ]);
  }
}
