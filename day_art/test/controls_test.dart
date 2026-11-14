// Glass segmented control, glass buttons and the self-drawn switch
// (settings plan §6.3, §7.3, §8 step 6). Unit tests have no native glass,
// so NativeGlass draws its Flutter fallback (GlassSurface).

import 'package:day_art/theme/tokens.dart';
import 'package:day_art/ui/glass.dart';
import 'package:day_art/ui/pages.dart';
import 'package:day_art/ui/widgets.dart';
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

    Color track() => ((tester.widget<AnimatedContainer>(find.byType(AnimatedContainer)).decoration!
            as ShapeDecoration)
        .color)!;
    final c = DayArtColors.forPalette(DayArtPalette.linen);
    expect(track(), c.s2);
    await tester.tap(find.byType(DaySwitch));
    await tester.pumpAndSettle();
    expect(value, isTrue);
    expect(track(), c.accent);
  });

  testWidgets('settings: switch, glass segmented, pop-up and secondary buttons on glass', (tester) async {
    final s = await testState();
    await pumpScoped(tester, s, SettingsPage(onReplayIntro: () {}), size: const Size(1032, 2000));
    expect(find.byType(Switch), findsNothing);
    expect(find.byType(DaySwitch), findsOneWidget);
    // 开场 segments, frequency pop-up, 重播开场, 启动动画, 选择图片…
    expect(find.byType(NativeGlass), findsNWidgets(5));
    for (final label in ['重播开场', '启动动画', '选择图片…']) {
      expect(find.ancestor(of: find.text(label), matching: find.byType(NativeGlass)), findsOneWidget, reason: label);
    }
    // The primary button keeps its solid fill.
    expect(find.ancestor(of: find.text('选择文件夹…'), matching: find.byType(NativeGlass)), findsNothing);
    expect(find.ancestor(of: find.text('首次启动'), matching: find.byType(NativeGlass)), findsOneWidget);
    // Frequency pop-up (default rotation: 每天).
    expect(find.ancestor(of: find.text('每天'), matching: find.byType(NativeGlass)), findsOneWidget);
  });
}
