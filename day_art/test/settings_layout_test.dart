// Settings column centring (settings plan §5, §8 step 3) and copy (§6.1,
// step 4).

import 'package:day_art/data/app_state.dart';
import 'package:day_art/data/models.dart';
import 'package:day_art/theme/tokens.dart';
import 'package:day_art/ui/pages.dart';
import 'package:day_art/ui/sidebar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/harness.dart';

void main() {
  // Content area = window − inline sidebar (248, or 0 when collapsed).
  const cases = [
    (window: 720.0, sidebar: 0.0, margin: 0.0), // minimum window, no overflow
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

  group('copy (§6.1, theme-5.png rows)', () {
    // 2026-11-13 16:20, hourly ×3: next slot 18:00 today.
    final now = DateTime(2026, 11, 13, 16, 20);

    testWidgets('rows show the short notes', (tester) async {
      final s = await testState({'rotation_unit': 'hour', 'rotation_value': 3}, now);
      await pumpScoped(tester, s, SettingsPage(onReplayIntro: () {}), size: const Size(1032, 2000));
      for (final text in [
        '外观', '每日一画', '导入与导出', '存储',
        '开场', '每幅新画播放一次', '启动动画', '没有开场时播放',
        '换画频率', '下一幅 18:00', '预览', '重播开场',
        '导入作品', '复制进画廊 · 离线可看', '选择文件夹…', '选择图片…',
        '从照片导入', '备份', '收藏、笔记与历史',
        '本机内容', '内置 0 幅 · 导入 0 幅', '数据目录',
        '作品包', '名画 500 幅', '公有领域 · 按画家、流派、题材、构图分类', '从文件安装', '选择作品包…',
        'AI 整理', '自备服务 · 起草题名与介绍',
      ]) {
        expect(find.text(text), findsWidgets, reason: text);
      }
      expect(find.text('即将提供'), findsNWidgets(3));
      // Removed: tag, long sentences, 「当前这幅…起」, sparkle buttons.
      for (final gone in ['复制进 App 管理', '配置 AI 服务', '预览启动动画', '存储与内容包']) {
        expect(find.text(gone), findsNothing, reason: gone);
      }
      expect(find.textContaining('当前这幅'), findsNothing);
      expect(find.textContaining('。'), findsNothing, reason: 'notes carry no full stop');
      for (final note in ['每幅新画播放一次', '没有开场时播放', '下一幅 18:00', '复制进画廊 · 离线可看',
          '收藏、笔记与历史', '自备服务 · 起草题名与介绍', '公有领域 · 按画家、流派、题材、构图分类',
          '离线安装已下载的 .tar 作品包', '流派题材取自维基数据 · 构图为编辑草稿']) {
        // Within the §6.1 upper bounds (characters without spaces).
        expect(note.replaceAll(' ', '').length, lessThanOrEqualTo(20), reason: note);
      }
    });

    testWidgets('开场 note follows the mode', (tester) async {
      final s = await testState({'intro_mode': 'every_launch'});
      await pumpScoped(tester, s, SettingsPage(onReplayIntro: () {}), size: const Size(1032, 2000));
      expect(find.text('每次打开都播放'), findsOneWidget);
      s.introMode = IntroMode.off;
      await tester.pump();
      expect(find.text('不播放开场'), findsOneWidget);
    });

    test('rotation note: day units show the date', () async {
      final s = await testState({'rotation_unit': 'day', 'rotation_value': 1}, now);
      expect(s.rotation.unit, RotationUnit.day);
      expect(rotationNote(s), startsWith('下一幅 '));
      expect(rotationNote(s), isNot(contains(':')));
    });

    test('data directory starts with ~', () {
      expect(abbreviateHome('/Users/someone/Library/Containers/x/Data'), '~/Library/Containers/x/Data');
      expect(abbreviateHome('/tmp/x'), '/tmp/x');
    });

    testWidgets('search placeholder is 搜索', (tester) async {
      final s = await testState();
      final focus = FocusNode();
      addTearDown(focus.dispose);
      await pumpScoped(tester, s, SizedBox(width: 248, child: Sidebar(searchFocus: focus)));
      expect(find.text('搜索'), findsOneWidget);
      expect(find.text('搜索标题或画家'), findsNothing);
    });
  });
}

