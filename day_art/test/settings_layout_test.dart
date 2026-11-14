// Settings column centring (settings plan §5, §8 step 3) and copy (§6.1,
// step 4).

import 'package:day_art/theme/tokens.dart';
import 'package:day_art/ui/pages.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/harness.dart';

void main() {
  // Content area = window − inline sidebar (248, or 0 when collapsed).
  const cases = [
    (window: 860.0, sidebar: 0.0, margin: 70.0),
    (window: 968.0, sidebar: DayArtSizes.sidebarWidth, margin: 0.0),
    (window: 1280.0, sidebar: DayArtSizes.sidebarWidth, margin: 156.0),
    (window: 1800.0, sidebar: DayArtSizes.sidebarWidth, margin: 416.0),
  ];

  for (final c in cases) {
    testWidgets('window ${c.window} (sidebar ${c.sidebar}): margins ${c.margin}', (tester) async {
      final s = await testState();
      final wc = c.window - c.sidebar;
      await pumpScoped(tester, s, SettingsPage(onReplayIntro: () {}), size: Size(wc, 800));

      final column = tester.getRect(find.byKey(SettingsPage.columnKey));
      expect(column.width, closeTo(wc < 720 ? wc : 720, 0.5));
      expect(column.left, closeTo(c.margin, 0.5));
      expect(wc - column.right, closeTo(c.margin, 0.5));
      // The scroll view spans the whole content area: scroll bar at the edge.
      final scroller = tester.getRect(find.byType(SingleChildScrollView));
      expect(scroller.left, 0);
      expect(scroller.width, wc);
    });
  }

  test('centring starts at window 968 with the sidebar, 720 without', () {
    expect(720 + DayArtSizes.sidebarWidth, 968);
  });
}
