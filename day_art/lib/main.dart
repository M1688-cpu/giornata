import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'app.dart';
import 'data/app_state.dart';
import 'platform/mac_window.dart';
import 'theme/tokens.dart';
import 'ui/launch_glass.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await MacWindow.init();
  final state = await AppState.load();
  // Intro, launch glass or neither — decided once per cold start (§7).
  final w = MacWindow.state.value;
  final launch = LaunchKind.decide(
    showIntro: state.shouldShowIntro,
    animationEnabled: state.launchAnimationEnabled,
    reduceMotion: ui.PlatformDispatcher.instance.accessibilityFeatures.disableAnimations,
    reduceTransparency: w.reduceTransparency,
    increaseContrast: w.increaseContrast,
  );
  await MacWindow.windowReady(
    launchGlass: launch == LaunchKind.glass,
    dark: DayArtColors.forPalette(state.palette).brightness == Brightness.dark,
  );
  runApp(DayArtApp(state: state, launch: launch));
}
