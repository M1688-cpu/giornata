// Settings entry and page merge (settings plan §3, §8 step 2).

import 'package:day_art/data/app_state.dart';
import 'package:day_art/ui/pages.dart';
import 'package:day_art/ui/sidebar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/harness.dart';

void main() {
  testWidgets('sidebar has one 设置 entry and no old entries', (tester) async {
    final s = await testState();
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await pumpScoped(tester, s, SizedBox(width: 248, child: Sidebar(searchFocus: focus)));

    expect(find.text('设置'), findsOneWidget);
    for (final old in ['存储与内容包', '导入与导出', '内容']) {
      expect(find.text(old), findsNothing, reason: old);
    }
    await tester.tap(find.text('设置'));
    await tester.pump();
    expect(s.section, Section.settings);
  });

  testWidgets('settings page holds the import card and scrolls to anchors', (tester) async {
    final s = await testState();
    s.go(Section.settings);
    // Short window so the import row starts below the fold.
    await pumpScoped(tester, s, SettingsPage(onReplayIntro: () {}), size: const Size(1032, 520));

    expect(find.text('设置'), findsOneWidget); // page title
    expect(find.text('选择文件夹…'), findsOneWidget);
    expect(find.text('选择图片…'), findsOneWidget);

    double top(String text) => tester.getTopLeft(find.text(text).first).dy;

    // ⇧⌘I: import card scrolled into view.
    final before = top('选择文件夹…');
    SettingsPage.reveal(SettingsAnchor.import);
    await tester.pumpAndSettle();
    final after = top('选择文件夹…');
    expect(after, lessThan(before));
    expect(after, inInclusiveRange(0, 520));

    // ⌘,: back to 每日一画 (the 开场 control).
    SettingsPage.reveal(SettingsAnchor.intro);
    await tester.pumpAndSettle();
    expect(top('首次启动'), inInclusiveRange(0, 520));
  });

  test('open() goes to settings', () async {
    final s = await testState();
    SettingsPage.open(s, SettingsAnchor.import);
    expect(s.section, Section.settings);
  });
}
