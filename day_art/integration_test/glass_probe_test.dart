// Native glass probe (settings plan §7.1, §8 step 1).
//
// Checks plan A (NSGlassEffectView in an AppKitView under the sidebar
// search field) against the five pass conditions:
//   1. glass visible, same material as the toolbar buttons (p1_*)
//   2. stays aligned while the sidebar collapses / expands / slides in as an
//      overlay and while it fades in at the end of the intro (p2_* – p4_*)
//   3. follows scrolling content (p5_*)
//   4. Flutter popovers and dialogs cover it (p6_*)
//   5. the search field still takes text and focus (p7_*)
// and measures NSSwitch for the self-drawn switch (§7.3).
//
// Run with TOUR_SCREEN=1 tool/tour.sh build/glass-probe
// integration_test/glass_probe_test.dart. Requests named `vid_*` record a
// 3 s screen video instead of a still. NativeGlass.debugOutline draws a red
// 1 px Flutter frame on the glass rect: frame lag would show as the native
// capsule edge drifting from it while the sidebar moves. `glassDebug`
// compares native and Flutter rects directly.
//
// Shares the owner's sandbox: settings and user tables are restored.

import 'dart:async';
import 'dart:io';

import 'package:day_art/main.dart' as app;
import 'package:day_art/theme/tokens.dart';
import 'package:day_art/ui/glass.dart';
import 'package:day_art/ui/intro.dart';
import 'package:day_art/ui/shell.dart';
import 'package:day_art/ui/sidebar.dart';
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

  testWidgets('native glass probe', (tester) async {
    final tmp = await getTemporaryDirectory();
    final dir = Directory(p.join(tmp.path, 'dayart_tour'))
      ..createSync(recursive: true);
    for (final f in dir.listSync()) {
      f.deleteSync();
    }
    const window = MethodChannel('dayart/window');

    Future<void> settle([int ms = 600]) async {
      for (var i = 0; i < ms ~/ 16; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    Future<void> wait(int ms) =>
        tester.runAsync(() => Future<void>.delayed(Duration(milliseconds: ms)));

    Future<void> shot(String name, {int timeoutMs = 3000}) async {
      await tester.runAsync(() async {
        File(p.join(dir.path, 'req_$name')).writeAsStringSync(name);
        final ack = File(p.join(dir.path, 'ack_$name'));
        for (var i = 0; i < timeoutMs ~/ 100 && !ack.existsSync(); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
      });
    }

    /// Starts a 3 s screen recording; returns once it is running.
    Future<void> video(String name) => shot('vid_$name', timeoutMs: 5000);

    Future<void> toolbar(String action) async {
      NativeToolbar.handle({'action': action});
      await settle(700);
    }

    void log(String s) {
      // ignore: avoid_print
      print('PROBE $s');
    }

    Future<void> compareFrames(String label) async {
      final native = (await window.invokeMethod<List>('glassDebug'))!;
      final views = find.byType(AppKitView);
      final flutter = [
        for (final e in views.evaluate())
          tester.getRect(find.byWidget(e.widget)).deflate(NativeGlass.bleed),
      ];
      log('$label native=$native flutter=$flutter');
    }

    final snapshot = await PrefsSnapshot.take();
    addTearDown(snapshot.restore);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('intro_mode', 'off');
    await prefs.setBool('launch_animation_enabled', false);
    await prefs.setString('palette', 'linen');
    for (final k
        in prefs.getKeys().where((k) => k.startsWith('pane_')).toList()) {
      await prefs.remove(k);
    }

    await app.main();
    await settle(1800);
    final state = AppScope.read(tester.element(find.byType(Shell)));
    final db = await DbSnapshot.take(state.db.db);
    addTearDown(db.restore);
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    final panes = PaneScope.of(tester.element(find.byType(Shell)));

    final winState = await window.invokeMethod<Map>('state');
    log('window state $winState');
    expect(find.byType(AppKitView), findsOneWidget, reason: 'plan A active');

    // ---- 1. material --------------------------------------------------------
    await shot('p1_search');
    await compareFrames('static');
    NativeGlass.debugOutline.value = true;
    await settle(400);
    await shot('p1b_outline');
    await compareFrames('outline');

    // PROBE_PART=rest skips 2–4 (already recorded in an earlier run).
    const rest = String.fromEnvironment('PROBE_PART') == 'rest';
    if (!rest) {
      // ---- 2. sidebar collapse / expand (inline) ------------------------------
      await video('p2_sidebar');
      await toolbar('sidebar');
      await toolbar('sidebar');
      await settle(800);
      await compareFrames('after toggle');

      // ---- 3. overlay sidebar (narrow window) --------------------------------
      await window.invokeMethod('setContentSize', {'w': 860.0, 'h': 700.0});
      await wait(600);
      await settle(400);
      expect(panes.sidebarOverlay, isTrue);
      await video('p3_overlay');
      await toolbar('sidebar');
      await settle(300);
      await compareFrames('overlay open');
      panes.collapseOverlays();
      await settle(800);
      await shot('p3b_overlay_closed');
      await window.invokeMethod('setContentSize', {'w': 1280.0, 'h': 800.0});
      await wait(700);
      await settle(400);

      // ---- 4. sidebar fade-in at the end of the intro -------------------------
      final today = state.currentArtwork!;
      IntroPage.prepare();
      nav.push(introRouteFor(today, reduceMotion: false));
      await settle(1800);
      IntroPage.debugHoldExitMs.value = 0;
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await settle(100);
      for (final ms in [990.0, 1100.0]) {
        IntroPage.debugHoldExitMs.value = ms;
        await settle(100);
        await shot('p4_intro_exit_${ms.round()}');
        await compareFrames('intro exit $ms');
      }
      IntroPage.debugHoldExitMs.value = null;
      await settle(300);
      await wait(500);
      await settle(200);
      // Live, for frame lag.
      IntroPage.prepare();
      nav.push(introRouteFor(today, reduceMotion: false));
      await settle(1800);
      await video('p4b_intro_exit_live');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await settle(2000);
    }

    // ---- 5. scrolling glass -------------------------------------------------
    final scroll = ScrollController();
    nav.push(
      MaterialPageRoute<void>(
        builder: (context) {
          final c = DayArtColors.of(context);
          return ColoredBox(
            color: c.bg,
            child: ListView.builder(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(320, 80, 320, 80),
              itemCount: 40,
              itemBuilder: (context, i) => Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '第 $i 行',
                        style: TextStyle(color: c.t1, fontSize: 13),
                      ),
                    ),
                    NativeGlass(
                      child: SizedBox(
                        width: 120,
                        height: DayArtShapes.controlHeight,
                        child: Center(
                          child: Text(
                            '每 3 小时',
                            style: TextStyle(color: c.t1, fontSize: 13),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    await settle(600);
    await shot('p5_scroll_top');
    await video('p5b_scroll_live');
    // Not awaited: the ticker only advances while settle() pumps frames.
    unawaited(
      scroll.animateTo(
        900,
        duration: const Duration(milliseconds: 1200),
        curve: Curves.easeInOut,
      ),
    );
    await settle(600);
    await shot('p5_scroll_mid');
    await compareFrames('scrolling');
    await settle(900);
    await shot('p5c_scroll_end');
    await compareFrames('scrolled');
    nav.pop();
    await settle(500);

    // ---- 6. Flutter overlays above the glass ---------------------------------
    final searchRect = tester.getRect(find.byType(AppKitView));
    final shellContext = tester.element(find.byType(Shell));
    showPopover<void>(
      context: shellContext,
      anchor: Rect.fromLTWH(searchRect.left, searchRect.top - 24, 10, 10),
      width: 240,
      builder: (_) =>
          const SizedBox(height: 120, child: Center(child: Text('弹层盖在玻璃上'))),
    );
    await settle(500);
    await shot('p6_popover');
    nav.pop();
    await settle(400);
    showDayDialog<void>(
      shellContext,
      title: '对话框',
      body: (_) => const Text('遮罩应盖住搜索栏'),
    );
    await settle(500);
    await shot('p6b_dialog');
    nav.pop();
    await settle(400);
    NativeGlass.debugOutline.value = false;
    await settle(300);

    // ---- 7. input and focus --------------------------------------------------
    final sidebar = tester.widget<Sidebar>(find.byType(Sidebar));
    sidebar.searchFocus.requestFocus(); // what 文件 › 搜索 (⌘F) does
    await settle(200);
    expect(sidebar.searchFocus.hasFocus, isTrue);
    await tester.enterText(
      find.descendant(
        of: find.byType(Sidebar),
        matching: find.byType(TextField),
      ),
      '睡莲',
    );
    await settle(500);
    expect(state.searchQuery, '睡莲');
    await shot('p7_search_text');
    state.setSearch('');
    sidebar.searchFocus.unfocus();
    await settle(400);

    // Dark theme: the glass takes the theme's appearance.
    state.palette = DayArtPalette.night;
    await settle(600);
    await shot('p8_night');

    // ---- NSSwitch size (§7.3) -----------------------------------------------
    log('switch ${await window.invokeMethod('measureSwitch')}');

    await snapshot.restore();
    await db.restore();
    await settle(300);
  });
}
