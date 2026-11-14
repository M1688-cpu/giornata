// Rotation frequency pop-up button (settings plan §6.2, §8 step 5).

import 'package:day_art/data/models.dart';
import 'package:day_art/data/rotation.dart';
import 'package:day_art/platform/mac_window.dart';
import 'package:day_art/ui/pages.dart';
import 'package:day_art/ui/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/harness.dart';

void main() {
  tearDown(() => MacWindow.debugShowMenu = null);

  test('menu: hour presets, day presets, 自定义…, current one checked', () {
    final menu = rotationMenu(const RotationSetting(RotationUnit.hour, 3));
    expect([for (final m in menu) m.separator ? '-' : m.title], [
      '每小时', '每 3 小时', '每 6 小时', '每 12 小时', '-',
      '每天', '每 2 天', '每 3 天', '每周', '每两周', '每 30 天', '-', '自定义…',
    ]);
    expect([for (final m in menu) if (m.checked) m.title], ['每 3 小时']);
    final custom = rotationMenu(const RotationSetting(RotationUnit.hour, 8));
    expect([for (final m in custom) if (m.checked) m.title], ['自定义…']);
  });

  test('label: preset name, else 每 N 小时 / 每 N 天', () {
    expect(rotationLabel(const RotationSetting(RotationUnit.day, 7)), '每周');
    expect(rotationLabel(const RotationSetting(RotationUnit.hour, 8)), '每 8 小时');
    expect(rotationLabel(const RotationSetting(RotationUnit.day, 5)), '每 5 天');
  });

  testWidgets('one button replaces the chips; picks change rotation; 自定义… opens the stepper', (tester) async {
    final s = await testState({'rotation_unit': 'hour', 'rotation_value': 3}, DateTime(2026, 11, 13, 16, 20));
    await pumpScoped(tester, s, SettingsPage(onReplayIntro: () {}), size: const Size(1032, 2000));

    expect(find.byType(DayPopUpButton), findsOneWidget);
    expect(find.byType(DayChip), findsNothing, reason: 'the 11 chips are gone');
    expect(find.text('每 3 小时'), findsOneWidget);

    List<MenuEntry>? shown;
    Future<void> pick(String id) async {
      MacWindow.debugShowMenu = (items) async {
        shown = items;
        return id;
      };
      await tester.tap(find.byType(DayPopUpButton));
      await tester.pumpAndSettle();
    }

    await pick('day:7');
    expect(shown!.firstWhere((m) => m.checked).title, '每 3 小时');
    expect(s.rotation.unit, RotationUnit.day);
    expect(s.rotation.value, 7);
    expect(find.text('每周'), findsOneWidget);
    expect(find.text('小时'), findsNothing, reason: 'stepper closed');

    await pick(customId);
    expect(find.text('小时'), findsOneWidget); // unit segments
    expect(find.text('每 7 天'), findsOneWidget); // stepper value

    await pick('hour:1');
    expect(s.rotation.unit, RotationUnit.hour);
    expect(s.rotation.value, 1);
    expect(find.text('每 1 小时'), findsNothing, reason: 'stepper closed again');

    // Dismissed menu: nothing changes.
    MacWindow.debugShowMenu = (_) async => null;
    await tester.tap(find.byType(DayPopUpButton));
    await tester.pumpAndSettle();
    expect(s.rotation.value, 1);

    // setRotation schedules the next-slot timer: cancel it.
    await tester.pumpWidget(const SizedBox());
    s.dispose();
  });
}
