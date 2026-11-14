// Intro mode: decision table and migration (intro plan §2.2, §2.3, D3).

import 'package:day_art/data/app_state.dart';
import 'package:day_art/ui/launch_glass.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('decideIntro', () {
    bool decide(IntroMode mode, {bool hasArtwork = true, String? last, String slot = '2026-11-13'}) =>
        AppState.decideIntro(mode: mode, hasArtwork: hasArtwork, lastShownSlot: last, currentSlot: slot);

    test('no artwork in the current slot: never', () {
      for (final m in IntroMode.values) {
        expect(decide(m, hasArtwork: false), isFalse, reason: m.name);
      }
    });

    test('off: never', () {
      expect(decide(IntroMode.off), isFalse);
      expect(decide(IntroMode.off, last: '2026-11-12'), isFalse);
    });

    test('every launch: always, even when this slot was seen', () {
      expect(decide(IntroMode.everyLaunch), isTrue);
      expect(decide(IntroMode.everyLaunch, last: '2026-11-13'), isTrue);
    });

    test('first launch: only when this slot has not been seen', () {
      expect(decide(IntroMode.firstLaunch), isTrue);
      expect(decide(IntroMode.firstLaunch, last: '2026-11-12'), isTrue);
      expect(decide(IntroMode.firstLaunch, last: '2026-11-13'), isFalse);
    });

    test('first launch with hourly slots: each new slot plays once', () {
      expect(decide(IntroMode.firstLaunch, last: '2026-11-13T12', slot: '2026-11-13T15'), isTrue);
      expect(decide(IntroMode.firstLaunch, last: '2026-11-13T15', slot: '2026-11-13T15'), isFalse);
      // A day key never equals an hour key.
      expect(decide(IntroMode.firstLaunch, last: '2026-11-13', slot: '2026-11-13T00'), isTrue);
    });
  });

  group('migrateIntroMode', () {
    Future<(IntroMode, SharedPreferences)> migrate(Map<String, Object> values) async {
      SharedPreferences.setMockInitialValues(values);
      final prefs = await SharedPreferences.getInstance();
      return (await AppState.migrateIntroMode(prefs), prefs);
    }

    test('old intro_enabled = false → off, old key kept', () async {
      final (mode, prefs) = await migrate({'intro_enabled': false});
      expect(mode, IntroMode.off);
      expect(prefs.getString('intro_mode'), 'off');
      expect(prefs.getBool('intro_enabled'), isFalse);
    });

    test('old intro_enabled = true → first launch', () async {
      final (mode, prefs) = await migrate({'intro_enabled': true});
      expect(mode, IntroMode.firstLaunch);
      expect(prefs.getString('intro_mode'), 'first_launch');
    });

    test('nothing stored → first launch (default)', () async {
      final (mode, prefs) = await migrate({});
      expect(mode, IntroMode.firstLaunch);
      expect(prefs.getString('intro_mode'), 'first_launch');
    });

    test('intro_mode wins over the old key', () async {
      final (mode, prefs) = await migrate({'intro_mode': 'every_launch', 'intro_enabled': false});
      expect(mode, IntroMode.everyLaunch);
      expect(prefs.getString('intro_mode'), 'every_launch');
    });

    test('an unknown stored value is replaced by the migration', () async {
      final (mode, prefs) = await migrate({'intro_mode': 'sometimes', 'intro_enabled': false});
      expect(mode, IntroMode.off);
      expect(prefs.getString('intro_mode'), 'off');
    });
  });

  test('db names round-trip', () {
    for (final m in IntroMode.values) {
      expect(IntroModeDb.parse(m.db), m);
    }
    expect(IntroModeDb.parse(null), isNull);
  });

  group('LaunchKind.decide (§4.1, §4.3, §7)', () {
    LaunchKind decide({
      bool intro = false,
      bool enabled = true,
      bool motion = false,
      bool transparency = false,
      bool contrast = false,
    }) =>
        LaunchKind.decide(
          showIntro: intro,
          animationEnabled: enabled,
          reduceMotion: motion,
          reduceTransparency: transparency,
          increaseContrast: contrast,
        );

    test('intro wins; the glass never plays with it', () {
      expect(decide(intro: true), LaunchKind.intro);
      expect(decide(intro: true, enabled: false), LaunchKind.intro);
    });
    test('no intro: glass when enabled, nothing when switched off', () {
      expect(decide(), LaunchKind.glass);
      expect(decide(enabled: false), LaunchKind.none);
    });
    test('reduce motion / transparency / contrast: opaque 200 ms fade', () {
      expect(decide(motion: true), LaunchKind.fade);
      expect(decide(transparency: true), LaunchKind.fade);
      expect(decide(contrast: true), LaunchKind.fade);
      expect(decide(enabled: false, motion: true), LaunchKind.none);
    });
  });
}
