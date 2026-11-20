// Desktop check for the 2026-11-14 fixes: settings glass edges, the switch
// (knob gap, drag, glass lens while held), ⌘F through the real main menu,
// and the gallery → viewer flight.
//
//   tool/tour.sh build/fix-check integration_test/fix_check_test.dart
//
// Shares the owner's sandbox: settings and user tables are restored.

import 'dart:io';

import 'package:day_art/data/app_state.dart';
import 'package:day_art/main.dart' as app;
import 'package:day_art/theme/tokens.dart';
import 'package:day_art/ui/gallery.dart';
import 'package:day_art/ui/open_flight.dart';
import 'package:day_art/ui/pages.dart';
import 'package:day_art/ui/shell.dart';
import 'package:day_art/ui/sidebar.dart';
import 'package:day_art/ui/widgets.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'db_snapshot.dart';
import 'prefs_snapshot.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('fix check', (tester) async {
    final tmp = await getTemporaryDirectory();
    final dir = Directory(p.join(tmp.path, 'dayart_tour'))..createSync(recursive: true);
    for (final f in dir.listSync()) {
      f.deleteSync();
    }
    const window = MethodChannel('dayart/window');

    Future<void> settle([int ms = 600]) async {
      for (var i = 0; i < ms ~/ 16; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    Future<void> shot(String name, {int timeoutMs = 3000}) async {
      await tester.runAsync(() async {
        File(p.join(dir.path, 'req_$name')).writeAsStringSync(name);
        final ack = File(p.join(dir.path, 'ack_$name'));
        for (var i = 0; i < timeoutMs ~/ 100 && !ack.existsSync(); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
      });
    }

    void log(String s) {
      // ignore: avoid_print
      print('CHECK $s');
    }

    final snapshot = await PrefsSnapshot.take();
    addTearDown(snapshot.restore);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('intro_mode', 'off');
    await prefs.setBool('launch_animation_enabled', true);
    await prefs.setString('palette', 'linen');
    for (final k in prefs.getKeys().where((k) => k.startsWith('pane_')).toList()) {
      await prefs.remove(k);
    }

    await app.main();
    await settle(2600);
    final state = AppScope.read(tester.element(find.byType(Shell)));
    final db = await DbSnapshot.take(state.db.db);
    addTearDown(db.restore);

    // ---- settings glass ------------------------------------------------------
    state.go(Section.settings);
    await settle(400);
    SettingsPage.reveal(SettingsAnchor.intro);
    await settle(800);
    await shot('a1_settings_linen');

    // ---- switch --------------------------------------------------------------
    final sw = find.byType(DaySwitch);
    final box = tester.getRect(sw);
    final knob = find.descendant(of: sw, matching: find.byType(Positioned)).last;
    final k0 = tester.getRect(knob);
    log('switch $box knob $k0 gaps l=${k0.left - box.left} r=${box.right - k0.right} '
        't=${k0.top - box.top} b=${box.bottom - k0.bottom}');
    final g = await tester.startGesture(k0.center, kind: PointerDeviceKind.mouse);
    await settle(300);
    await shot('b1_switch_held');
    for (var i = 0; i < 4; i++) {
      await g.moveBy(const Offset(-3, 0));
      await settle(32);
    }
    await settle(100);
    await shot('b2_switch_dragging');
    log('dragged knob ${tester.getRect(knob)}');
    for (var i = 0; i < 4; i++) {
      await g.moveBy(const Offset(3, 0));
      await settle(32);
    }
    await g.up();
    await settle(500);
    log('after release value=${tester.widget<DaySwitch>(sw).value}');
    await shot('b3_switch_released');

    // ---- ⌘F through the main menu ---------------------------------------------
    final sidebar = tester.widget<Sidebar>(find.byType(Sidebar));
    final handled = await window.invokeMethod<bool>('debugKeyEquivalent', {'key': 'f'});
    await settle(300);
    log('cmd-F handled by menu=$handled, search focused=${sidebar.searchFocus.hasFocus}');
    await shot('c1_cmd_f');
    sidebar.searchFocus.unfocus();
    final oldK = await window.invokeMethod<bool>('debugKeyEquivalent', {'key': 'k'});
    log('cmd-K handled by menu=$oldK');
    await settle(200);

    // ---- night palette glass --------------------------------------------------
    state.palette = DayArtPalette.night;
    await settle(700);
    await shot('a2_settings_night');
    state.palette = DayArtPalette.linen;
    await settle(700);

    // ---- gallery → viewer flight ---------------------------------------------
    state.go(Section.gallery);
    await settle(800);
    await shot('d0_gallery');
    final tile = find.descendant(of: find.byType(GalleryPage), matching: find.byType(HungArtwork)).at(1);
    OpenFlight.debugHold.value = 0.0;
    await tester.tap(tile);
    await settle(100);
    for (final t in [0.0, 0.25, 0.5, 0.8]) {
      OpenFlight.debugHold.value = t;
      await settle(80);
      await shot('d1_flight_${(t * 100).round()}');
    }
    OpenFlight.debugHold.value = null;
    await settle(1200);
    await shot('d2_viewer');

    // Live, as a video.
    state.closeArtwork();
    state.go(Section.gallery);
    await settle(800);
    await shot('vid_d3_flight_live', timeoutMs: 5000);
    await tester.tap(find.descendant(of: find.byType(GalleryPage), matching: find.byType(HungArtwork)).at(2));
    await settle(2500);
    state.closeArtwork();
    await settle(300);

    await snapshot.restore();
    await db.restore();
    await settle(300);
  });
}
