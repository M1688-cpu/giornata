// Bridge to the native window (macos/Runner/MainFlutterWindow.swift).

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data/focus.dart';
import '../theme/tokens.dart';
import '../ui/wall_toolbar.dart';

class WindowState {
  const WindowState({
    this.cornerRadius = 16,
    this.fullScreen = false,
    this.reduceTransparency = false,
    this.increaseContrast = false,
    this.nativeGlass = false,
  });

  final double cornerRadius;
  final bool fullScreen;
  final bool reduceTransparency;
  final bool increaseContrast;

  /// NSGlassEffectView is available (macOS 26+). False in unit tests, which
  /// then draw the Flutter fallback (settings plan §7.1, plan C).
  final bool nativeGlass;

  WindowState copyWith({bool? fullScreen}) => WindowState(
        cornerRadius: cornerRadius,
        fullScreen: fullScreen ?? this.fullScreen,
        reduceTransparency: reduceTransparency,
        increaseContrast: increaseContrast,
        nativeGlass: nativeGlass,
      );

  static WindowState fromMap(Map<Object?, Object?> m) => WindowState(
        cornerRadius: (m['cornerRadius'] as num?)?.toDouble() ?? 16,
        fullScreen: m['fullScreen'] as bool? ?? false,
        reduceTransparency: m['reduceTransparency'] as bool? ?? false,
        increaseContrast: m['increaseContrast'] as bool? ?? false,
        nativeGlass: m['nativeGlass'] as bool? ?? false,
      );
}

/// One entry of a system menu ([MacWindow.showMenu]).
class MenuEntry {
  const MenuEntry(this.id, this.title, {this.checked = false}) : separator = false;
  const MenuEntry.separator()
      : id = '',
        title = '',
        checked = false,
        separator = true;

  final String id;
  final String title;
  final bool checked;
  final bool separator;

  Map<String, Object> toMap() =>
      separator ? {'separator': true} : {'id': id, 'title': title, 'checked': checked};
}

class MacWindow {
  MacWindow._();

  static const _channel = MethodChannel('dayart/window');
  static final state = ValueNotifier(const WindowState());

  static bool get isMac => !kIsWeb && Platform.isMacOS;

  static Future<void> init() async {
    if (!isMac) return;
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'fullScreen':
          state.value = state.value.copyWith(fullScreen: call.arguments as bool);
        case 'state':
          _apply(WindowState.fromMap(call.arguments as Map));
        case 'toolbarAction':
          NativeToolbar.handle(call.arguments as Map);
      }
      return null;
    });
    try {
      final m = await _channel.invokeMethod<Map>('state');
      if (m != null) _apply(WindowState.fromMap(m));
    } on PlatformException {
      // Keep defaults.
    }
  }

  static void _apply(WindowState s) {
    DayArtShapes.windowRadius = s.cornerRadius;
    state.value = s;
  }

  static Future<void> toggleFullScreen() async {
    if (isMac) await _channel.invokeMethod('toggleFullScreen');
  }

  /// Shows the window, hidden until Dart knows what this launch plays
  /// (§4.4); with [launchGlass] it opens as frosted glass.
  static Future<void> windowReady({required bool launchGlass, required bool dark}) async {
    if (isMac) await _channel.invokeMethod('windowReady', {'launchGlass': launchGlass, 'dark': dark});
  }

  /// Turns the native glass behind the transparent Flutter view on or off.
  static Future<void> setLaunchGlass({required bool active, bool dark = false}) async {
    if (isMac) await _channel.invokeMethod('setLaunchGlass', {'active': active, 'dark': dark});
  }

  /// The next time the toolbar turns visible it fades in over [d] instead of
  /// appearing at once (intro exit, launch glass; plan §4.3, §5.1).
  static Future<void> fadeInToolbarNext(Duration d) async {
    if (isMac) await _channel.invokeMethod('toolbarFadeNext', {'ms': d.inMilliseconds});
  }

  /// Applies a wall toolbar spec to the native NSToolbar.
  static Future<void> sendToolbar(Map<String, Object?> spec) async {
    if (isMac) await _channel.invokeMethod('toolbar', spec);
  }

  /// System pop-up menu anchored on [anchor] (window logical coordinates);
  /// answers the chosen item's id, or null when dismissed (settings plan
  /// §7.2). Tests set [debugShowMenu] to answer instead of the real menu.
  static Future<String?> showMenu(List<MenuEntry> items, Rect anchor) async {
    if (debugShowMenu case final answer?) return answer(items);
    if (!isMac) return null;
    return _channel.invokeMethod<String>('showMenu', {
      'items': [for (final i in items) i.toMap()],
      'anchor': [anchor.left, anchor.top, anchor.width, anchor.height],
    });
  }

  @visibleForTesting
  static Future<String?> Function(List<MenuEntry> items)? debugShowMenu;

  static Future<void> startDrag() async {
    if (isMac) await _channel.invokeMethod('startDrag');
  }

  static Future<void> zoomWindow() async {
    if (isMac) await _channel.invokeMethod('zoomWindow');
  }

  /// System open panel that takes images and folders together (several at
  /// once). Answers the chosen paths; empty when cancelled.
  static Future<List<String>> pickImportSources() async {
    final r = await _channel.invokeMethod<List>('pickImportSources');
    return [...?r?.cast<String>()];
  }

  /// Test hook (integration_test/import_test.dart): re-encodes [src] as the
  /// ImageIO type [uti] at [dst].
  @visibleForTesting
  static Future<bool> debugEncode(String src, String dst, String uti) async =>
      await _channel.invokeMethod<bool>('debugEncode', {'src': src, 'dst': dst, 'type': uti}) ??
      false;

  static Future<void> revealInFinder(String path) async {
    if (isMac) await _channel.invokeMethod('revealInFinder', path);
  }

  /// Subject data for the intro (intro plan §1.2): Apple Vision attention
  /// saliency and faces plus the luminance / busyness / colour grids, from
  /// the image at [path]. Throws when the image cannot be analysed.
  static Future<FocusData> computeFocus(String path) async {
    final r = await _channel.invokeMethod<Map>('computeFocus', {'path': path});
    if (r == null || r['error'] != null) {
      throw FormatException(r?['error'] as String? ?? 'focus failed');
    }
    return FocusData.fromJson(r.cast<String, Object?>());
  }

  /// Free bytes on the volume holding [path] ("important usage" capacity),
  /// or null when unknown (not macOS, or the query failed).
  static Future<int?> freeSpace(String path) async {
    if (!isMac) return null;
    return _channel.invokeMethod<int>('freeSpace', path);
  }

  /// Generates thumbnail and reading JPEGs with ImageIO. Returns pixel sizes
  /// (oriented) or throws on failure.
  static Future<Map<String, int>> makeDerivatives({
    required String src,
    required String thumb,
    required String read,
    int thumbMax = 600,
    int readMax = 2400,
  }) async {
    final r = await _channel.invokeMethod<Map>('makeDerivatives', {
      'src': src,
      'thumb': thumb,
      'read': read,
      'thumbMax': thumbMax,
      'readMax': readMax,
    });
    if (r == null || r['error'] != null) {
      throw FormatException(r?['error'] as String? ?? 'derivative failed');
    }
    return r.map((k, v) => MapEntry(k as String, v as int));
  }
}
