// Rotation frequency and slot assignment v2 (intro plan §3.3), with an
// injected clock and an in-memory assignment table.

import 'package:day_art/data/models.dart';
import 'package:day_art/data/rotation.dart';
import 'package:flutter_test/flutter_test.dart';

/// What AppState does with the pure functions, minus SQLite.
class Store {
  Store(this.setting, {int artworks = 5}) : ids = [for (var i = 1; i <= artworks; i++) 'a$i'];

  RotationSetting setting;
  final List<String> ids;
  final assignments = <String, String>{};

  /// Ensures the slot for [now] and returns the artwork shown.
  String at(DateTime now) {
    final w = Rotation.ensure(assignments: assignments, artworkIds: ids, now: now, setting: setting);
    if (w != null) assignments.putIfAbsent(w.key, () => w.value);
    return assignments[Rotation.currentRowKey(assignments, now, setting)]!;
  }

  void change(DateTime now, RotationSetting to) {
    final current = at(now);
    final r = Rotation.change(assignments: assignments, now: now, from: setting, to: to, currentArtworkId: current);
    r.writes.forEach((k, v) => assignments.putIfAbsent(k, () => v));
    setting = r.setting;
  }
}

DateTime d(int day, [int h = 9, int m = 0]) => DateTime(2026, 11, day, h, m);

void main() {
  group('slot keys', () {
    test('format and parse both kinds', () {
      expect(slotKey(DateTime(2026, 11, 13, 15), RotationUnit.hour), '2026-11-13T15');
      expect(slotKey(DateTime(2026, 11, 13, 3), RotationUnit.hour), '2026-11-13T03');
      expect(slotKey(DateTime(2026, 11, 13, 15), RotationUnit.day), '2026-11-13');
      expect(parseSlotKey('2026-11-13T03'), DateTime(2026, 11, 13, 3));
      expect(parseSlotKey('2026-11-13'), DateTime(2026, 11, 13));
      expect(isHourSlotKey('2026-11-13T03'), isTrue);
      expect(isHourSlotKey('2026-11-13'), isFalse);
      expect(parseDayKey('2026-11-13T03'), DateTime(2026, 11, 13));
    });

    test('string order is time order', () {
      final keys = ['2026-11-14', '2026-11-13T03', '2026-11-13', '2026-11-13T00', '2026-11-12T23', '2026-11-13T12'];
      final byString = [...keys]..sort();
      final byTime = [...keys]..sort((a, b) {
          final c = parseSlotKey(a).compareTo(parseSlotKey(b));
          return c != 0 ? c : a.length.compareTo(b.length); // day key before T00
        });
      expect(byString, byTime);
      expect(byString, ['2026-11-12T23', '2026-11-13', '2026-11-13T00', '2026-11-13T03', '2026-11-13T12', '2026-11-14']);
    });
  });

  group('§3.3 cases', () {
    test('h = 3 at 00:30, 02:59, 03:00, 14:10', () {
      const r = RotationSetting(RotationUnit.hour, 3);
      expect(Rotation.currentKey(d(13, 0, 30), r), '2026-11-13T00');
      expect(Rotation.currentKey(d(13, 2, 59), r), '2026-11-13T00');
      expect(Rotation.currentKey(d(13, 3, 0), r), '2026-11-13T03');
      expect(Rotation.currentKey(d(13, 14, 10), r), '2026-11-13T12');

      final s = Store(r);
      final t00 = s.at(d(13, 0, 30));
      expect(s.at(d(13, 2, 59)), t00);
      final t03 = s.at(d(13, 3, 0));
      expect(t03, isNot(t00));
      s.at(d(13, 14, 10));
      expect(s.assignments.keys.toList()..sort(), ['2026-11-13T00', '2026-11-13T03', '2026-11-13T12']);
    });

    test('N = 3 days for 7 days: days 1–3, 4–6, 7', () {
      final s = Store(RotationSetting(RotationUnit.day, 3, anchor: DateTime(2026, 11, 1)));
      final shown = [for (var i = 1; i <= 7; i++) s.at(d(i))];
      expect(shown[1], shown[0]);
      expect(shown[2], shown[0]);
      expect(shown[3], isNot(shown[0]));
      expect(shown[4], shown[3]);
      expect(shown[5], shown[3]);
      expect(shown[6], isNot(shown[3]));
      // One row per day.
      expect(s.assignments.length, 7);
    });

    test('day 2: N 3 → 1 keeps today, changes on day 3', () {
      final s = Store(RotationSetting(RotationUnit.day, 3, anchor: DateTime(2026, 11, 1)));
      final first = s.at(d(1));
      expect(s.at(d(2)), first);
      s.change(d(2, 14), RotationSetting.daily);
      expect(s.at(d(2, 15)), first);
      expect(Rotation.nextSlotStart(d(2, 15), s.setting), DateTime(2026, 11, 3));
      expect(s.at(d(3)), isNot(first));
    });

    test('day 2: N 1 → 7 keeps the current artwork until day 8', () {
      final s = Store(RotationSetting.daily);
      s.at(d(1));
      final current = s.at(d(2));
      s.change(d(2, 14), const RotationSetting(RotationUnit.day, 7));
      expect(s.setting.anchor, DateTime(2026, 11, 2));
      for (var i = 2; i <= 8; i++) {
        expect(s.at(d(i)), current, reason: 'day $i');
      }
      expect(s.at(d(9)), isNot(current));
    });

    test('daily → every 6 hours at 14:10 keeps the artwork until 18:00', () {
      final s = Store(RotationSetting.daily);
      final current = s.at(d(13, 8));
      s.change(d(13, 14, 10), const RotationSetting(RotationUnit.hour, 6));
      expect(s.assignments['2026-11-13T12'], current);
      expect(Rotation.nextSlotStart(d(13, 14, 10), s.setting), d(13, 18));
      expect(s.at(d(13, 17, 59)), current);
      expect(s.at(d(13, 18)), isNot(current));
    });

    test('every 6 hours → daily at 14:10 keeps the artwork until midnight', () {
      final s = Store(const RotationSetting(RotationUnit.hour, 6));
      s.at(d(13, 7));
      final current = s.at(d(13, 13));
      s.change(d(13, 14, 10), RotationSetting.daily);
      expect(Rotation.nextSlotStart(d(13, 14, 10), s.setting), DateTime(2026, 11, 14));
      expect(s.at(d(13, 23, 59)), current);
      expect(s.at(d(14, 0, 1)), isNot(current));
    });

    test('existing rows are never rewritten', () {
      final s = Store(RotationSetting.daily);
      s.at(d(10));
      s.at(d(11));
      s.at(d(12));
      final before = Map.of(s.assignments);
      s.change(d(12, 10), const RotationSetting(RotationUnit.hour, 1));
      s.at(d(12, 11));
      s.change(d(12, 11, 30), const RotationSetting(RotationUnit.day, 3));
      s.at(d(13));
      before.forEach((k, v) => expect(s.assignments[k], v, reason: k));
    });
  });

  group('interval changes keep the current artwork', () {
    test('day → hour → day on the same day', () {
      final s = Store(RotationSetting.daily);
      s.at(d(13, 8)); // day row
      s.change(d(13, 9, 30), const RotationSetting(RotationUnit.hour, 1));
      final later = s.at(d(13, 10, 5)); // T10, a new artwork
      s.change(d(13, 10, 30), RotationSetting.daily);
      expect(s.at(d(13, 11)), later, reason: 'the day row is older than T10');
      expect(s.at(d(13, 23)), later);
    });

    test('h = 1 → 3 when the new grid key holds an earlier artwork', () {
      final s = Store(const RotationSetting(RotationUnit.hour, 1));
      final a = s.at(d(13, 9, 10));
      final b = s.at(d(13, 10, 10));
      expect(b, isNot(a));
      s.change(d(13, 10, 30), const RotationSetting(RotationUnit.hour, 3)); // slot 09–12, T09 exists
      expect(s.at(d(13, 11, 59)), b);
      expect(s.at(d(13, 12)), isNot(b));
    });

    test('hour values snap to divisors of 24, days clamp to 1–30', () {
      expect(const RotationSetting(RotationUnit.hour, 5).normalized().value, 4);
      expect(const RotationSetting(RotationUnit.hour, 24).normalized().value, 12);
      expect(const RotationSetting(RotationUnit.day, 45).normalized().value, 30);
      expect(const RotationSetting(RotationUnit.day, 0).normalized().value, 1);
    });
  });

  group('picks', () {
    test('a new pick avoids the most recent n − 1 artworks', () {
      final s = Store(RotationSetting.daily);
      final seen = <String>{};
      for (var i = 1; i <= 5; i++) {
        seen.add(s.at(d(i)));
      }
      expect(seen.length, 5, reason: 'five artworks, five different days');
    });

    test('same input, same result', () {
      final a = Store(const RotationSetting(RotationUnit.hour, 3));
      final b = Store(const RotationSetting(RotationUnit.hour, 3));
      for (var h = 0; h < 24; h += 3) {
        expect(a.at(d(13, h)), b.at(d(13, h)));
      }
    });

    test('seed = YYYYMMDD × 100 + HH', () {
      expect(Rotation.seedFor('2026-11-13T15'), 2026111315);
      expect(Rotation.seedFor('2026-11-13'), 2026111300);
    });

    test('no artworks: nothing to write', () {
      final s = Store(RotationSetting.daily, artworks: 0);
      expect(Rotation.ensure(assignments: s.assignments, artworkIds: s.ids, now: d(13), setting: s.setting), isNull);
    });
  });

  group('DST (America/New_York wall clock)', () {
    test('hour slots follow the wall clock', () {
      // 2026-11-01 01:30 happens twice in New York; both share T01.
      const r = RotationSetting(RotationUnit.hour, 1);
      expect(Rotation.currentKey(DateTime(2026, 11, 1, 1, 30), r), '2026-11-01T01');
      expect(Rotation.daysBetween(DateTime(2026, 10, 31), DateTime(2026, 11, 2)), 2);
      expect(Rotation.daysBetween(DateTime(2026, 3, 7), DateTime(2026, 3, 9)), 2);
    });
  });

  group('settings map (user backup fields)', () {
    test('round-trips', () {
      final r = RotationSetting(RotationUnit.day, 7, anchor: DateTime(2026, 11, 2));
      expect(RotationSetting.fromMap(r.toMap()), r);
      expect(r.toMap(), {'rotation_unit': 'day', 'rotation_value': 7, 'rotation_anchor': '2026-11-02'});
    });

    test('missing or bad values fall back to daily', () {
      expect(RotationSetting.fromMap({}), RotationSetting.daily);
      expect(RotationSetting.fromMap({'rotation_unit': 'week', 'rotation_value': 'x'}), RotationSetting.daily);
      expect(RotationSetting.fromMap({'rotation_unit': 'hour', 'rotation_value': 5}).value, 4);
      expect(RotationSetting.fromMap({'rotation_anchor': '13/11/2026'}).anchor, isNull);
    });
  });

  test('runs collapse consecutive rows of the same artwork', () {
    final runs = Rotation.runs({
      '2026-11-11': 'a1',
      '2026-11-12': 'a1',
      '2026-11-13': 'a1',
      '2026-11-13T12': 'a2',
      '2026-11-13T15': 'a3',
      '2026-11-14': 'a3',
    });
    expect([for (final r in runs) '${r.key}…${r.last}=${r.artworkId}'], [
      '2026-11-11…2026-11-13=a1',
      '2026-11-13T12…2026-11-13T12=a2',
      '2026-11-13T15…2026-11-14=a3',
    ]);
  });
}
