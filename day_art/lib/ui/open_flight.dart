// Gallery ⇄ viewer flights.
//
// Open: the tapped thumbnail grows into the viewer's fit rect, the same
// motion as the intro exit (lib/ui/intro.dart §5.2) run the other way round —
// centre linear, size logarithmic, on the intro's shrink curve. The viewer is
// opened at once and hides its own artwork; a copy flies above everything in
// the root overlay. The target is read from the laid-out viewer on every
// tick, so the flight follows the info pane sliding in.
//
// Back: the reverse. The list page comes back at once with the tile the
// viewer was opened from hidden ([FlightTarget]); the copy shrinks from the
// image as shown (zoom included) onto that tile. Without a visible tile the
// copy fades where it is.

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import 'intro.dart';
import 'viewer.dart';
import 'widgets.dart';

class OpenFlight {
  OpenFlight._();

  static const duration = Duration(milliseconds: 560);
  static const backDuration = Duration(milliseconds: 500);
  static const _curve = Cubic(.32, .72, 0, 1);

  static OverlayEntry? _entry;

  /// The flying copy (tests read its rect).
  static const copyKey = ValueKey('open-flight-copy');

  /// Desktop checks only: holds the flight at this progress (0–1); null
  /// runs it freely.
  static final debugHold = ValueNotifier<double?>(null);

  /// Tag of the [FlightTarget] hidden while the back flight lands on it.
  static final hiddenTarget = ValueNotifier<String?>(null);

  static final _targets = <_FlightTargetState>{};

  /// The tile the viewer was opened from, for the way back.
  static String? _openedTag;
  static String? _openedArtId;

  /// Runs [open] (which must show [art] in the viewer) and flies the image
  /// from [from], the thumbnail's render box, to the viewer. [thumb] is the
  /// provider the thumbnail already decoded, so the first frame has pixels.
  /// [tag] names the [FlightTarget] to fly back to (defaults to the id).
  static void run(BuildContext from, Artwork art, VoidCallback open, {ImageProvider? thumb, String? tag}) {
    _openedTag = tag ?? art.id;
    _openedArtId = art.id;
    final box = from.findRenderObject() as RenderBox?;
    final overlay = Overlay.maybeOf(from, rootOverlay: true);
    if (box == null || !box.hasSize || overlay == null || MediaQuery.disableAnimationsOf(from)) {
      open();
      return;
    }
    final start = _globalRect(box);
    final s = AppScope.read(from);
    _finish();
    IntroStage.hideViewerArt.value = true;
    open();
    _insert(
      overlay,
      _Flight(
        start: start,
        target: ViewerCommands.fitRectGlobal,
        duration: duration,
        thumb: thumb ?? s.imageFor(art.thumb),
        read: s.imageFor(art.read),
        onDone: _finish,
      ),
    );
  }

  /// Runs [close] (which must leave the viewer for the list page) and flies
  /// the viewer's image back onto the tile it was opened from.
  static void back(BuildContext context, VoidCallback close) {
    final s = AppScope.read(context);
    final art = s.viewerArtwork;
    final start = ViewerCommands.shownRectGlobal();
    final wall = ViewerCommands.viewportGlobal();
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (art == null ||
        start == null ||
        start.isEmpty ||
        wall == null ||
        overlay == null ||
        MediaQuery.disableAnimationsOf(context)) {
      close();
      return;
    }
    final tag = _openedArtId == art.id ? _openedTag! : art.id;
    _finish();
    hiddenTarget.value = tag;
    close();
    final screen = MediaQuery.sizeOf(context);
    _insert(
      overlay,
      _Flight(
        start: start,
        target: () => _targetRect(tag, art.id),
        duration: backDuration,
        // A zoomed image can be far larger than the wall: keep it off the
        // sidebar. The info pane is closing, so the clip runs to the edge.
        clip: Rect.fromLTRB(wall.left, 0, screen.width, screen.height),
        thumb: s.imageFor(art.thumb),
        read: s.imageFor(art.read),
        onDone: _finish,
      ),
    );
  }

  static void _insert(OverlayState overlay, Widget flight) {
    final entry = OverlayEntry(builder: (_) => flight);
    _entry = entry;
    overlay.insert(entry);
  }

  static Rect _globalRect(RenderBox box) =>
      MatrixUtils.transformRect(box.getTransformTo(null), Offset.zero & box.size);

  static Rect? _targetRect(String tag, String artId) {
    _FlightTargetState? pick;
    for (final t in _targets) {
      if (!t.mounted) continue;
      if (t.widget.tag == tag) {
        pick = t;
        break;
      }
      if (t.widget.artId == artId) pick ??= t;
    }
    final box = pick?.context.findRenderObject() as RenderBox?;
    if (box == null || !box.attached || !box.hasSize || box.size.isEmpty) return null;
    return _globalRect(box);
  }

  static void _finish() {
    IntroStage.hideViewerArt.value = false;
    hiddenTarget.value = null;
    final e = _entry;
    _entry = null;
    if (e == null) return;
    // The page paints its own artwork first; the copy goes next frame.
    SchedulerBinding.instance.addPostFrameCallback((_) => e.remove());
    SchedulerBinding.instance.scheduleFrame();
  }
}

/// A thumbnail the viewer can fly back to (gallery tile, notes row). Hidden
/// while the back flight's copy is on its way to it.
class FlightTarget extends StatefulWidget {
  const FlightTarget({super.key, required this.tag, required this.artId, required this.child});

  /// The gallery entry key (artwork id, or slot key on daily history).
  final String tag;
  final String artId;
  final Widget child;

  @override
  State<FlightTarget> createState() => _FlightTargetState();
}

class _FlightTargetState extends State<FlightTarget> {
  @override
  void initState() {
    super.initState();
    OpenFlight._targets.add(this);
  }

  @override
  void dispose() {
    OpenFlight._targets.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: OpenFlight.hiddenTarget,
        child: widget.child,
        builder: (context, hidden, child) => Opacity(opacity: hidden == widget.tag ? 0 : 1, child: child),
      );
}

class _Flight extends StatefulWidget {
  const _Flight({
    required this.start,
    required this.target,
    required this.duration,
    required this.thumb,
    required this.read,
    required this.onDone,
    this.clip,
  });
  final Rect start;

  /// Read on every tick; null until the destination has laid out.
  final Rect? Function() target;
  final Duration duration;
  final Rect? clip;
  final ImageProvider thumb;
  final ImageProvider read;
  final VoidCallback onDone;

  @override
  State<_Flight> createState() => _FlightState();
}

class _FlightState extends State<_Flight> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: widget.duration)
    ..addStatusListener((st) {
      if (st == AnimationStatus.completed) widget.onDone();
    });

  @override
  void initState() {
    super.initState();
    OpenFlight.debugHold.addListener(_onHold);
    _onHold();
  }

  void _onHold() {
    final h = OpenFlight.debugHold.value;
    if (h == null) {
      _c.forward();
    } else {
      _c.stop();
      _c.value = h.clamp(0.0, .9999);
    }
  }

  Rect? _lastTarget;

  @override
  void dispose() {
    OpenFlight.debugHold.removeListener(_onHold);
    _c.dispose();
    super.dispose();
  }

  Rect? _target() {
    final t = widget.target();
    if (t != null) _lastTarget = t;
    return _lastTarget;
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          // The destination lays out after this first build, so the first
          // frame shows the copy where it starts and the target arrives
          // next tick. Still none a few frames in: nowhere to land, so the
          // copy fades in place.
          final t1 = _target();
          final lost = t1 == null && _c.value > .08;
          final origin = (context.findRenderObject() as RenderBox?)?.localToGlobal(Offset.zero) ?? Offset.zero;
          final e = OpenFlight._curve.transform(_c.value);
          final a0 = widget.start, a1 = t1 ?? widget.start;
          double logLerp(double x, double y) => math.exp(ui.lerpDouble(math.log(x), math.log(y), e)!);
          final rect = lost
              ? Rect.fromCenter(center: a0.center, width: a0.width * (1 - .08 * e), height: a0.height * (1 - .08 * e))
              : Rect.fromCenter(
                  center: Offset.lerp(a0.center, a1.center, e)!,
                  width: logLerp(a0.width, a1.width),
                  height: logLerp(a0.height, a1.height),
                );
          Widget img(ImageProvider p) =>
              Image(image: p, fit: BoxFit.fill, filterQuality: FilterQuality.medium, gaplessPlayback: true);
          Widget copy = Stack(children: [
            Positioned.fromRect(
              rect: rect.shift(-origin),
              child: DecoratedBox(
                key: OpenFlight.copyKey,
                // HungArtwork's shadow: the thumbnail and the viewer both wear it.
                decoration: const BoxDecoration(boxShadow: [
                  BoxShadow(color: Color(0x40000000), offset: Offset(0, 1), blurRadius: 2),
                  BoxShadow(color: Color(0x2E000000), offset: Offset(0, 16), blurRadius: 40),
                ]),
                // The reading image covers the thumbnail once decoded.
                child: Stack(fit: StackFit.expand, children: [img(widget.thumb), img(widget.read)]),
              ),
            ),
          ]);
          if (widget.clip case final clip?) {
            copy = ClipRect(clipper: _RectClipper(clip.shift(-origin)), child: copy);
          }
          return lost ? Opacity(opacity: 1 - e, child: copy) : copy;
        },
      ),
    );
  }
}

class _RectClipper extends CustomClipper<Rect> {
  _RectClipper(this.rect);
  final Rect rect;
  @override
  Rect getClip(Size size) => rect;
  @override
  bool shouldReclip(_RectClipper old) => old.rect != rect;
}
