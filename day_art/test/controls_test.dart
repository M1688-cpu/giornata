// Glass segmented control, glass buttons and the self-drawn switch
// (settings plan §6.3, §7.3, §8 step 6). Unit tests have no native glass,
// so NativeGlass draws its Flutter fallback (GlassSurface).

import 'package:day_art/theme/tokens.dart';
import 'package:day_art/ui/glass.dart';
import 'package:day_art/ui/pages.dart';
import 'package:day_art/ui/widgets.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/harness.dart';

void main() {
  testWidgets('DaySwitch: system size, accent track when on, toggles', (tester) async {
    final s = await testState({'palette': 'linen'});
    var value = false;
    await pumpScoped(
      tester,
      s,
      Center(
        child: StatefulBuilder(
          builder: (context, setState) => DaySwitch(value: value, onChanged: (v) => setState(() => value = v)),
        ),
      ),
    );
    expect(tester.getSize(find.byType(DaySwitch)), DaySwitch.size);
    expect(DaySwitch.size, const Size(54, 24));

    Color track() =>
        ((tester.widget<DecoratedBox>(find.byKey(DaySwitch.trackKey)).decoration as ShapeDecoration).color)!;
    final c = DayArtColors.forPalette(DayArtPalette.linen);
    expect(track(), c.s2);
    await tester.tap(find.byType(DaySwitch));
    await tester.pumpAndSettle();
    expect(value, isTrue);
    expect(track(), c.accent);
  });

  testWidgets('DaySwitch: the knob drags and settles on the nearer side', (tester) async {
    final s = await testState({'palette': 'linen'});
    var value = false;
    await pumpScoped(
      tester,
      s,
      Center(
        child: StatefulBuilder(
          builder: (context, setState) => DaySwitch(value: value, onChanged: (v) => setState(() => value = v)),
        ),
      ),
    );
    final box = tester.getRect(find.byType(DaySwitch));
    Rect knob() => tester.getRect(find.descendant(of: find.byType(DaySwitch), matching: find.byType(Positioned)).last);

    // At rest: a 2 pt gap on every side of the knob.
    expect(knob().left - box.left, 2);
    expect(knob().top - box.top, 2);
    expect(box.bottom - knob().bottom, 2);

    // A short slide that stays on the left half: no change.
    final g = await tester.startGesture(box.centerLeft + const Offset(14, 0), kind: PointerDeviceKind.mouse);
    await g.moveBy(const Offset(4, 0));
    await g.moveBy(const Offset(4, 0));
    await tester.pump();
    expect(knob().left - box.left, greaterThan(2)); // follows the pointer
    await g.up();
    await tester.pumpAndSettle();
    expect(value, isFalse);
    expect(knob().left - box.left, 2);

    // Slide across: switches on, knob ends 2 pt from the right edge.
    final g2 = await tester.startGesture(box.centerLeft + const Offset(14, 0), kind: PointerDeviceKind.mouse);
    for (var i = 0; i < 6; i++) {
      await g2.moveBy(const Offset(5, 0));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await g2.up();
    await tester.pumpAndSettle();
    expect(value, isTrue);
    expect(box.right - knob().right, 2);
  });

  testWidgets('settings: switch, glass segmented, pop-up and secondary buttons on glass', (tester) async {
    final s = await testState();
    await pumpScoped(tester, s, SettingsPage(onReplayIntro: () {}), size: const Size(1032, 2000));
    expect(find.byType(Switch), findsNothing);
    expect(find.byType(DaySwitch), findsOneWidget);
    // 开场 segments, frequency pop-up, 重播开场, 启动动画, 选择图片…, 高清原图
    expect(find.byType(NativeGlass), findsNWidgets(6));
    for (final label in ['重播开场', '启动动画', '选择图片…', '高清原图 · 约 2 GB']) {
      expect(find.ancestor(of: find.text(label), matching: find.byType(NativeGlass)), findsOneWidget, reason: label);
    }
    // The primary button keeps its solid fill.
    expect(find.ancestor(of: find.text('选择文件夹…'), matching: find.byType(NativeGlass)), findsNothing);
    expect(find.ancestor(of: find.text('首次启动'), matching: find.byType(NativeGlass)), findsOneWidget);
    // Frequency pop-up (default rotation: 每天).
    expect(find.ancestor(of: find.text('每天'), matching: find.byType(NativeGlass)), findsOneWidget);
  });
}
