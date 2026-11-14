// Design tokens for Set A「展墙」.
//
// Shapes follow plan §2.2: one radius for every container (equal to the
// macOS 27 window corner, read at launch, default 16), capsules for 32 pt
// controls, and square artwork. All rounded shapes use continuous curvature
// (RoundedSuperellipseBorder). Components must reference these tokens and
// never write a literal radius; test/shape_lint_test.dart enforces that.

import 'package:material_ui/material_ui.dart';

class DayArtShapes {
  DayArtShapes._();

  /// Window corner radius in logical points. Updated from the native side at
  /// launch (see platform/mac_window.dart); 16 if it cannot be read.
  static double windowRadius = 16;

  /// Height of every control (buttons, search field, chips, glass groups).
  static const double controlHeight = 32;

  static double get containerRadius => windowRadius;
  static double get controlRadius => controlHeight / 2;

  static BorderRadius get containerBorderRadius =>
      BorderRadius.all(Radius.circular(containerRadius));
  static BorderRadius get controlBorderRadius =>
      BorderRadius.all(Radius.circular(controlRadius));

  /// Cards, popovers, dialogs, settings panels, gallery placeholder.
  static ShapeBorder container({BorderSide side = BorderSide.none}) =>
      RoundedSuperellipseBorder(borderRadius: containerBorderRadius, side: side);

  /// Capsule for 32 pt controls.
  static ShapeBorder control({BorderSide side = BorderSide.none}) =>
      RoundedSuperellipseBorder(borderRadius: controlBorderRadius, side: side);

  /// Artwork is never rounded (decided 2026-11-12).
  static const ShapeBorder artwork = RoundedRectangleBorder();
}

/// Layout constants (4 pt grid).
class DayArtSizes {
  DayArtSizes._();
  static const double sidebarWidth = 248;
  static const double infoWidth = 344;

  /// Space reserved for the traffic lights when the sidebar is collapsed.
  static const double trafficLightInset = 78;

  /// Height of the transparent title bar area.
  static const double titleBarHeight = 52;
}

/// The four Set A palettes, ported from design-refs/set-a.html.
enum DayArtPalette { lime, linen, graphite, night }

extension DayArtPaletteName on DayArtPalette {
  String get label => switch (this) {
        DayArtPalette.lime => '石灰',
        DayArtPalette.linen => '亚麻',
        DayArtPalette.graphite => '石墨',
        DayArtPalette.night => '夜展',
      };
  String get description => switch (this) {
        DayArtPalette.lime => '浅 · 朱砂',
        DayArtPalette.linen => '浅 · 赭石',
        DayArtPalette.graphite => '深 · 朱砂',
        DayArtPalette.night => '深 · 金箔',
      };
}

@immutable
class DayArtColors extends ThemeExtension<DayArtColors> {
  const DayArtColors({
    required this.brightness,
    required this.bg,
    required this.s1,
    required this.s2,
    required this.t1,
    required this.t2,
    required this.t3,
    required this.line,
    required this.accent,
    required this.onAccent,
    required this.button,
    required this.onButton,
    required this.glass,
    required this.glassEdge,
    required this.glassHighlight,
    required this.glassShadow,
  });

  final Brightness brightness;

  /// Wall.
  final Color bg;

  /// Raised surface (label card) and recessed surface (fields, note cards).
  final Color s1;
  final Color s2;

  /// Text, three levels.
  final Color t1;
  final Color t2;
  final Color t3;
  final Color line;
  final Color accent;
  final Color onAccent;
  final Color button;
  final Color onButton;
  final Color glass;
  final Color glassEdge;
  final Color glassHighlight;
  final List<BoxShadow> glassShadow;

  static DayArtColors of(BuildContext context) =>
      Theme.of(context).extension<DayArtColors>()!;

  static const _lightGlassShadow = [
    BoxShadow(color: Color(0x0D000000), offset: Offset(0, 1), blurRadius: 2),
    BoxShadow(color: Color(0x14000000), offset: Offset(0, 8), blurRadius: 24),
  ];

  static DayArtColors forPalette(DayArtPalette p) => switch (p) {
        DayArtPalette.lime => const DayArtColors(
            brightness: Brightness.light,
            bg: Color(0xFFF1F1EF),
            s1: Color(0xFFFFFFFF),
            s2: Color(0xFFE9E9E7),
            t1: Color(0xFF171717),
            t2: Color(0xFF525252),
            t3: Color(0xFF737373),
            line: Color(0x14171717),
            accent: Color(0xFFA8371F),
            onAccent: Color(0xFFFFFFFF),
            button: Color(0xFF171717),
            onButton: Color(0xFFFFFFFF),
            glass: Color(0x99FFFFFF),
            glassEdge: Color(0x14171717),
            glassHighlight: Color(0xF2FFFFFF),
            glassShadow: _lightGlassShadow,
          ),
        DayArtPalette.linen => const DayArtColors(
            brightness: Brightness.light,
            bg: Color(0xFFF0ECE4),
            s1: Color(0xFFFDFBF7),
            s2: Color(0xFFE8E2D7),
            t1: Color(0xFF1F1B16),
            t2: Color(0xFF5E554A),
            t3: Color(0xFF7B7266),
            line: Color(0x141F1B16),
            accent: Color(0xFF7D5A12),
            onAccent: Color(0xFFFFFFFF),
            button: Color(0xFF1F1B16),
            onButton: Color(0xFFFDFBF7),
            glass: Color(0x99FDFBF7),
            glassEdge: Color(0x141F1B16),
            glassHighlight: Color(0xF2FFFFFF),
            glassShadow: _lightGlassShadow,
          ),
        DayArtPalette.graphite => const DayArtColors(
            brightness: Brightness.dark,
            bg: Color(0xFF141415),
            s1: Color(0xFF19191B),
            s2: Color(0xFF232325),
            t1: Color(0xFFEDEDED),
            t2: Color(0xFFA1A1A6),
            t3: Color(0xFF85858B),
            line: Color(0x14EDEDED),
            accent: Color(0xFFE8785D),
            onAccent: Color(0xFF141415),
            button: Color(0xFFEDEDED),
            onButton: Color(0xFF141415),
            glass: Color(0x99262628),
            glassEdge: Color(0x1AFFFFFF),
            glassHighlight: Color(0x29FFFFFF),
            glassShadow: [
              BoxShadow(color: Color(0x66000000), offset: Offset(0, 8), blurRadius: 24),
            ],
          ),
        DayArtPalette.night => const DayArtColors(
            brightness: Brightness.dark,
            bg: Color(0xFF0B0D14),
            s1: Color(0xFF11141C),
            s2: Color(0xFF1A1E28),
            t1: Color(0xFFEEF0F5),
            t2: Color(0xFFA3A9B8),
            t3: Color(0xFF7A8296),
            line: Color(0x14EEF0F5),
            accent: Color(0xFFD1AB62),
            onAccent: Color(0xFF0B0D14),
            button: Color(0xFFEEF0F5),
            onButton: Color(0xFF0B0D14),
            glass: Color(0x991A1E28),
            glassEdge: Color(0x1AFFFFFF),
            glassHighlight: Color(0x29FFFFFF),
            glassShadow: [
              BoxShadow(color: Color(0x73000000), offset: Offset(0, 8), blurRadius: 24),
            ],
          ),
      };

  @override
  DayArtColors copyWith() => this;

  @override
  DayArtColors lerp(DayArtColors? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return DayArtColors(
      brightness: t < 0.5 ? brightness : other.brightness,
      bg: l(bg, other.bg),
      s1: l(s1, other.s1),
      s2: l(s2, other.s2),
      t1: l(t1, other.t1),
      t2: l(t2, other.t2),
      t3: l(t3, other.t3),
      line: l(line, other.line),
      accent: l(accent, other.accent),
      onAccent: l(onAccent, other.onAccent),
      button: l(button, other.button),
      onButton: l(onButton, other.onButton),
      glass: l(glass, other.glass),
      glassEdge: l(glassEdge, other.glassEdge),
      glassHighlight: l(glassHighlight, other.glassHighlight),
      glassShadow: t < 0.5 ? glassShadow : other.glassShadow,
    );
  }
}

/// Typography: system sans for UI, Songti for titles and the viewing tip,
/// monospace for years, pixels and stable IDs.
class DayArtType {
  DayArtType._();
  static const serif = 'Songti SC';
  static const serifFallback = ['Noto Serif SC', 'STSong', 'serif'];
  static const mono = 'SF Mono';
  static const monoFallback = ['Menlo', 'Monaco', 'monospace'];

  static TextStyle serifStyle(double size, double height, Color color,
          {FontWeight weight = FontWeight.w500}) =>
      TextStyle(
        fontFamily: serif,
        fontFamilyFallback: serifFallback,
        fontSize: size,
        height: height / size,
        fontWeight: weight,
        color: color,
      );

  static TextStyle monoStyle(double size, Color color) => TextStyle(
        fontFamily: mono,
        fontFamilyFallback: monoFallback,
        fontSize: size,
        height: 16 / size,
        color: color,
        fontFeatures: const [FontFeature.tabularFigures()],
      );
}

ThemeData buildTheme(DayArtPalette palette) {
  final c = DayArtColors.forPalette(palette);
  final base = ThemeData(
    brightness: c.brightness,
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: c.accent,
      brightness: c.brightness,
      surface: c.s1,
      primary: c.accent,
    ),
    scaffoldBackgroundColor: c.bg,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    hoverColor: c.line,
    fontFamilyFallback: const ['PingFang SC'],
  );
  return base.copyWith(
    extensions: [c],
    textTheme: base.textTheme.apply(bodyColor: c.t1, displayColor: c.t1),
    dividerColor: c.line,
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 600),
      decoration: ShapeDecoration(color: c.button, shape: DayArtShapes.control()),
      textStyle: TextStyle(color: c.onButton, fontSize: 12),
    ),
  );
}
