// Liquid-glass controls (plan §5).
//
// Pages only use GlassButtonGroup / GlassIconButton / GlassLabelButton; the
// backing implementation is chosen here. Today both platforms use the
// Flutter-drawn variant (BackdropFilter blur + saturation, translucent fill,
// top highlight, hairline edge), i.e. the fallback in plan §5.2. Native
// NSToolbar glass (spike S2) and the Cresto-style refraction shader (S3) can
// replace _GlassSurface without touching callers.

import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show PlatformViewHitTestBehavior;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../platform/mac_window.dart';
import '../theme/tokens.dart';
import 'icons.dart';

/// Saturation 1.5 (CSS `saturate(1.5)`).
const _saturate = <double>[
  1.3576, -0.3576, 0, 0, 0, //
  -0.1072, 1.1072, 0, 0, 0, //
  -0.1072, -0.3576, 1.4648, 0, 0, //
  0, 0, 0, 1, 0,
];

class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.shape,
    this.opaque = false,
  });

  final Widget child;

  /// Defaults to the control capsule.
  final ShapeBorder? shape;

  /// Raise opacity when the glass sits over artwork (zoomed in).
  final bool opaque;

  @override
  Widget build(BuildContext context) {
    final c = DayArtColors.of(context);
    final shape = this.shape ?? DayArtShapes.control();
    return ValueListenableBuilder(
      valueListenable: MacWindow.state,
      builder: (context, win, _) {
        final solid = win.reduceTransparency || win.increaseContrast;
        final fill = solid ? c.s1 : (opaque ? c.glass.withValues(alpha: 0.88) : c.glass);
        final edge = win.increaseContrast ? c.t3 : c.glassEdge;
        final surface = DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: ShapeDecoration(shape: _withSide(shape, BorderSide(color: edge))),
          child: CustomPaint(
            foregroundPainter: _TopHighlight(c.glassHighlight, shape),
            child: ColoredBox(color: fill, child: child),
          ),
        );
        return DecoratedBox(
          decoration: ShapeDecoration(shape: shape, shadows: c.glassShadow),
          child: ClipPath(
            clipper: ShapeBorderClipper(shape: shape),
            child: solid
                ? surface
                : BackdropFilter(
                    filter: ui.ImageFilter.compose(
                      outer: const ui.ColorFilter.matrix(_saturate),
                      inner: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                    ),
                    child: surface,
                  ),
          ),
        );
      },
    );
  }

  static ShapeBorder _withSide(ShapeBorder s, BorderSide side) => switch (s) {
        RoundedSuperellipseBorder b => b.copyWith(side: side),
        _ => s,
      };
}

/// Inset 1 px highlight along the top edge (`inset 0 1px 0 var(--glh)`).
class _TopHighlight extends CustomPainter {
  _TopHighlight(this.color, this.shape);
  final Color color;
  final ShapeBorder shape;

  @override
  void paint(Canvas canvas, Size size) {
    final outer = shape.getOuterPath(Offset.zero & size);
    final shifted = outer.shift(const Offset(0, 1));
    final highlight = Path.combine(PathOperation.difference, outer, shifted);
    canvas.drawPath(highlight, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_TopHighlight old) => old.color != color || old.shape != shape;
}

/// System Liquid Glass under a Flutter [child] (settings plan §7.1).
///
/// Plan A: an `AppKitView` hosting a bare NSGlassEffectView
/// (`dayart/glass`, MainFlutterWindow.swift) sits under the child; text,
/// icons and clicks stay in Flutter. Without native glass (macOS < 26, unit
/// tests) or with Reduce Transparency / Increase Contrast it falls back to
/// the Flutter-drawn [GlassSurface] (plan C). Callers only use this widget,
/// so a fallback never touches page code.
class NativeGlass extends StatelessWidget {
  const NativeGlass({super.key, required this.child, this.radius});

  final Widget child;

  /// Corner radius; defaults to the 32 pt control capsule.
  final double? radius;

  /// Probe aid: a 1 px red Flutter frame on the glass rect, so screenshots
  /// and videos show any offset between it and the native capsule.
  static final debugOutline = ValueNotifier(false);

  /// Room around the capsule for the system rim highlight and shadow. With
  /// the platform view exactly on the capsule, AppKit clipped the rim at the
  /// view's edges and the capsule ends looked broken; the host view is this
  /// much larger on every side and insets the glass back onto the capsule.
  static const bleed = 6.0;

  @override
  Widget build(BuildContext context) {
    final c = DayArtColors.of(context);
    final r = radius ?? DayArtShapes.controlRadius;
    final shape = RoundedSuperellipseBorder(borderRadius: BorderRadius.all(Radius.circular(r)));
    return ListenableBuilder(
      listenable: Listenable.merge([MacWindow.state, debugOutline]),
      builder: (context, _) {
        final win = MacWindow.state.value;
        if (!win.nativeGlass || win.reduceTransparency || win.increaseContrast) {
          return GlassSurface(shape: shape, child: child);
        }
        final dark = c.brightness == Brightness.dark;
        final debug = debugOutline.value;
        return Stack(fit: StackFit.passthrough, clipBehavior: Clip.none, children: [
          Positioned.fill(
            left: -bleed,
            top: -bleed,
            right: -bleed,
            bottom: -bleed,
            child: AppKitView(
              // A new view when the look changes (appearance, radius).
              key: ValueKey((r, dark)),
              viewType: 'dayart/glass',
              hitTestBehavior: PlatformViewHitTestBehavior.transparent,
              creationParams: {'radius': r, 'dark': dark, 'inset': bleed},
              creationParamsCodec: const StandardMessageCodec(),
            ),
          ),
          // A continuous hairline on the capsule: the system rim fades where
          // the light does not reach it, which read as a broken edge on the
          // pale settings cards.
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  shape: shape.copyWith(side: BorderSide(color: c.glassEdge, width: 0.5)),
                ),
              ),
            ),
          ),
          child,
          if (debug)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(border: Border.all(color: const Color(0xFFFF0000))),
                ),
              ),
            ),
        ]);
      },
    );
  }
}

/// A capsule holding adjacent glass buttons (merged group, plan §5.1).
class GlassButtonGroup extends StatelessWidget {
  const GlassButtonGroup({super.key, required this.children, this.opaque = false});
  final List<Widget> children;
  final bool opaque;

  @override
  Widget build(BuildContext context) => GlassSurface(
        opaque: opaque,
        child: SizedBox(
          height: DayArtShapes.controlHeight,
          child: Row(mainAxisSize: MainAxisSize.min, children: children),
        ),
      );
}

class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    this.onPressed,
    this.color,
    this.filled = false,
    this.selected = false,
  });

  final DIcon icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final Color? color;
  final bool filled;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final c = DayArtColors.of(context);
    final enabled = onPressed != null;
    return _HoverCapsule(
      tooltip: tooltip,
      onPressed: onPressed,
      selected: selected,
      child: SizedBox(
        width: DayArtShapes.controlHeight,
        child: Center(
          child: DayIcon(icon,
              filled: filled,
              color: enabled ? (color ?? c.t2) : c.t3.withValues(alpha: 0.4)),
        ),
      ),
    );
  }
}

class GlassLabelButton extends StatelessWidget {
  const GlassLabelButton({
    super.key,
    required this.label,
    this.onPressed,
    this.tooltip,
    this.minWidth = 0,
    this.mono = false,
    this.emphasis = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final String? tooltip;
  final double minWidth;
  final bool mono;
  final bool emphasis;

  @override
  Widget build(BuildContext context) {
    final c = DayArtColors.of(context);
    final style = mono
        ? DayArtType.monoStyle(12, c.t2)
        : TextStyle(
            fontSize: 14,
            fontWeight: emphasis ? FontWeight.w500 : FontWeight.w400,
            color: c.t1);
    return _HoverCapsule(
      tooltip: tooltip,
      onPressed: onPressed,
      child: ConstrainedBox(
        constraints: BoxConstraints(minWidth: minWidth),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Center(widthFactor: 1, child: Text(label, style: style)),
        ),
      ),
    );
  }
}

class _HoverCapsule extends StatefulWidget {
  const _HoverCapsule({
    required this.child,
    this.onPressed,
    this.tooltip,
    this.selected = false,
  });
  final Widget child;
  final VoidCallback? onPressed;
  final String? tooltip;
  final bool selected;

  @override
  State<_HoverCapsule> createState() => _HoverCapsuleState();
}

class _HoverCapsuleState extends State<_HoverCapsule> {
  bool _hover = false;
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final c = DayArtColors.of(context);
    final enabled = widget.onPressed != null;
    final bg = widget.selected
        ? c.s2
        : _down
            ? c.line.withValues(alpha: c.line.a * 2)
            : (_hover && enabled ? c.line : Colors.transparent);
    Widget w = MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => setState(() => _down = true) : null,
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: DayArtShapes.controlHeight,
          decoration: ShapeDecoration(color: bg, shape: DayArtShapes.control()),
          child: widget.child,
        ),
      ),
    );
    if (widget.tooltip != null) w = Tooltip(message: widget.tooltip, child: w);
    return w;
  }
}

/// Thin vertical separator inside a glass group.
class GlassSeparator extends StatelessWidget {
  const GlassSeparator({super.key});
  @override
  Widget build(BuildContext context) => Container(
        width: 1,
        height: 20,
        margin: const EdgeInsets.symmetric(horizontal: 4),
        color: DayArtColors.of(context).line,
      );
}
