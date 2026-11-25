// Back from the viewer to the gallery (lib/ui/shell.dart, open_flight.dart):
// the gallery lays out at its final width at once, so no tile moves while
// the info pane closes; the image flies back onto the tile it came from,
// which stays hidden until the copy lands. Also the sidebar's glass lens.

import 'package:day_art/data/app_state.dart';
import 'package:day_art/data/models.dart';
import 'package:day_art/theme/tokens.dart';
import 'package:day_art/ui/open_flight.dart';
import 'package:day_art/ui/pane_controller.dart';
import 'package:day_art/ui/shell.dart';
import 'package:day_art/ui/sidebar.dart';
import 'package:day_art/ui/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/harness.dart';

Artwork _art(String id, String file, int w, int h) => Artwork(
      id: id,
      sourceKind: SourceKind.bundledSample,
      title: id,
      assets: {
        AssetVariant.read: ArtAsset(variant: AssetVariant.read, path: 'bundle:assets/samples/$file', width: w, height: h),
      },
      createdAt: DateTime(2026),
    );

final _arts = [
  _art('sample:01', 'monet.jpg', 600, 465),
  _art('sample:02', 'haulers.jpg', 600, 278),
  _art('sample:03', 'chess.jpg', 600, 480),
  _art('sample:04', 'scream.jpg', 480, 600),
  _art('sample:05', 'strawberries.jpg', 600, 440),
];

Future<AppState> _pumpShell(WidgetTester tester) async {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(const MethodChannel('dayart/window'), (_) async => null);
  addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(const MethodChannel('dayart/window'), null));
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final s = await testState({PaneLayoutController.infoKey: true});
  s.debugSetArtworks(_arts);
  s.viewSlot = dayKey(DateTime(2026, 11, 19));
  final panes = PaneLayoutController(s.prefs);
  addTearDown(panes.dispose);
  final focus = FocusNode();
  addTearDown(focus.dispose);
  await tester.pumpWidget(AppScope(
    state: s,
    child: PaneScope(
      controller: panes,
      child: ListenableBuilder(
        listenable: s,
        builder: (context, _) => MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildTheme(s.palette),
          home: Material(
            type: MaterialType.transparency,
            child: Shell(searchFocus: focus, onReplayIntro: () {}),
          ),
        ),
      ),
    ),
  ));
  s.go(Section.gallery);
  await tester.pumpAndSettle();
  return s;
}

Map<String, Rect> _tiles(WidgetTester tester) => {
      for (final a in _arts)
        if (find.byKey(ValueKey(a.id)).evaluate().isNotEmpty) a.id: tester.getRect(find.byKey(ValueKey(a.id))),
    };

void main() {
  testWidgets('back to the gallery: tiles hold still, the copy lands on its tile', (tester) async {
    final s = await _pumpShell(tester);
    final before = _tiles(tester);
    expect(before.length, _arts.length);

    // Open with the info pane inline (wide window, pane_info_expanded).
    s.openedArtworkId = _arts[2].id;
    s.go(Section.gallery);
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey(_arts[2].id)), findsNothing);

    OpenFlight.back(tester.element(find.byType(Shell)), s.closeArtwork);
    await tester.pump();
    expect(OpenFlight.hiddenTarget.value, _arts[2].id);
    // First frame back: the gallery already has its final layout.
    expect(_tiles(tester), before);

    await tester.pump(const Duration(milliseconds: 140));
    expect(_tiles(tester), before, reason: 'no reflow while the info pane closes');
    final mid = tester.getRect(find.byKey(OpenFlight.copyKey));
    final tile = before[_arts[2].id]!;
    expect(mid.width, greaterThan(tile.width));

    await tester.pump(OpenFlight.backDuration - const Duration(milliseconds: 160));
    final end = tester.getRect(find.byKey(OpenFlight.copyKey));
    // HungArtwork is the image area of the tile (its top-left corner).
    expect(end.left, moreOrLessEquals(tile.left, epsilon: 1));
    expect(end.top, moreOrLessEquals(tile.top, epsilon: 1));
    expect(end.width, moreOrLessEquals(tile.width, epsilon: 1));

    await tester.pumpAndSettle();
    expect(OpenFlight.hiddenTarget.value, isNull);
    expect(find.byKey(OpenFlight.copyKey), findsNothing);
    expect(_tiles(tester), before);
  });

  testWidgets('sidebar: no 浏览 label or offline badge; glass lens follows the selection', (tester) async {
    final s = await _pumpShell(tester);
    final side = find.byType(Sidebar);
    for (final gone in ['浏览', '已离线可用', '画库']) {
      expect(find.descendant(of: side, matching: find.text(gone)), findsNothing);
    }
    expect(find.descendant(of: side, matching: find.text('画廊')), findsOneWidget);

    Rect row(String label) => tester.getRect(find.ancestor(
        of: find.descendant(of: side, matching: find.text(label)), matching: find.byType(AnimatedContainer)).first);
    Rect lens() => tester.getRect(find.byKey(const ValueKey('nav-lens')));

    expect(lens(), row('画廊'));
    // Settings follows History directly (the 24 pt gap is gone).
    expect(row('设置').top - row('足迹').bottom, 2);

    s.go(Section.history);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    final moving = lens();
    expect(moving.height, greaterThan(DayArtShapes.controlHeight), reason: 'stretches on the way');
    await tester.pumpAndSettle();
    expect(lens(), row('足迹'));
  });

  testWidgets('gallery: the import card is a glass ＋', (tester) async {
    await _pumpShell(tester);
    expect(find.text('导入作品'), findsNothing);
    expect(find.byTooltip('导入图片或文件夹'), findsOneWidget);
  });
}
