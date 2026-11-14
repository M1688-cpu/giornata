// Shared Set A building blocks.

import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../platform/mac_window.dart';
import '../theme/tokens.dart';
import 'glass.dart';
import 'icons.dart';
import 'pane_controller.dart';

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
      : super(notifier: state);

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  static AppState read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

class PaneScope extends InheritedNotifier<PaneLayoutController> {
  const PaneScope({super.key, required PaneLayoutController controller, required super.child})
      : super(notifier: controller);

  static PaneLayoutController of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PaneScope>()!.notifier!;
}

/// 32 pt capsule button: primary (dark), quiet (s2) or glass (system glass,
/// secondary buttons on the settings page, settings plan §6.3).
class DayButton extends StatefulWidget {
  const DayButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.quiet = false,
    this.glass = false,
    this.tooltip,
  });

  final String label;
  final DIcon? icon;
  final VoidCallback? onPressed;
  final bool quiet;

  /// Secondary button on system glass (implies quiet text colours).
  final bool glass;
  final String? tooltip;

  @override
  State<DayButton> createState() => _DayButtonState();
}

class _DayButtonState extends State<DayButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = DayArtColors.of(context);
    final enabled = widget.onPressed != null;
    final quiet = widget.quiet || widget.glass;
    final bg = quiet ? c.s2 : c.button;
    final fg = quiet ? c.t1 : c.onButton;
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.icon != null) ...[
          DayIcon(widget.icon!, size: 16, color: fg),
          const SizedBox(width: 8),
        ],
        Text(widget.label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: fg)),
      ],
    );
    Widget w = MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.forbidden,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 120),
          opacity: !enabled ? 0.4 : (_hover ? 0.86 : 1),
          child: widget.glass
              ? NativeGlass(
                  child: Container(
                    height: DayArtShapes.controlHeight,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: content,
                  ),
                )
              : Container(
                  height: DayArtShapes.controlHeight,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: ShapeDecoration(
                    color: bg,
                    shape: DayArtShapes.control(side: quiet ? BorderSide(color: c.line) : BorderSide.none),
                  ),
                  child: content,
                ),
        ),
      ),
    );
    if (widget.tooltip != null) w = Tooltip(message: widget.tooltip, child: w);
    return w;
  }
}

/// Section heading: `观画提示  草稿`.
class SectionHeading extends StatelessWidget {
  const SectionHeading(this.title, {super.key, this.tag});
  final String title;
  final String? tag;

  @override
  Widget build(BuildContext context) {
    final c = DayArtColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Text(title, style: TextStyle(fontSize: 13, height: 20 / 13, fontWeight: FontWeight.w500, color: c.t1)),
          if (tag != null) ...[
            const SizedBox(width: 8),
            Text(tag!, style: TextStyle(fontSize: 12, color: c.t3)),
          ],
        ],
      ),
    );
  }
}

/// Raised container (label card, settings panels).
class DayCard extends StatelessWidget {
  const DayCard({super.key, required this.child, this.padding = const EdgeInsets.all(20), this.recessed = false});
  final Widget child;
  final EdgeInsets padding;
  final bool recessed;

  @override
  Widget build(BuildContext context) {
    final c = DayArtColors.of(context);
    return Container(
      padding: padding,
      decoration: ShapeDecoration(
        color: recessed ? c.s2 : c.s1,
        shape: DayArtShapes.container(side: recessed ? BorderSide.none : BorderSide(color: c.line)),
      ),
      child: child,
    );
  }
}

/// Square artwork with the Set A "hang" shadow.
class HungArtwork extends StatelessWidget {
  const HungArtwork({super.key, required this.image, this.cacheWidth});
  final ImageProvider image;
  final int? cacheWidth;

  @override
  Widget build(BuildContext context) {
    final provider = cacheWidth == null ? image : ResizeImage(image, width: cacheWidth, policy: ResizeImagePolicy.fit);
    return DecoratedBox(
      decoration: const BoxDecoration(
        boxShadow: [
          BoxShadow(color: Color(0x40000000), offset: Offset(0, 1), blurRadius: 2),
          BoxShadow(color: Color(0x2E000000), offset: Offset(0, 16), blurRadius: 40),
        ],
      ),
      child: Image(
        image: provider,
        fit: BoxFit.fill,
        filterQuality: FilterQuality.medium,
        gaplessPlayback: true,
        errorBuilder: (context, _, _) => ColoredBox(
          color: DayArtColors.of(context).s2,
          child: Center(child: DayIcon(DIcon.image, color: DayArtColors.of(context).t3)),
        ),
      ),
    );
  }
}

/// Dashed outline in the container shape (gallery placeholder card).
class DashedContainer extends StatelessWidget {
  const DashedContainer({super.key, required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = DayArtColors.of(context);
    return MouseRegion(
      cursor: onTap != null ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        onTap: onTap,
        child: CustomPaint(
          painter: _DashPainter(c.t3.withValues(alpha: 0.35), DayArtShapes.container()),
          child: child,
        ),
      ),
    );
  }
}

class _DashPainter extends CustomPainter {
  _DashPainter(this.color, this.shape);
  final Color color;
  final ShapeBorder shape;

  @override
  void paint(Canvas canvas, Size size) {
    final path = shape.getOuterPath((Offset.zero & size).deflate(0.5));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 8) {
        canvas.drawPath(m.extractPath(d, d + 4), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color;
}

/// Popover anchored under [anchor] (calendar, "more" menu).
Future<T?> showPopover<T>({
  required BuildContext context,
  required Rect anchor,
  required WidgetBuilder builder,
  double width = 280,
  bool alignRight = false,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '关闭',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 140),
    pageBuilder: (ctx, _, _) {
      final size = MediaQuery.sizeOf(ctx);
      final left = alignRight
          ? (anchor.right - width).clamp(8.0, size.width - width - 8)
          : anchor.left.clamp(8.0, size.width - width - 8);
      return Stack(children: [
        Positioned(
          left: left,
          top: anchor.bottom + 8,
          width: width,
          child: Theme(data: Theme.of(context), child: _PopoverCard(child: builder(ctx))),
        ),
      ]);
    },
    transitionBuilder: (ctx, a, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
      child: child,
    ),
  );
}

class _PopoverCard extends StatelessWidget {
  const _PopoverCard({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = DayArtColors.of(context);
    final shape = DayArtShapes.container(side: BorderSide(color: c.glassEdge));
    return DecoratedBox(
      decoration: ShapeDecoration(shape: shape, shadows: c.glassShadow),
      child: ClipPath(
        clipper: ShapeBorderClipper(shape: shape),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: Material(
            type: MaterialType.transparency,
            child: ColoredBox(
              color: c.s1.withValues(alpha: 0.92),
              child: DefaultTextStyle(
                style: TextStyle(fontSize: 13, color: c.t1),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One row inside a popover menu.
class PopoverItem extends StatefulWidget {
  const PopoverItem({super.key, required this.label, this.icon, this.onTap, this.hint});
  final String label;
  final DIcon? icon;
  final VoidCallback? onTap;
  final String? hint;

  @override
  State<PopoverItem> createState() => _PopoverItemState();
}

class _PopoverItemState extends State<PopoverItem> {
  bool _hover = false;
  @override
  Widget build(BuildContext context) {
    final c = DayArtColors.of(context);
    final enabled = widget.onTap != null;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          height: DayArtShapes.controlHeight,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: ShapeDecoration(
            color: _hover && enabled ? c.line : Colors.transparent,
            shape: DayArtShapes.control(),
          ),
          child: Row(children: [
            if (widget.icon != null) ...[
              DayIcon(widget.icon!, size: 16, color: enabled ? c.t2 : c.t3),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Text(widget.label,
                  style: TextStyle(fontSize: 13, color: enabled ? c.t1 : c.t3)),
            ),
            if (widget.hint != null) Text(widget.hint!, style: TextStyle(fontSize: 12, color: c.t3)),
          ]),
        ),
      ),
    );
  }
}

/// Plain text field in the Set A style (32 pt capsule on s2, or multiline
/// in a container shape).
class DayTextField extends StatelessWidget {
  const DayTextField({
    super.key,
    required this.controller,
    this.hint,
    this.multiline = false,
    this.autofocus = false,
    this.focusNode,
    this.onChanged,
    this.prefix,
    this.suffix,
    this.glass = false,
  });

  final TextEditingController controller;
  final String? hint;
  final bool multiline;
  final bool autofocus;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final Widget? prefix;
  final Widget? suffix;

  /// Single-line field on system glass (sidebar search, settings plan §2).
  final bool glass;

  @override
  Widget build(BuildContext context) {
    final c = DayArtColors.of(context);
    final onGlass = glass && !multiline;
    final field = Container(
      height: multiline ? null : DayArtShapes.controlHeight,
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: multiline ? 10 : 0),
      decoration: onGlass
          ? null
          : ShapeDecoration(
              color: c.s2,
              shape: multiline ? DayArtShapes.container() : DayArtShapes.control(),
            ),
      child: Row(
        crossAxisAlignment: multiline ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        children: [
          if (prefix != null) ...[prefix!, const SizedBox(width: 8)],
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              autofocus: autofocus,
              onChanged: onChanged,
              minLines: multiline ? 5 : 1,
              maxLines: multiline ? 12 : 1,
              cursorColor: c.accent,
              style: TextStyle(fontSize: 13, color: c.t1, height: multiline ? 1.6 : 1.2),
              decoration: InputDecoration.collapsed(
                hintText: hint,
                hintStyle: TextStyle(fontSize: 13, color: c.t3),
              ),
            ),
          ),
          ?suffix,
        ],
      ),
    );
    return onGlass ? NativeGlass(child: field) : field;
  }
}

/// Modal dialog in the container shape.
Future<T?> showDayDialog<T>(BuildContext context, {required String title, required Widget Function(BuildContext) body, double width = 440}) {
  return showDialog<T>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.18),
    builder: (ctx) {
      final c = DayArtColors.of(ctx);
      return Dialog(
        backgroundColor: c.s1,
        elevation: 0,
        shape: DayArtShapes.container(side: BorderSide(color: c.line)),
        child: SizedBox(
          width: width,
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: DefaultTextStyle(
              style: TextStyle(fontSize: 13, color: c.t2, height: 1.5),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: DayArtType.serifStyle(20, 28, c.t1)),
                  const SizedBox(height: 16),
                  body(ctx),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// 32 pt filter chip: s2 capsule when selected (gallery filters, rotation
/// presets).
class DayChip extends StatelessWidget {
  const DayChip({super.key, required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = DayArtColors.of(context);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: DayArtShapes.controlHeight,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: ShapeDecoration(
            color: selected ? c.s2 : Colors.transparent,
            shape: DayArtShapes.control(),
          ),
          // widthFactor 1: as wide as the label, also inside a Wrap.
          child: Center(widthFactor: 1, child: Text(label, style: TextStyle(fontSize: 13, color: selected ? c.t1 : c.t2))),
        ),
      ),
    );
  }
}

/// Glass capsule showing the current choice; a click opens the system
/// pop-up menu with that item checked and aligned on the button (settings
/// plan §6.2, §7.2).
class DayPopUpButton extends StatefulWidget {
  const DayPopUpButton({super.key, required this.label, required this.items, required this.onSelected});
  final String label;
  final List<MenuEntry> items;
  final ValueChanged<String> onSelected;

  @override
  State<DayPopUpButton> createState() => _DayPopUpButtonState();
}

class _DayPopUpButtonState extends State<DayPopUpButton> {
  bool _open = false;

  Future<void> _show() async {
    if (_open) return;
    final box = context.findRenderObject()! as RenderBox;
    final anchor = box.localToGlobal(Offset.zero) & box.size;
    setState(() => _open = true);
    final id = await MacWindow.showMenu(widget.items, anchor);
    if (!mounted) return;
    setState(() => _open = false);
    if (id != null) widget.onSelected(id);
  }

  @override
  Widget build(BuildContext context) {
    final c = DayArtColors.of(context);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _show,
        child: NativeGlass(
          child: Container(
            height: DayArtShapes.controlHeight,
            padding: const EdgeInsets.fromLTRB(14, 0, 10, 0),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(widget.label, style: TextStyle(fontSize: 13, color: c.t1)),
              const SizedBox(width: 8),
              DayIcon(DIcon.updown, size: 14, color: c.t2),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Segmented control: a system glass track (settings plan §6.3), the
/// selected segment raised on s1 (light) or a white 16 % pill (dark).
class DaySegmented<T> extends StatelessWidget {
  const DaySegmented({super.key, required this.segments, required this.selected, required this.onChanged});
  final List<(T, String)> segments;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = DayArtColors.of(context);
    final dark = c.brightness == Brightness.dark;
    final selectedFill = dark ? const Color(0x29FFFFFF) : c.s1;
    final selectedShadow = dark
        ? const [BoxShadow(color: Color(0x24FFFFFF), offset: Offset(0, -0.5), spreadRadius: -0.5)]
        : const [
            BoxShadow(color: Color(0x1A000000), offset: Offset(0, 1), blurRadius: 2),
            BoxShadow(color: Color(0x0F000000), spreadRadius: 0.5),
          ];
    return NativeGlass(
      child: Container(
        height: DayArtShapes.controlHeight,
        padding: const EdgeInsets.all(2),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final (value, label) in segments)
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () => onChanged(value),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  alignment: Alignment.center,
                  decoration: ShapeDecoration(
                    color: value == selected ? selectedFill : Colors.transparent,
                    shape: DayArtShapes.control(),
                    shadows: value == selected ? selectedShadow : const [],
                  ),
                  child: Text(label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: value == selected ? FontWeight.w500 : FontWeight.w400,
                        color: value == selected ? c.t1 : c.t2,
                      )),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

/// On/off switch drawn at the system NSSwitch size (54 × 24 pt, measured on
/// macOS 27.2) with the theme accent as the "on" track — NSSwitch can only
/// take the system accent (settings plan §7.3, default D5).
class DaySwitch extends StatefulWidget {
  const DaySwitch({super.key, required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool>? onChanged;

  static const size = Size(54, 24);

  @override
  State<DaySwitch> createState() => _DaySwitchState();
}

class _DaySwitchState extends State<DaySwitch> {
  bool _down = false;

  static const _inset = 2.0;
  static const _knob = Size(28, 20);
  static const _stretch = 6.0; // the knob widens while pressed
  static const _duration = Duration(milliseconds: 160);

  @override
  Widget build(BuildContext context) {
    final c = DayArtColors.of(context);
    final on = widget.value;
    final enabled = widget.onChanged != null;
    final knobW = _knob.width + (_down ? _stretch : 0);
    final left = on ? DaySwitch.size.width - _inset - knobW : _inset;
    return Semantics(
      toggled: on,
      enabled: enabled,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        child: GestureDetector(
          onTapDown: enabled ? (_) => setState(() => _down = true) : null,
          onTapCancel: () => setState(() => _down = false),
          onTapUp: (_) => setState(() => _down = false),
          onTap: enabled ? () => widget.onChanged!(!on) : null,
          child: AnimatedOpacity(
            duration: _duration,
            opacity: enabled ? 1 : 0.4,
            child: AnimatedContainer(
              duration: _duration,
              curve: Curves.easeOutCubic,
              width: DaySwitch.size.width,
              height: DaySwitch.size.height,
              decoration: ShapeDecoration(
                color: on ? c.accent : c.s2,
                shape: DayArtShapes.control(side: BorderSide(color: c.line, width: 0.5)),
              ),
              child: Stack(children: [
                AnimatedPositioned(
                  duration: _duration,
                  curve: Curves.easeOutCubic,
                  left: left,
                  top: _inset,
                  width: knobW,
                  height: _knob.height,
                  child: DecoratedBox(
                    decoration: ShapeDecoration(
                      color: const Color(0xFFFFFFFF),
                      shape: DayArtShapes.control(),
                      shadows: const [
                        BoxShadow(color: Color(0x33000000), offset: Offset(0, 1), blurRadius: 2),
                        BoxShadow(color: Color(0x0F000000), spreadRadius: 0.5),
                      ],
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
