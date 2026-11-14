// Launch animation when no intro plays (intro plan §4, D5).
//
// The window opens as frosted glass showing the blurred desktop (native
// NSVisualEffectView behind a transparent Flutter view, see
// MainFlutterWindow.swift). The word mark fades in, the visible panes
// condense out of the glass as outlined sheets, the tint turns solid and the
// interface cross-fades from a σ = 8 blurred snapshot to itself. 1.2 s,
// cubic-bezier(.22,1,.36,1); a tap or key jumps to the end in 150 ms.
// Light or dark follows the app palette, not the system appearance.

import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../data/models.dart';
import '../platform/mac_window.dart';
import '../theme/tokens.dart';
import 'widgets.dart';

/// What a cold start plays (§7).
enum LaunchKind {
  /// The intro (§1).
  intro,

  /// The frosted-glass launch animation (§4).
  glass,

  /// 200 ms fade on an opaque window: reduce motion, reduce transparency or
  /// increase contrast (§4.3 degradation).
  fade,

  /// Straight to the last page.
  none;

  /// §2.2 / §4.1: intro and launch animation are exclusive.
  static LaunchKind decide({
    required bool showIntro,
    required bool animationEnabled,
    required bool reduceMotion,
    required bool reduceTransparency,
    required bool increaseContrast,
  }) {
    if (showIntro) return LaunchKind.intro;
    if (!animationEnabled) return LaunchKind.none;
    if (reduceMotion || reduceTransparency || increaseContrast) return LaunchKind.fade;
    return LaunchKind.glass;
  }
}

class LaunchGlass {
  LaunchGlass._();

  /// True while the launch animation runs; the native toolbar stays hidden.
  static final active = ValueNotifier(false);

  static final _preview = ValueNotifier(0);

  /// 「预览启动动画」 in the settings card (§2.1).
  static void preview() => _preview.value++;

  /// Tour only: holds the animation at this many ms (null runs freely).
  @visibleForTesting
  static final debugHoldMs = ValueNotifier<double?>(null);
}

// §4.3 timeline, ms.
const _total = 1200.0;
const _curve = Cubic(.22, 1, .36, 1);

class LaunchGlassOverlay extends StatefulWidget {
  const LaunchGlassOverlay({super.key, required this.kind, required this.child});
  final LaunchKind kind;
  final Widget child;

  @override
  State<LaunchGlassOverlay> createState() => _LaunchGlassOverlayState();
}

class _LaunchGlassOverlayState extends State<LaunchGlassOverlay> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this)..addStatusListener(_onStatus);
  final _boundary = GlobalKey();
  final _focus = FocusNode();
  LaunchKind _kind = LaunchKind.none;
  ui.Image? _snapshot;
  bool _toolbarShown = true;

  @override
  void initState() {
    super.initState();
    LaunchGlass._preview.addListener(_onPreview);
    LaunchGlass.debugHoldMs.addListener(_onHold);
    _start(widget.kind);
  }

  void _onHold() {
    if (!_running) return;
    final ms = LaunchGlass.debugHoldMs.value;
    if (ms == null) {
      _c.forward();
    } else {
      _c.stop();
      _c.value = (ms / (_kind == LaunchKind.glass ? _total : 200)).clamp(0.0, .9999);
    }
  }

  @override
  void dispose() {
    LaunchGlass.debugHoldMs.removeListener(_onHold);
    LaunchGlass._preview.removeListener(_onPreview);
    _c.dispose();
    _focus.dispose();
    _snapshot?.dispose();
    super.dispose();
  }

  bool get _running => _kind == LaunchKind.glass || _kind == LaunchKind.fade;

  void _onPreview() {
    if (_running) return;
    final w = MacWindow.state.value;
    final reduce = ui.PlatformDispatcher.instance.accessibilityFeatures.disableAnimations;
    final kind = reduce || w.reduceTransparency || w.increaseContrast ? LaunchKind.fade : LaunchKind.glass;
    if (kind == LaunchKind.glass) {
      final dark = DayArtColors.of(context).brightness == Brightness.dark;
      MacWindow.setLaunchGlass(active: true, dark: dark);
    }
    _start(kind);
  }

  void _start(LaunchKind kind) {
    if (kind != LaunchKind.glass && kind != LaunchKind.fade) return;
    setState(() => _kind = kind);
    LaunchGlass.active.value = true;
    _toolbarShown = false;
    _snapshot?.dispose();
    _snapshot = null;
    _c.duration = Duration(milliseconds: kind == LaunchKind.glass ? _total.round() : 200);
    _c.value = 0;
    // Native toolbar hidden for the animation (§4.4).
    MacWindow.sendToolbar(const {'visible': false});
    SchedulerBinding.instance.addPostFrameCallback((_) async {
      try {
        if (kind == LaunchKind.glass) {
          // The snapshot should show the artwork, not its empty frame: wait
          // for it to decode (a local file; at most 600 ms), then one frame.
          final s = AppScope.read(context);
          final art = s.viewerArtwork;
          if (art != null) {
            await precacheImage(s.imageFor(art.read), context)
                .timeout(const Duration(milliseconds: 600), onTimeout: () {});
            await SchedulerBinding.instance.endOfFrame;
          }
          if (mounted) await _captureSnapshot();
        }
      } finally {
        // Whatever happened above, never leave the glass over the interface.
        if (mounted) {
          if (LaunchGlass.debugHoldMs.value != null) {
            _onHold();
          } else {
            _c.forward();
          }
        }
      }
    });
  }

  /// The blurred copy the interface sharpens from: rendered once, not a
  /// per-frame blur radius (§4.3).
  Future<void> _captureSnapshot() async {
    final box = _boundary.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (box == null || !box.hasSize) return;
    try {
      const ratio = 1.0;
      final sharp = await box.toImage(pixelRatio: ratio);
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec);
      canvas.drawImage(sharp, Offset.zero,
          Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: 8 * ratio, sigmaY: 8 * ratio, tileMode: TileMode.clamp));
      final blurred = await rec.endRecording().toImage(sharp.width, sharp.height);
      sharp.dispose();
      if (mounted) {
        setState(() => _snapshot = blurred);
      } else {
        blurred.dispose();
      }
    } on Object {
      // Without the snapshot the interface simply fades in.
    }
  }

  void _onStatus(AnimationStatus s) {
    if (s == AnimationStatus.completed) _end();
  }

  void _end() {
    if (!_running) return;
    _showToolbar();
    if (_kind == LaunchKind.glass) MacWindow.setLaunchGlass(active: false);
    setState(() => _kind = LaunchKind.none);
    _snapshot?.dispose();
    _snapshot = null;
  }

  /// 1100–1280 ms: the native toolbar fades in (§4.3, same as the intro).
  void _showToolbar() {
    if (_toolbarShown) return;
    _toolbarShown = true;
    MacWindow.fadeInToolbarNext(const Duration(milliseconds: 180));
    LaunchGlass.active.value = false;
  }

  /// A tap or any key: the end state within 150 ms (§4.3).
  void _skip() {
    if (!_running || !_c.isAnimating) return;
    _c.animateTo(1, duration: const Duration(milliseconds: 150), curve: Curves.linear);
  }

  @override
  Widget build(BuildContext context) {
    final content = RepaintBoundary(key: _boundary, child: widget.child);
    if (!_running) return content;
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: (_, e) {
        if (e is KeyDownEvent) _skip();
        return KeyEventResult.handled;
      },
      child: AnimatedBuilder(
        animation: _c,
        child: content,
        builder: (context, child) {
          final ms = _c.value * (_kind == LaunchKind.glass ? _total : 200);
          if (ms >= 1100) _showToolbar();
          return Stack(children: [
            if (_kind == LaunchKind.glass) ..._glass(context, ms, child!) else _fade(child!),
            Positioned.fill(
              child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: _skip, onPanDown: (_) => _skip()),
            ),
          ]);
        },
      ),
    );
  }

  Widget _fade(Widget child) => Opacity(opacity: _curve.transform(_c.value).clamp(.01, 1.0), child: child);

  /// Progress of [ms] in [a, b] through the curve.
  static double _seg(double ms, double a, double b) => _curve.transform(((ms - a) / (b - a)).clamp(0.0, 1.0));

  /// Tint opacity: .55 → .62 (360) → .85 (720) → 1.0 (1200).
  static double _tint(double ms) {
    if (ms <= 360) return ui.lerpDouble(.55, .62, _seg(ms, 0, 360))!;
    if (ms <= 720) return ui.lerpDouble(.62, .85, _seg(ms, 360, 720))!;
    return ui.lerpDouble(.85, 1, _seg(ms, 720, 1200))!;
  }

  List<Widget> _glass(BuildContext context, double ms, Widget child) {
    final c = DayArtColors.of(context);
    final s = AppScope.read(context);
    final panes = PaneScope.of(context);
    final dark = c.brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context);

    final edges = _seg(ms, 300, 700);
    // Interface: the blurred snapshot condenses with the panes, then
    // cross-fades to the sharp interface (600–1100).
    final sharp = _seg(ms, 600, 1100);
    final blurIn = _seg(ms, 300, 700);
    final markIn = _seg(ms, 0, 400), markOut = _seg(ms, 800, 1000);
    final mark = markIn * (1 - markOut);

    final line = dark ? const Color(0x1AFFFFFF) : c.line;
    final top = dark ? const Color(0x2EFFFFFF) : const Color(0x99FFFFFF);

    // Visible panes now (D7: the info pane only when expanded inline).
    final sidebarW = panes.sidebarExpanded && !panes.sidebarOverlay ? DayArtSizes.sidebarWidth : 0.0;
    final infoW = s.viewerArtwork != null && panes.infoExpanded && !panes.infoOverlay ? DayArtSizes.infoWidth : 0.0;
    final sheets = [
      if (sidebarW > 0) Rect.fromLTWH(0, 0, sidebarW, size.height),
      Rect.fromLTWH(sidebarW, 0, size.width - sidebarW - infoW, size.height),
      if (infoW > 0) Rect.fromLTWH(size.width - infoW, 0, infoW, size.height),
    ];

    return [
      // Tint over the native glass (s1, transmission 45 % → 0).
      Positioned.fill(child: ColoredBox(color: c.s1.withValues(alpha: _tint(ms)))),
      if (_snapshot != null && sharp < 1)
        Positioned.fill(
          child: Opacity(
            opacity: (blurIn * (1 - sharp)).clamp(0.0, 1.0),
            child: RawImage(image: _snapshot, fit: BoxFit.fill, filterQuality: FilterQuality.low),
          ),
        ),
      // The live interface; painted faintly at first (alpha 1/255, the least that
      // still paints) so the snapshot can be captured.
      Positioned.fill(child: Opacity(opacity: sharp.clamp(1 / 255, 1.0), child: child)),
      // Window and pane edges: 1 px inner stroke, 1 px top highlight.
      Positioned.fill(
        child: IgnorePointer(
          child: CustomPaint(painter: _EdgePainter(sheets: sheets, line: line, top: top, opacity: edges * (1 - sharp))),
        ),
      ),
      Positioned.fill(
        child: IgnorePointer(
          child: CustomPaint(
              painter: _EdgePainter(sheets: [Offset.zero & size], line: line, top: top, opacity: 1 - sharp)),
        ),
      ),
      if (mark > 0)
        Positioned.fill(
          child: IgnorePointer(
            child: Center(
              child: Opacity(
                opacity: mark,
                child: Transform.translate(
                  offset: Offset(0, 8 * (1 - markIn)),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('Day Art', style: DayArtType.serifStyle(44, 52, c.t1)),
                    const SizedBox(height: 8),
                    Text(_dateLine(s), style: DayArtType.monoStyle(13, c.t2).copyWith(height: 20 / 13)),
                  ]),
                ),
              ),
            ),
          ),
        ),
    ];
  }

  static String _dateLine(AppState s) => s.rotation.unit == RotationUnit.hour
      ? formatSlotTime(s.currentSlotStart)
      : formatDayLabel(s.today);
}

class _EdgePainter extends CustomPainter {
  _EdgePainter({required this.sheets, required this.line, required this.top, required this.opacity});
  final List<Rect> sheets;
  final Color line, top;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    if (opacity <= 0) return;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = line.withValues(alpha: line.a * opacity);
    final hi = Paint()
      ..strokeWidth = 1
      ..color = top.withValues(alpha: top.a * opacity);
    for (final r in sheets) {
      canvas.drawRect(r.deflate(.5), stroke);
      canvas.drawLine(Offset(r.left + 1, r.top + .5), Offset(r.right - 1, r.top + .5), hi);
    }
  }

  @override
  bool shouldRepaint(_EdgePainter old) => old.opacity != opacity || old.sheets.length != sheets.length;
}
