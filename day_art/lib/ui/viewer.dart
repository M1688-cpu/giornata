// The wall (赏画页): one artwork and zoom. The toolbar above it lives in the
// shell (wall_toolbar.dart); the viewer publishes its zoom state through
// ViewerStatus and receives commands through ViewerCommands.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../platform/mac_window.dart';
import '../theme/tokens.dart';
import 'intro.dart';
import 'widgets.dart';

/// Zoom state of the visible viewer, for the toolbar.
@immutable
class ViewerStatus {
  const ViewerStatus({
    required this.zoomLabel,
    required this.canZoomIn,
    required this.canZoomOut,
    required this.overArtwork,
  });
  final String zoomLabel;
  final bool canZoomIn;
  final bool canZoomOut;
  final bool overArtwork;

  static final current = ValueNotifier<ViewerStatus?>(null);

  @override
  bool operator ==(Object other) =>
      other is ViewerStatus &&
      other.zoomLabel == zoomLabel &&
      other.canZoomIn == canZoomIn &&
      other.canZoomOut == canZoomOut &&
      other.overArtwork == overArtwork;

  @override
  int get hashCode => Object.hash(zoomLabel, canZoomIn, canZoomOut, overArtwork);
}

/// Menu-bar / toolbar commands routed to the visible viewer.
class ViewerCommands {
  ViewerCommands._();
  static _ViewerPageState? _active;

  static void zoomIn() => _active?._zoomBy(1.25);
  static void zoomOut() => _active?._zoomBy(0.8);
  static void toggleFit() => _active?._toggleFit();
  static void fit() => _active?._fit();
  static bool get available => _active != null;

  /// Identity transform at once (the intro exit flies to the fit rect).
  static void resetToFit() {
    final v = _active;
    if (v == null) return;
    v._anim.stop();
    v._tc.value = Matrix4.identity();
  }

  /// The fit rect in window coordinates, from the laid-out viewer (§5.2).
  static Rect? fitRectGlobal() {
    final v = _active;
    final box = v?.context.findRenderObject() as RenderBox?;
    if (v == null || box == null || !box.hasSize || v._fitRect.isEmpty) return null;
    return v._fitRect.shift(box.localToGlobal(Offset.zero));
  }

  /// The image as shown now (zoom and pan included), in window coordinates.
  static Rect? shownRectGlobal() {
    final fit = fitRectGlobal();
    final v = _active;
    if (fit == null || v == null) return null;
    final box = v.context.findRenderObject()! as RenderBox;
    final origin = box.localToGlobal(Offset.zero);
    return MatrixUtils.transformRect(v._tc.value, v._fitRect).shift(origin);
  }

  /// The viewer's own area (the wall), in window coordinates.
  static Rect? viewportGlobal() {
    final box = _active?.context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }
}

/// Top of the fit area (toolbar 16 + 32 + 16).
const double _toolbarBottom = 64;
const double _metaHeight = 48;
const double _sideMargin = 32;

class ViewerPage extends StatefulWidget {
  const ViewerPage({super.key, required this.artwork});
  final Artwork artwork;

  @override
  State<ViewerPage> createState() => _ViewerPageState();
}

class _ViewerPageState extends State<ViewerPage> with SingleTickerProviderStateMixin {
  final _tc = TransformationController();
  late final AnimationController _anim =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 260));
  Animation<Matrix4>? _matrixAnim;
  Size _viewport = Size.zero;
  Rect _fitRect = Rect.zero;

  // Fullscreen idle fade of the meta line (the native toolbar auto-hides).
  Timer? _idle;
  bool _chromeVisible = true;

  @override
  void initState() {
    super.initState();
    ViewerCommands._active = this;
    _tc.addListener(_onTransform);
    _anim.addListener(() {
      if (_matrixAnim != null) _tc.value = _matrixAnim!.value;
    });
    MacWindow.state.addListener(_poke);
  }

  @override
  void didUpdateWidget(ViewerPage old) {
    super.didUpdateWidget(old);
    if (old.artwork.id != widget.artwork.id) _tc.value = Matrix4.identity();
  }

  @override
  void dispose() {
    if (ViewerCommands._active == this) {
      ViewerCommands._active = null;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (ViewerCommands._active == null) ViewerStatus.current.value = null;
      });
    }
    MacWindow.state.removeListener(_poke);
    _idle?.cancel();
    _tc.dispose();
    _anim.dispose();
    super.dispose();
  }

  void _onTransform() => setState(() {});

  // ---- zoom ---------------------------------------------------------------

  double get _scale => _tc.value.getMaxScaleOnAxis();

  /// Display percentage: 100% = one image pixel per physical pixel.
  double get _percent {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final px = widget.artwork.read.width;
    if (px == 0 || _fitRect.width == 0) return 1;
    return _scale * _fitRect.width * dpr / px;
  }

  double get _scaleFor100 {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    if (_fitRect.width == 0) return 1;
    return widget.artwork.read.width / (_fitRect.width * dpr);
  }

  double get _minScale => math.min(1, _scaleFor100);
  double get _maxScale => math.max(8, _scaleFor100 * 4);

  bool get _isFit => (_scale - 1).abs() < 0.01;

  void _animateTo(Matrix4 target) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _tc.value = target;
      return;
    }
    _matrixAnim = Matrix4Tween(begin: _tc.value.clone(), end: target)
        .animate(CurvedAnimation(parent: _anim, curve: Curves.easeOutCubic));
    _anim.forward(from: 0);
  }

  Matrix4 _scaledAround(double newScale, Offset focal) {
    final s = newScale.clamp(_minScale, _maxScale) / _scale;
    return Matrix4.identity()
      ..translateByDouble(focal.dx, focal.dy, 0, 1)
      ..scaleByDouble(s, s, 1, 1)
      ..translateByDouble(-focal.dx, -focal.dy, 0, 1)
      ..multiply(_tc.value);
  }

  void _zoomBy(double f) => _animateTo(_scaledAround(_scale * f, _fitRect.center));

  void _fit() => _animateTo(Matrix4.identity());

  void _toggleFit([Offset? focal]) {
    if (_isFit) {
      final target = (_scaleFor100 - 1).abs() < 0.05 ? 2.0 : _scaleFor100;
      _animateTo(_scaledAround(target, focal ?? _fitRect.center));
    } else {
      _fit();
    }
  }

  void _publishStatus() {
    final status = ViewerStatus(
      zoomLabel: _isFit ? '适合' : '${(_percent * 100).round()}%',
      canZoomIn: _scale < _maxScale - 0.001,
      canZoomOut: _scale > _minScale + 0.001,
      overArtwork: !_isFit && _scale > 1,
    );
    if (ViewerStatus.current.value == status) return;
    // Listeners rebuild the shell; never notify during this build.
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted) ViewerStatus.current.value = status;
    });
  }

  // ---- chrome -------------------------------------------------------------

  void _poke() {
    _idle?.cancel();
    if (!_chromeVisible) setState(() => _chromeVisible = true);
    if (MacWindow.state.value.fullScreen) {
      _idle = Timer(const Duration(milliseconds: 2500), () {
        if (mounted) setState(() => _chromeVisible = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = DayArtColors.of(context);
    final art = widget.artwork;

    return MouseRegion(
      onHover: (_) => _poke(),
      child: LayoutBuilder(builder: (context, box) {
        _viewport = box.biggest;
        _fitRect = _computeFit(box.biggest, art.aspect);
        _publishStatus();

        return Stack(children: [
          // Drag strip behind the (Flutter) toolbar; the native toolbar
          // handles dragging itself.
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: _toolbarBottom,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: (_) => MacWindow.startDrag(),
              onDoubleTap: MacWindow.zoomWindow,
            ),
          ),
          Positioned.fill(
            child: GestureDetector(
              onDoubleTapDown: (d) => _toggleFit(d.localPosition),
              onDoubleTap: () {},
              onTap: _poke,
              child: InteractiveViewer(
                transformationController: _tc,
                minScale: _minScale,
                maxScale: _maxScale,
                boundaryMargin: const EdgeInsets.all(double.infinity),
                clipBehavior: Clip.none,
                onInteractionStart: (_) => _anim.stop(),
                child: SizedBox.fromSize(
                  size: _viewport,
                  child: Stack(children: [
                    Positioned.fromRect(
                      rect: _fitRect,
                      // Hidden while the intro's copy stands in for it.
                      child: ValueListenableBuilder(
                        valueListenable: IntroStage.hideViewerArt,
                        builder: (context, hide, child) => Opacity(opacity: hide ? 0 : 1, child: child),
                        child: HungArtwork(image: s.imageFor(art.read)),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          ),
          // Meta line.
          Positioned(
            left: 24,
            right: 24,
            bottom: 20,
            child: IgnorePointer(
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 300),
                opacity: _chromeVisible ? 1 : 0,
                child: Row(children: [
                  Text(art.id, style: DayArtType.monoStyle(12, c.t3)),
                  const Spacer(),
                  Text('${art.read.width} × ${art.read.height} px · ${art.isUserImport ? '阅读图' : '预览图'}',
                      style: DayArtType.monoStyle(12, c.t3)),
                ]),
              ),
            ),
          ),
        ]);
      }),
    );
  }

  Rect _computeFit(Size size, double aspect) {
    final area = Rect.fromLTRB(_sideMargin, _toolbarBottom, size.width - _sideMargin,
        size.height - _metaHeight);
    if (area.width <= 0 || area.height <= 0) return Rect.zero;
    var w = area.width;
    var h = w / aspect;
    if (h > area.height) {
      h = area.height;
      w = h * aspect;
    }
    return Rect.fromCenter(center: area.center, width: w, height: h);
  }
}
