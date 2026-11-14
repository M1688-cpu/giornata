// Cold start with the launch glass (intro plan §4.5): this slot's intro was
// already seen, so the app opens as frosted glass and condenses into the
// interface. Frames are held for screenshots (run with tool/tour.sh).
//
//   tool/tour.sh <out> integration_test/launch_glass_test.dart                       # lime (light)
//   tool/tour.sh <out> integration_test/launch_glass_test.dart --dart-define=GLASS_PALETTE=night

import 'dart:io';

import 'package:day_art/main.dart' as app;
import 'package:day_art/theme/tokens.dart';
import 'package:day_art/ui/launch_glass.dart';
import 'package:day_art/ui/shell.dart';
import 'package:day_art/ui/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'prefs_snapshot.dart';

const palette = String.fromEnvironment('GLASS_PALETTE', defaultValue: 'lime');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('launch glass ($palette)', (tester) async {
    final tmp = await getTemporaryDirectory();
    final dir = Directory(p.join(tmp.path, 'dayart_tour'))..createSync(recursive: true);
    Future<void> settle([int ms = 300]) async {
      for (var i = 0; i < ms ~/ 16; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    Future<void> wait(int ms) => tester.runAsync(() => Future<void>.delayed(Duration(milliseconds: ms)));
    Future<void> shot(String name) async {
      await tester.runAsync(() async {
        File(p.join(dir.path, 'req_$name')).writeAsStringSync(name);
        final ack = File(p.join(dir.path, 'ack_$name'));
        for (var i = 0; i < 30 && !ack.existsSync(); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
      });
    }

    // Cold start: the window opened on the wall colour saved before launch.
    // tool/tour.sh callers seed flutter.palette / palette_wall with
    // `defaults write` and pass --dart-define=LAUNCH_WALL_SEEDED=true.
    final wall = (await const MethodChannel('dayart/window').invokeMethod<Map>('wallDebug'))?['launchWall'] as int?;
    // ignore: avoid_print
    print('GLASS launch wall ${wall?.toRadixString(16)}');
    if (const bool.fromEnvironment('LAUNCH_WALL_SEEDED')) {
      expect(wall, DayArtColors.forPalette(DayArtPaletteName.parse(palette)).bg.toARGB32(),
          reason: 'no flash of another colour before the first frame');
    }

    final snapshot = await PrefsSnapshot.take();
    addTearDown(snapshot.restore);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('palette', palette);
    await prefs.setString('intro_mode', 'first_launch');
    await prefs.setBool('launch_animation_enabled', true);
    // This slot's intro counts as seen: the glass plays instead (§4.1).
    final now = DateTime.now();
    await prefs.setString('intro_last_shown_date',
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}');
    await prefs.remove('rotation_unit');
    await prefs.remove('rotation_value');

    LaunchGlass.debugHoldMs.value = 0;
    await app.main();
    await settle(200);
    expect(LaunchGlass.active.value, isTrue, reason: 'cold start without intro plays the glass');
    for (final (ms, name) in [(200.0, 'g1_glass_200'), (500.0, 'g2_condense_500'), (800.0, 'g3_solidify_800'),
        (1050.0, 'g4_sharpen_1050')]) {
      LaunchGlass.debugHoldMs.value = ms;
      await settle(120);
      await wait(150);
      await shot('${palette}_$name');
    }
    LaunchGlass.debugHoldMs.value = null;
    await settle(400);
    await wait(500);
    await settle(200);
    expect(LaunchGlass.active.value, isFalse);
    await shot('${palette}_g5_done');

    // A key during the animation jumps to the end within 150 ms (§4.5).
    final state = AppScope.read(tester.element(find.byType(Shell)));
    expect(state.palette.name, palette);
    LaunchGlass.preview();
    await settle(100);
    expect(LaunchGlass.active.value, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await settle(50);
    await wait(250);
    await settle(100);
    expect(LaunchGlass.active.value, isFalse, reason: 'space skips to the end');
    await shot('${palette}_g6_after_skip');
    await snapshot.restore();
  });
}
