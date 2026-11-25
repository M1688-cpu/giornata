// Visual tour of the real macOS app.
//
// Drives intro → exit transition → today → panes → gallery → viewer → zoom
// → calendar → settings → palettes → window sizes, and the intro plan's new
// screens: each sample's intro layout, the exit frames, the settings card,
// hourly rotation, daily history and the info pane memory. At each step it
// asks an external watcher to screenshot the window: it writes
// `<tmp>/dayart_tour/req_<name>` and waits for `ack_<name>`. Run with
// tool/tour.sh (which runs the watcher). Without a watcher each step times
// out after 3 s and the tour still exercises the flows.
//
// The app shares its sandbox with the owner's install: settings and user
// tables are restored at the end (prefs_snapshot.dart, db_snapshot.dart).

import 'dart:io';

import 'package:day_art/data/models.dart';
import 'package:day_art/intro/intro_layout.dart';
import 'package:day_art/main.dart' as app;
import 'package:day_art/theme/tokens.dart';
import 'package:day_art/platform/mac_window.dart';
import 'package:day_art/ui/intro.dart';
import 'package:day_art/ui/launch_glass.dart';
import 'package:day_art/ui/pages.dart';
import 'package:day_art/ui/pane_controller.dart';
import 'package:day_art/ui/shell.dart';
import 'package:day_art/ui/sidebar.dart';
import 'package:day_art/ui/viewer.dart';
import 'package:day_art/ui/wall_toolbar.dart';
import 'package:day_art/ui/widgets.dart';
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

  testWidgets('visual tour', (tester) async {
    final tmp = await getTemporaryDirectory();
    final dir = Directory(p.join(tmp.path, 'dayart_tour'))..createSync(recursive: true);
    for (final f in dir.listSync()) {
      f.deleteSync();
    }

    Future<void> settle([int ms = 600]) async {
      for (var i = 0; i < ms ~/ 16; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    Future<void> wait(int ms) => tester.runAsync(() => Future<void>.delayed(Duration(milliseconds: ms)));

    // Same messages the native NSToolbar sends on click.
    Future<void> toolbar(String action, [Map<String, num>? anchor]) async {
      NativeToolbar.handle({'action': action, 'anchor': ?anchor});
      await settle(500);
    }

    Future<void> shot(String name) async {
      await tester.runAsync(() async {
        File(p.join(dir.path, 'req_$name')).writeAsStringSync(name);
        final ack = File(p.join(dir.path, 'ack_$name'));
        for (var i = 0; i < 30 && !ack.existsSync(); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
      });
    }

    void log(String s) {
      // ignore: avoid_print
      print('TOUR $s');
    }

    String describe(IntroLayout? l) => l == null
        ? 'no layout'
        : '${l.style.name}${l.fallback ? ' fallback' : ''} t=${l.t.toStringAsFixed(3)} kept=${l.kept.toStringAsFixed(3)} '
            'A=${l.spaceRatio.toStringAsFixed(3)} box=${l.textBox} tier=${l.tier} '
            'contrast=${l.contrast.toStringAsFixed(2)}${l.scrim ? ' +scrim' : ''}${l.titleShadow ? ' +shadow' : ''} '
            '${l.vertical ? 'vertical ' : ''}fs=${l.titleSize} hint=${l.hintBox}';

    // Shared sandbox with the owner's install: restore every setting after.
    final snapshot = await PrefsSnapshot.take();
    addTearDown(snapshot.restore);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('intro_last_shown_date');
    await prefs.setString('intro_mode', 'first_launch');
    await prefs.setString('palette', 'lime');
    for (final k in prefs.getKeys().where((k) => k.startsWith('pane_')).toList()) {
      await prefs.remove(k); // first launch: info pane collapsed (§6)
    }

    await app.main();
    await settle(1800);
    final state = AppScope.read(tester.element(find.byType(Shell)));
    final db = await DbSnapshot.take(state.db.db);
    addTearDown(db.restore);
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    // The sidebar entry (the page title is also 设置).
    final settingsEntry = find.descendant(of: find.byType(Sidebar), matching: find.text('设置'));

    // ---- §1 intro and §5 exit -------------------------------------------------
    log('intro ${state.currentArtwork?.id}: ${describe(IntroPage.debugLayout.value)}');
    await shot('01_intro');

    // Hold the exit at each phase (the animation runs on real time and
    // would finish during a screenshot otherwise).
    IntroPage.debugHoldExitMs.value = 0;
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(100);
    final target = IntroPage.debugTarget.value;
    log('exit target $target');
    for (final (ms, name) in [(300.0, '02a_exit_text_fading'), (450.0, '02b_exit_text_gone'), (712.0, '02c_exit_shrink_35'),
        (990.0, '02d_exit_shrink_72'), (1199.9, '02e_exit_end')]) {
      IntroPage.debugHoldExitMs.value = ms;
      await settle(100);
      await shot(name);
    }
    IntroPage.debugHoldExitMs.value = null;
    await settle(300);
    await wait(500);
    await settle(200);
    final fit = ViewerCommands.fitRectGlobal();
    log('viewer fit $fit');
    expect(target, isNotNull);
    expect((fit!.left - target!.left).abs(), lessThanOrEqualTo(1));
    expect((fit.top - target.top).abs(), lessThanOrEqualTo(1));
    expect((fit.width - target.width).abs(), lessThanOrEqualTo(1));
    await shot('03_today');
    // ignore: avoid_print
    print('TOOLBAR ${await const MethodChannel('dayart/window').invokeMethod('toolbarDebug')}');

    // ---- §6 info pane: collapsed on first launch, remembered ---------------------
    final panes = PaneScope.of(tester.element(find.byType(Shell)));
    expect(panes.infoExpanded, isFalse);
    expect(prefs.containsKey(PaneLayoutController.infoKey), isFalse);
    await toolbar('info');
    expect(prefs.getBool(PaneLayoutController.infoKey), isTrue);
    await shot('03b_info_expanded');

    // Replay with the info pane open: the artwork shrinks to the 624 pt wide
    // fit area (§5.4).
    final today = state.currentArtwork!;
    IntroPage.prepare();
    nav.push(introRouteFor(today, reduceMotion: false));
    await settle(1700);
    IntroPage.debugHoldExitMs.value = 0;
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(100);
    IntroPage.debugHoldExitMs.value = 1199.9;
    await settle(100);
    final narrow = IntroPage.debugTarget.value!;
    log('exit target with info pane $narrow');
    expect(narrow.width <= 624.5 && narrow.height <= 688.5, isTrue);
    expect((narrow.width - 624).abs() < 1 || (narrow.height - 688).abs() < 1, isTrue);
    await shot('03c_exit_end_info_open');
    IntroPage.debugHoldExitMs.value = null;
    await settle(300);
    await wait(400);
    await settle(200);

    // Favorite + write note dialog.
    final wasFavorite = state.isFavorite(today.id);
    if (!wasFavorite) await toolbar('favorite');
    await tester.tap(find.text('写笔记').first);
    await settle(400);
    await tester.enterText(find.byType(TextField).last, '倒影只有几笔，远看却是整片水光');
    await settle(200);
    await shot('04_note_dialog');
    await tester.tap(find.text('取消')); // do not leave test notes behind
    await settle(500);

    // Collapse both panes.
    await toolbar('sidebar');
    await toolbar('info');
    await shot('05_collapsed');
    await toolbar('sidebar');

    // Gallery.
    await tester.tap(find.text('画廊').first);
    await settle(800);
    await shot('06_gallery');

    // History: one entry per slot (§3.2).
    await tester.tap(find.text('足迹').first);
    await settle(500);
    await tester.tap(find.text('每日一画'));
    await settle(700);
    await shot('06b_history_daily');

    // Open an artwork from the gallery and zoom.
    await tester.tap(find.text('画廊').first);
    await settle(600);
    await tester.tap(find.text('伏尔加河上的纤夫').first);
    await settle(800);
    await shot('07_opened');
    await toolbar('zoomIn');
    await toolbar('zoomIn');
    await shot('08_zoomed');

    // Calendar popover.
    await tester.tap(find.text('今日一画'));
    await settle(500);
    await toolbar('date', {'x': 330, 'y': 0, 'w': 120, 'h': 52});
    await shot('09_calendar');
    await tester.tapAt(const Offset(5, 700));
    await settle(400);

    // ---- §2 / §3 settings card ---------------------------------------------------
    await tester.tap(settingsEntry);
    await settle(600);
    await shot('10_storage');
    SettingsPage.reveal(SettingsAnchor.intro); // what Giornata › 设置… (⌘,) does
    await settle(700);
    await shot('10b_settings_card');

    // Hourly rotation: the description updates at once; ‹ jumps to the
    // previous artwork and shows its slot time (§3.3 Mac rows).
    // The frequency is a system NSMenu (§7.2): answer it through the bridge.
    Future<void> pickRotation(String id) async {
      MacWindow.debugShowMenu = (_) async => id;
      await tester.tap(find.byType(DayPopUpButton));
      await settle(500);
      MacWindow.debugShowMenu = null;
    }

    await pickRotation('hour:1');
    log('rotation ${state.rotation} current ${state.currentRowKey} next ${state.nextSlotStart}');
    await shot('10c_rotation_hourly');
    await pickRotation('custom');
    await shot('10d_rotation_custom');
    await tester.tap(find.text('今日一画'));
    await settle(600);
    log('hourly label ${state.slotLabel(state.viewSlot)} prev ${state.previousSlot}');
    await shot('10e_today_hourly');
    if (state.previousSlot != null) {
      await toolbar('prev');
      log('after ‹ ${state.viewSlot} ${state.slotLabel(state.viewSlot)}');
      await shot('10f_hourly_prev');
    }
    await tester.tap(settingsEntry);
    await settle(500);
    SettingsPage.reveal(SettingsAnchor.intro);
    await settle(500);
    await pickRotation('day:1');
    expect(state.rotation.unit, RotationUnit.day);
    await tester.ensureVisible(find.text('石墨'));
    await settle(300);

    // ---- §1.8 each sample's intro at 1280 × 800 ----------------------------------
    for (final id in ['sample:01', 'sample:02', 'sample:03', 'sample:04', 'sample:05']) {
      final art = state.byId(id)!;
      IntroPage.prepare();
      nav.push(introRouteFor(art, reduceMotion: false));
      await settle(1800);
      log('intro $id: ${describe(IntroPage.debugLayout.value)}');
      await shot('i_${id.substring(7)}_${art.read.path.split('/').last.split('.').first}');
      nav.pop();
      await settle(300);
    }

    // Resize during the intro: always covers, layout kept (§1.8).
    const window = MethodChannel('dayart/window');
    IntroPage.prepare();
    nav.push(introRouteFor(state.byId('sample:01')!, reduceMotion: false));
    await settle(1800);
    final roomyStyle = IntroPage.debugLayout.value!.style;
    await window.invokeMethod('setContentSize', {'w': 760.0, 'h': 560.0});
    await wait(400);
    await settle(400);
    log('intro 760 × 560: ${describe(IntroPage.debugLayout.value)}');
    expect(IntroPage.debugLayout.value!.style, roomyStyle);
    await shot('i_resize_760');
    await window.invokeMethod('setContentSize', {'w': 1280.0, 'h': 800.0});
    await wait(400);
    await settle(400);
    log('intro back: ${describe(IntroPage.debugLayout.value)}');
    expect(IntroPage.debugLayout.value!.style, roomyStyle);
    await shot('i_resize_back');
    nav.pop();
    await settle(400);

    // ---- §4 launch animation (preview from the settings card) -------------------
    // A cold start is covered by launch_glass_test.dart; here the preview
    // button's path, held at the condensing frame.
    await tester.tap(settingsEntry);
    await settle(500);
    LaunchGlass.debugHoldMs.value = 500;
    LaunchGlass.preview();
    await settle(300);
    expect(LaunchGlass.active.value, isTrue);
    await shot('g_preview_500');
    LaunchGlass.debugHoldMs.value = null;
    await settle(300);
    await wait(900);
    await settle(200);
    expect(LaunchGlass.active.value, isFalse);
    await tester.ensureVisible(find.text('石墨'));
    await settle(300);

    // ---- palettes and window sizes ----------------------------------------------
    await tester.tap(find.text('石墨'));
    await settle(600);
    await tester.tap(find.text('画廊').first);
    await settle(800);
    await shot('11_gallery_graphite');
    await tester.tap(find.text('今日一画'));
    await settle(800);
    await shot('12_today_graphite');
    await tester.tap(settingsEntry);
    await settle(400);
    await tester.tap(find.text('夜展'));
    await settle(400);
    await tester.tap(find.text('今日一画'));
    await settle(800);
    await shot('13_today_night');

    // ---- settings plan §8 steps 6–7: every palette ---------------------------
    // Base palettes: the 每日一画 rows (glass segments, switch, pop-up, buttons).
    for (final p in [DayArtPalette.lime, DayArtPalette.linen, DayArtPalette.graphite, DayArtPalette.night]) {
      state.palette = p;
      await tester.tap(settingsEntry);
      await settle(400);
      SettingsPage.reveal(SettingsAnchor.intro);
      await settle(500);
      await shot('s_base_${p.name}_settings');
    }
    // Artist themes: settings page from the top (appearance card), then today.
    for (final p in DayArtPalette.values.where((p) => p.group == PaletteGroup.artist)) {
      state.palette = p;
      await tester.tap(settingsEntry);
      await settle(400);
      final scroller = tester.state<ScrollableState>(
          find.descendant(of: find.byType(SettingsPage), matching: find.byType(Scrollable)).first);
      scroller.position.jumpTo(0);
      await settle(400);
      await shot('t_${p.name}_settings');
      await tester.tap(find.text('今日一画'));
      await settle(800);
      await shot('t_${p.name}_today');
    }
    state.palette = DayArtPalette.night;
    await settle(300);

    // Medium band: resize the real window (the native toolbar follows it).
    // The info pane (open, remembered) collapses on narrowing and returns.
    await toolbar('info');
    expect(panes.infoExpanded, isTrue);
    await window.invokeMethod('setContentSize', {'w': 1000.0, 'h': 760.0});
    await wait(700);
    await settle(600);
    expect(panes.infoExpanded, isFalse);
    expect(prefs.getBool(PaneLayoutController.infoKey), isTrue);
    await shot('14_medium_width');
    // ignore: avoid_print
    print('TOOLBAR14 ${await window.invokeMethod('toolbarDebug')}');
    await window.invokeMethod('setContentSize', {'w': 1280.0, 'h': 800.0});
    await wait(900);
    await settle(400);
    expect(panes.infoExpanded, isTrue);
    await shot('15_restored');
    // ignore: avoid_print
    print('TOOLBAR15 ${await window.invokeMethod('toolbarDebug')}');

    if (state.isFavorite(today.id) != wasFavorite) await state.toggleFavorite(today.id);
    await snapshot.restore();
    await db.restore();
    await settle(300);
  });
}
