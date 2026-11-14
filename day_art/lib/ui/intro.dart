// The intro (intro plan §1, §5, D1, D2, D6, D8).
//
// A transparent route above the shell. The artwork covers the window,
// cropped where the subject survives best; the title block avoids the
// subject, in set 1 「角落题签」 or set 2 「留白大字」 chosen automatically
// (lib/intro/intro_layout.dart).
//
// Exit (§5): the text fades (450 ms), then the artwork shrinks to the
// viewer's fit rect while its crop opens to the whole picture (750 ms); the
// sidebar and info pane slide in and the native toolbar fades in. The shell
// stays laid out under the route the whole time, so the target rect is read
// from the real viewer, never computed separately.

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/focus.dart';
import '../data/models.dart';
import '../intro/intro_layout.dart';
import '../intro/intro_text.dart';
import '../platform/mac_window.dart';
import '../theme/tokens.dart';
import 'viewer.dart';
import 'widgets.dart';

/// What the shell does while an intro is up (read by shell.dart and
/// viewer.dart).
class IntroStage {
  IntroStage._();

  /// Sidebar / info pane reveal, 0 (hidden, offset 24 pt) → 1.
  static final panes = ValueNotifier<double>(1);

  /// The viewer hides its artwork while the intro's copy stands in for it.
  static final hideViewerArt = ValueNotifier(false);
}

class IntroRoute extends PageRoute<void> {
  IntroRoute({required this.artwork, required this.reduceMotion});

  final Artwork artwork;
  final bool reduceMotion;

  // Transparent so the shell below stays laid out (§5.3); the page paints
  // its own opaque artwork.
  @override
  bool get opaque => false;
  @override
  bool get maintainState => true;
  @override
  Color? get barrierColor => null;
  @override
  String? get barrierLabel => null;
  @override
  bool get barrierDismissible => false;
  @override
  Duration get transitionDuration => Duration.zero;
  @override
  Duration get reverseTransitionDuration => Duration.zero;

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) =>
      IntroPage(artwork: artwork, reduceMotion: reduceMotion);

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation,
          Widget child) =>
      child;
}

/// The intro route for [art]; call [IntroPage.prepare] first.
IntroRoute introRouteFor(Artwork art, {required bool reduceMotion}) =>
    IntroRoute(artwork: art, reduceMotion: reduceMotion);

class IntroPage extends StatefulWidget {
  const IntroPage({super.key, required this.artwork, required this.reduceMotion});
  final Artwork artwork;
  final bool reduceMotion;

  /// True while an intro is on screen; the wall toolbar stays hidden until
  /// the exit has finished. Set by [introRouteFor], cleared on dispose.
  static final visible = ValueNotifier(false);

  /// Last solved layout, for tests and the tour.
  static final debugLayout = ValueNotifier<IntroLayout?>(null);

  /// Tour only: holds the exit at this many ms (null runs freely), so a
  /// screenshot can catch a transition frame.
  @visibleForTesting
  static final debugHoldExitMs = ValueNotifier<double?>(null);

  /// Tour only: the exit's target rect, read from the viewer.
  @visibleForTesting
  static final debugTarget = ValueNotifier<Rect?>(null);

  /// Before pushing an intro (not during a build): hide the toolbar, the
  /// panes and the viewer's artwork until the exit brings them in.
  static void prepare() {
    visible.value = true;
    IntroStage.panes.value = 0;
    IntroStage.hideViewerArt.value = true;
  }

  @override
  State<IntroPage> createState() => _IntroPageState();
}

// §1.7 / §5.1 timings (ms) and curves.
const _out = Cubic(.22, 1, .36, 1);
const _textOut = Cubic(.37, 0, .63, 1);
const _shrink = Cubic(.32, .72, 0, 1);
const _entryMs = 1470.0; // text ends 250 + 2 × 60 + 400 = 770, hint 1070–1470
// The overlay ends with the shrink at 1200 ms; the native toolbar fades in
// over the next 200 ms (1200–1400).
const _exitMs = 1200.0;
const _textMs = 450.0, _shrinkStart = 450.0, _shrinkMs = 750.0;
const _paneStart = _shrinkStart + .45 * _shrinkMs, _paneMs = 400.0;

class _IntroPageState extends State<IntroPage> with TickerProviderStateMixin {
  late final AnimationController _entry = AnimationController(
      vsync: this, duration: Duration(milliseconds: widget.reduceMotion ? 200 : _entryMs.round()));
  late final AnimationController _exit = AnimationController(
      vsync: this, duration: Duration(milliseconds: widget.reduceMotion ? 200 : _exitMs.round()))
    ..addListener(_onExitTick)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) _finish();
    });

  final _focusNode = FocusNode();
  final _measurer = PainterMeasurer();

  void _onHold() {
    final ms = IntroPage.debugHoldExitMs.value;
    if (!_leaving) return;
    if (ms == null) {
      if (!_exit.isCompleted) _exit.forward();
    } else {
      _exit.stop();
      _exit.value = (ms / _exitMs).clamp(0.0, .99999);
    }
  }

  @override
  void initState() {
    super.initState();
    IntroPage.debugHoldExitMs.addListener(_onHold);
  }
  bool _started = false;
  bool _leaving = false;
  bool _imageArrived = false;
  bool _finished = false;

  late final ArtAsset _asset =
      widget.artwork.assets[AssetVariant.hd] ?? widget.artwork.assets[AssetVariant.read] ?? widget.artwork.thumb;
  late ImageProvider _image;
  late IntroTexts _texts;
  IntroLayoutEngine? _engine;
  IntroLayout? _layout;
  IntroStyle? _style;
  bool? _fallback;
  Size _size = Size.zero;
  Timer? _resize;

  // Exit geometry, captured when the exit starts.
  Rect? _target;
  Rect? _startArt;
  Size _exitSize = Size.zero;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final s = AppScope.read(context);
    final a = widget.artwork;
    _image = s.imageFor(_asset);
    _texts = IntroTexts.of(title: a.title, artist: a.artist, year: a.year, dateLine: s.introDateLine);
    _preload();
  }

  /// §1.7: decode the image (at most 1.5 s) and load the subject data.
  Future<void> _preload() async {
    final s = AppScope.read(context);
    final focusF = s.focusFor(widget.artwork);
    final imageF = precacheImage(_image, context)
        .then<void>((_) => _imageArrived = true)
        .timeout(const Duration(milliseconds: 1500), onTimeout: () {});
    final focus = await focusF ?? FocusData.neutral();
    await imageF;
    if (!mounted) return;
    setState(() {
      _engine = IntroLayoutEngine(
        focus: focus,
        image: Size(_asset.width.toDouble(), _asset.height.toDouble()),
        device: IntroDevice.mac,
        measurer: _measurer,
      );
    });
    if (!_imageArrived) {
      // Fades in when it arrives (§1.7).
      precacheImage(_image, context).then((_) {
        if (mounted) setState(() => _imageArrived = true);
      });
    }
    _entry.forward();
  }

  @override
  void dispose() {
    IntroPage.debugHoldExitMs.removeListener(_onHold);
    _resize?.cancel();
    // Not during finalizeTree: listeners rebuild the shell.
    SchedulerBinding.instance.addPostFrameCallback((_) {
      IntroPage.visible.value = false;
      IntroStage.panes.value = 1;
      IntroStage.hideViewerArt.value = false;
    });
    _entry.dispose();
    _exit.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  // ---- layout ----------------------------------------------------------------

  IntroLayout? _layoutFor(Size size) {
    final engine = _engine;
    if (engine == null || size.isEmpty) return null;
    final current = _layout;
    if (current == null) {
      final l = engine.solve(size, _texts);
      _layout = l;
      _style = l.style;
      _fallback = l.fallback;
      _size = size;
      IntroPage.debugLayout.value = l;
      _warnResolution(engine, size);
      return l;
    }
    if (size != _size) {
      _size = size;
      if (_leaving) {
        // §5.3: resizing during the exit jumps to the end.
        if (_exit.isAnimating) WidgetsBinding.instance.addPostFrameCallback((_) => _exit.value = 1);
      } else {
        // §1.3 / §1.5: re-solve 100 ms after the drag settles, same layout;
        // move the text only when the new place is clearly better.
        _resize?.cancel();
        _resize = Timer(const Duration(milliseconds: 100), () {
          if (!mounted) return;
          setState(() {
            _layout = engine.solve(_size, _texts, style: _style, fallback: _fallback, previous: _layout);
            IntroPage.debugLayout.value = _layout;
          });
        });
      }
    }
    return engine.reproject(current, size);
  }

  /// D10: a low-resolution image still fills the window; note it in debug.
  void _warnResolution(IntroLayoutEngine engine, Size size) {
    if (!kDebugMode) return;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final scale = IntroLayoutEngine.cover(engine.image, size, .5).s * dpr;
    if (scale > 2) {
      debugPrint('intro: ${widget.artwork.id} upscaled ×${scale.toStringAsFixed(1)} '
          '(${_asset.width} × ${_asset.height} px for ${size.width.round()} × ${size.height.round()} pt @${dpr}x)');
    }
  }

  // ---- exit (§5) -------------------------------------------------------------

  void _leave() {
    if (_leaving) {
      // A second press during the exit jumps to the end (§5.3).
      if (_exit.isAnimating) _exit.value = 1;
      return;
    }
    _leaving = true;
    AppScope.read(context).markIntroShown();
    ViewerCommands.resetToFit();
    _target = ViewerCommands.fitRectGlobal();
    IntroPage.debugTarget.value = _target;
    final l = _layout;
    _startArt = l?.imageRect;
    _exitSize = _size;
    if (_entry.isAnimating) _entry.value = 1; // text is fully in when it starts fading
    if (widget.reduceMotion || _target == null || l == null) {
      // 200 ms cross-fade (reduce motion), or nothing to fly to.
      IntroStage.panes.value = 1;
      IntroStage.hideViewerArt.value = false;
    }
    if (IntroPage.debugHoldExitMs.value != null) {
      _onHold();
    } else {
      _exit.forward();
    }
  }

  double get _exitMsNow => _exit.value * _exitMs;

  void _onExitTick() {
    if (widget.reduceMotion || _target == null) return;
    final ms = _exitMsNow;
    IntroStage.panes.value = _out.transform(((ms - _paneStart) / _paneMs).clamp(0.0, 1.0));
  }

  bool _toolbarFading = false;

  void _finish() {
    if (_finished) return;
    _finished = true;
    // The viewer shows its own artwork first, the overlay goes next frame.
    IntroStage.hideViewerArt.value = false;
    IntroStage.panes.value = 1;
    if (!_toolbarFading) {
      _toolbarFading = true;
      MacWindow.fadeInToolbarNext(const Duration(milliseconds: 200));
    }
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop();
    });
  }

  // ---- build -------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final c = DayArtColors.of(context);
    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: (_, e) {
        if (e is KeyDownEvent &&
            (e.logicalKey == LogicalKeyboardKey.enter ||
                e.logicalKey == LogicalKeyboardKey.space ||
                e.logicalKey == LogicalKeyboardKey.escape ||
                e.logicalKey == LogicalKeyboardKey.numpadEnter)) {
          _leave();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _leave,
        child: LayoutBuilder(builder: (context, box) {
          final size = box.biggest;
          final l = _layoutFor(size);
          return AnimatedBuilder(
            animation: Listenable.merge([_entry, _exit]),
            builder: (context, _) => _frame(context, c, size, l),
          );
        }),
      ),
    );
  }

  Widget _frame(BuildContext context, DayArtColors c, Size size, IntroLayout? l) {
    final reduce = widget.reduceMotion;
    final e = _entry.value * (reduce ? 200 : _entryMs);
    final x = _exitMsNow;
    final flying = _leaving && !reduce && _target != null && l != null;

    double entry(double start, double dur) => reduce ? _entry.value : _out.transform(((e - start) / dur).clamp(0.0, 1.0));
    // §5.1 A: text, hint and scrim fade together.
    final textExit = !_leaving ? 1.0 : (reduce ? 1 - _exit.value : 1 - _textOut.transform((x / _textMs).clamp(0.0, 1.0)));
    // Shrink progress.
    final p = flying ? ((x - _shrinkStart) / _shrinkMs).clamp(0.0, 1.0) : 0.0;
    final shrink = _shrink.transform(p);
    // The opaque backdrop: until the artwork starts to shrink.
    final backdrop = !_leaving ? 1.0 : (flying ? (p > 0 ? 0.0 : 1.0) : 1 - _exit.value);

    final children = <Widget>[
      Positioned.fill(child: Opacity(opacity: backdrop, child: ColoredBox(color: c.bg))),
    ];

    if (l != null) {
      final imageIn = entry(0, 600);
      final imageOpacity = (_imageArrived ? imageIn : 0.0) * (flying || !_leaving ? 1 : 1 - _exit.value);
      if (flying) {
        children.add(_flyingArtwork(l, size, shrink, p));
      } else {
        final scale = reduce ? 1.0 : 1.02 - .02 * imageIn;
        children.add(Positioned.fill(
          child: Opacity(
            opacity: imageOpacity,
            child: Transform.scale(scale: scale, child: _artwork(l, size)),
          ),
        ));
      }
      final blockIn = [for (var i = 0; i < 3; i++) entry(250 + 60.0 * i, 400)];
      final hintIn = entry(1070, 400);
      if (l.scrim) {
        children.add(_scrim(l, (reduce ? _entry.value : entry(250, 520)) * textExit));
      }
      children.add(_textBlock(l, blockIn, textExit, reduce));
      children.add(Positioned.fromRect(
        rect: l.hintBox.inflate(2),
        child: Center(
          child: Opacity(
            opacity: hintIn * textExit,
            child: Text(_texts.hint,
                style: IntroStyles.hint(l.hintLight
                    ? IntroStyles.lightText.withValues(alpha: .82)
                    : IntroStyles.darkText.withValues(alpha: .78))),
          ),
        ),
      ));
    }
    return Stack(clipBehavior: Clip.hardEdge, children: children);
  }

  /// The covering artwork, or the §1.6 fallback (fitted over a blurred copy).
  Widget _artwork(IntroLayout l, Size size) {
    final img = Image(image: _image, fit: BoxFit.fill, filterQuality: FilterQuality.medium, gaplessPlayback: true);
    if (!l.fallback) {
      return Stack(children: [Positioned.fromRect(rect: l.imageRect, child: img)]);
    }
    final cover = IntroLayoutEngine.cover(_engine!.image, size, .5).rect;
    return Stack(children: [
      Positioned.fromRect(
        rect: cover,
        child: ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: 60, sigmaY: 60, tileMode: TileMode.clamp), child: img),
      ),
      const Positioned.fill(child: ColoredBox(color: Color(0x4D000000))),
      Positioned.fromRect(rect: l.imageRect, child: HungArtwork(image: _image)),
    ]);
  }

  /// §5.2: A(e) centre linear, width logarithmic; crop C(e) = lerp(window,
  /// target, e) ∩ A(e). The hung shadow comes in over the last 40 %.
  Widget _flyingArtwork(IntroLayout l, Size size, double e, double p) {
    final a0 = _startArt ?? l.imageRect, a1 = _target!;
    final w = math.exp(ui.lerpDouble(math.log(a0.width), math.log(a1.width), e)!);
    final h = w * a0.height / a0.width;
    final center = Offset.lerp(a0.center, a1.center, e)!;
    final a = Rect.fromCenter(center: center, width: w, height: h);
    final c0 = l.fallback ? a0 : Offset.zero & _exitSize;
    final crop = Rect.lerp(c0, a1, e)!.intersect(a);
    final sh = ((p - .6) / .4).clamp(0.0, 1.0);
    final img = Image(image: _image, fit: BoxFit.fill, filterQuality: FilterQuality.medium, gaplessPlayback: true);
    return Stack(children: [
      if (l.fallback)
        Positioned.fill(
          child: Opacity(
            opacity: 1 - e,
            child: Stack(children: [
              Positioned.fromRect(
                rect: IntroLayoutEngine.cover(_engine!.image, _exitSize, .5).rect,
                child: ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: 60, sigmaY: 60), child: img),
              ),
              const Positioned.fill(child: ColoredBox(color: Color(0x4D000000))),
            ]),
          ),
        ),
      Positioned.fromRect(
        rect: crop,
        child: DecoratedBox(
          decoration: BoxDecoration(boxShadow: [
            BoxShadow(color: const Color(0x40000000).withValues(alpha: .25 * sh), offset: const Offset(0, 1), blurRadius: 2),
            BoxShadow(color: const Color(0x2E000000).withValues(alpha: .18 * sh), offset: const Offset(0, 16), blurRadius: 40),
          ]),
          child: ClipRect(
            child: OverflowBox(
              alignment: Alignment.topLeft,
              minWidth: a.width,
              maxWidth: a.width,
              minHeight: a.height,
              maxHeight: a.height,
              child: Transform.translate(offset: a.topLeft - crop.topLeft, child: img),
            ),
          ),
        ),
      ),
    ]);
  }

  /// Set 1 local radial scrim: 1.9 × 2.1 the text box (§1.5.2).
  Widget _scrim(IntroLayout l, double opacity) {
    final b = l.textBox;
    final w = b.width * 1.9, h = b.height * 2.1;
    final col = l.lightText ? const Color(0x6B000000) : const Color(0x80FFFFFF);
    return Positioned(
      left: b.center.dx - w / 2,
      top: b.center.dy - h / 2,
      width: w,
      height: h,
      child: IgnorePointer(
        child: Opacity(
          opacity: opacity,
          child: Transform.scale(
            scaleX: w / h,
            child: OverflowBox(
              minWidth: h,
              maxWidth: h,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(colors: [col, col.withValues(alpha: 0)], stops: const [0, 1]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _textBlock(IntroLayout l, List<double> lineIn, double textExit, bool reduce) {
    final roomy = l.style == IntroStyle.roomy;
    Widget line(int i, Widget child) => Opacity(
          opacity: lineIn[i] * textExit,
          child: Transform.translate(offset: Offset(0, reduce ? 0 : 8 * (1 - lineIn[i])), child: child),
        );

    if (!roomy) {
      final col = l.lightText ? IntroStyles.lightText : IntroStyles.darkText;
      final shadow = l.lightText
          ? introShadow(lightText: true, blur: 3, alpha: .42)
          : introShadow(lightText: false, blur: 2, alpha: .30);
      TextStyle s(TextStyle t) => t.copyWith(shadows: shadow);
      return Positioned(
        left: l.textBox.left,
        top: l.textBox.top,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          line(0, Text(_texts.dateLine, maxLines: 1, softWrap: false, style: s(IntroStyles.cornerDate(col)))),
          const SizedBox(height: IntroStyles.cornerTitleGap),
          line(1, Text(_texts.title, maxLines: 1, softWrap: false, style: s(IntroStyles.cornerTitle(col)))),
          const SizedBox(height: IntroStyles.cornerArtistGap),
          line(2, Text(_texts.artistLine, maxLines: 1, softWrap: false, style: s(IntroStyles.cornerArtist(col)))),
        ]),
      );
    }

    final col = Color(0xFF000000 | l.textRgb);
    final shadow = introShadow(lightText: l.lightText, blur: 3, alpha: l.lightText ? .5 : .45);
    final titleStyle = IntroStyles.roomyTitle(l.titleSize!, col).copyWith(shadows: l.titleShadow ? shadow : null);
    final smallShadow = l.titleShadow || l.smallShadow ? shadow : null;
    if (l.vertical) {
      return Positioned.fromRect(
        rect: l.textBox,
        child: CustomPaint(
          painter: _VerticalBlockPainter(
            texts: _texts,
            titleSize: l.titleSize!,
            color: col,
            titleShadow: l.titleShadow ? shadow : null,
            smallShadow: smallShadow,
            lineIn: [for (final v in lineIn) v * textExit],
            rise: reduce ? 0 : 8,
          ),
        ),
      );
    }
    return Positioned(
      left: l.textBox.left,
      top: l.textBox.top,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        line(0, Text(_texts.title, maxLines: 1, softWrap: false, style: titleStyle)),
        const SizedBox(height: IntroStyles.roomyArtistGap),
        line(1,
            Text(_texts.artistLine, maxLines: 1, softWrap: false, style: IntroStyles.roomyArtist(col).copyWith(shadows: smallShadow))),
        const SizedBox(height: IntroStyles.roomyDateGap),
        line(2,
            Text(_texts.dateLine, maxLines: 1, softWrap: false, style: IntroStyles.roomyDate(col).copyWith(shadows: smallShadow))),
      ]),
    );
  }
}

/// Set 2 vertical block: title, artist and date columns right to left.
class _VerticalBlockPainter extends CustomPainter {
  _VerticalBlockPainter({
    required this.texts,
    required this.titleSize,
    required this.color,
    required this.titleShadow,
    required this.smallShadow,
    required this.lineIn,
    required this.rise,
  });

  final IntroTexts texts;
  final double titleSize;
  final Color color;
  final List<ui.Shadow>? titleShadow, smallShadow;
  final List<double> lineIn;
  final double rise;

  @override
  void paint(Canvas canvas, Size size) {
    Color a(double o) => color.withValues(alpha: color.a * o);
    final cols = VerticalColumns(
      VerticalColumn(texts.title, IntroStyles.roomyTitle(titleSize, a(lineIn[0])).copyWith(shadows: titleShadow),
          (titleSize * 1.08).roundToDouble()),
      VerticalColumn(texts.artistLine, IntroStyles.roomyArtist(a(lineIn[1])).copyWith(shadows: smallShadow), 26),
      VerticalColumn(texts.dateLine, IntroStyles.roomyDate(a(lineIn[2])).copyWith(shadows: smallShadow), 20),
    );
    final x = cols.columnX;
    cols.title.paint(canvas, Offset(x.title, rise * (1 - lineIn[0])));
    cols.artist.paint(canvas, Offset(x.artist, rise * (1 - lineIn[1])));
    cols.date.paint(canvas, Offset(x.date, rise * (1 - lineIn[2])));
    cols.dispose();
  }

  @override
  bool shouldRepaint(_VerticalBlockPainter old) =>
      old.lineIn.join() != lineIn.join() || old.color != color || old.titleSize != titleSize;
}
