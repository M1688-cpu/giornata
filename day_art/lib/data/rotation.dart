// Rotation frequency and slot assignment, rule v2 (intro plan §3, D4, D11).
//
// Pure functions over the assignment table (`slot key → artwork id`); the
// app state persists what they return. Times are local wall-clock times:
// a skipped DST hour has no slot, a repeated hour shares one key.
//
// The artwork shown "now" is the one in the latest row whose start lies in
// the current slot [slot start, now]. That keeps the current artwork when
// the interval changes even if the new grid's key already holds another
// row, which is never rewritten (§3.2 "已有则不动", "历史行一律不改").

import 'dart:math' as math;

import 'models.dart';

class RotationSetting {
  const RotationSetting(this.unit, this.value, {this.anchor});

  static const daily = RotationSetting(RotationUnit.day, 1);

  /// Hour intervals divide 24 so slots line up with midnight.
  static const hourValues = [1, 2, 3, 4, 6, 8, 12];
  static const maxDays = 30;

  final RotationUnit unit;
  final int value;

  /// Day rotation only: a date on which a period starts.
  final DateTime? anchor;

  static const unitKey = 'rotation_unit';
  static const valueKey = 'rotation_value';
  static const anchorKey = 'rotation_anchor';

  bool sameInterval(RotationSetting o) => unit == o.unit && value == o.value;

  /// Snaps an hour value to the nearest allowed one, clamps days to 1–30.
  RotationSetting normalized() => switch (unit) {
        RotationUnit.hour => RotationSetting(
            unit,
            hourValues.reduce((a, b) => (b - value).abs() < (a - value).abs() ? b : a),
            anchor: anchor,
          ),
        RotationUnit.day => RotationSetting(unit, value.clamp(1, maxDays), anchor: anchor),
      };

  RotationSetting withAnchor(DateTime? a) => RotationSetting(unit, value, anchor: a);

  /// Reads the stored values (settings or a user backup); unknown or missing
  /// values fall back to daily.
  static RotationSetting fromMap(Map<String, Object?> m) {
    final unit = switch (m[unitKey]) {
      'hour' => RotationUnit.hour,
      _ => RotationUnit.day,
    };
    final raw = m[valueKey];
    final value = raw is int ? raw : (raw is String ? int.tryParse(raw) : null) ?? 1;
    DateTime? anchor;
    if (m[anchorKey] case final String a when RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(a)) {
      anchor = parseDayKey(a);
    }
    return RotationSetting(unit, value < 1 ? 1 : value, anchor: anchor).normalized();
  }

  Map<String, Object?> toMap() => {
        unitKey: unit.name,
        valueKey: value,
        anchorKey: anchor == null ? null : dayKey(anchor!),
      };

  @override
  bool operator ==(Object other) =>
      other is RotationSetting && sameInterval(other) && other.anchor == anchor;

  @override
  int get hashCode => Object.hash(unit, value, anchor);

  @override
  String toString() => 'RotationSetting(${unit.name} × $value, anchor ${anchor == null ? '-' : dayKey(anchor!)})';
}

/// A preset chip in the settings card (§3.1), short to long.
class RotationPreset {
  const RotationPreset(this.label, this.unit, this.value);
  final String label;
  final RotationUnit unit;
  final int value;

  /// 「一天 8 幅」 for hour presets.
  String? get perDay => unit == RotationUnit.hour ? '一天 ${24 ~/ value} 幅' : null;

  bool matches(RotationSetting r) => r.unit == unit && r.value == value;
}

const rotationPresets = [
  RotationPreset('每小时', RotationUnit.hour, 1),
  RotationPreset('每 3 小时', RotationUnit.hour, 3),
  RotationPreset('每 6 小时', RotationUnit.hour, 6),
  RotationPreset('每 12 小时', RotationUnit.hour, 12),
  RotationPreset('每天', RotationUnit.day, 1),
  RotationPreset('每 2 天', RotationUnit.day, 2),
  RotationPreset('每 3 天', RotationUnit.day, 3),
  RotationPreset('每周', RotationUnit.day, 7),
  RotationPreset('每两周', RotationUnit.day, 14),
  RotationPreset('每 30 天', RotationUnit.day, 30),
];

class Rotation {
  Rotation._();

  static const ruleVersion = 2;

  static DateTime dateOf(DateTime t) => DateTime(t.year, t.month, t.day);
  static DateTime addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

  /// Whole calendar days from [a] to [b] (DST-safe).
  static int daysBetween(DateTime a, DateTime b) =>
      DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

  /// Day rotation: start date of the period containing [today].
  static DateTime periodStart(DateTime today, RotationSetting r) {
    final n = r.value;
    if (n <= 1) return dateOf(today);
    final anchor = r.anchor ?? dateOf(today);
    final k = (daysBetween(anchor, today) / n).floor();
    return addDays(anchor, k * n);
  }

  /// Start of the slot containing [now]: the hour slot, or the day period.
  static DateTime slotStart(DateTime now, RotationSetting r) => switch (r.unit) {
        RotationUnit.hour => DateTime(now.year, now.month, now.day, now.hour ~/ r.value * r.value),
        RotationUnit.day => periodStart(now, r),
      };

  /// Key of the row to write for [now]: the hour slot, or today's date (day
  /// rotation still writes one row per day).
  static String currentKey(DateTime now, RotationSetting r) => switch (r.unit) {
        RotationUnit.hour => slotKey(slotStart(now, r), RotationUnit.hour),
        RotationUnit.day => dayKey(now),
      };

  /// When the next artwork appears.
  static DateTime nextSlotStart(DateTime now, RotationSetting r) {
    final s = slotStart(now, r);
    return switch (r.unit) {
      RotationUnit.hour => DateTime(s.year, s.month, s.day, s.hour + r.value),
      RotationUnit.day => addDays(s, r.value),
    };
  }

  /// Next time a row has to be written: the next hour slot, or midnight.
  static DateTime nextBoundary(DateTime now, RotationSetting r) =>
      r.unit == RotationUnit.hour ? nextSlotStart(now, r) : addDays(dateOf(now), 1);

  /// Latest row whose start lies in the current slot, or null.
  static String? currentRowKey(Map<String, String> assignments, DateTime now, RotationSetting r) {
    final start = slotStart(now, r);
    String? best;
    for (final k in assignments.keys) {
      final t = parseSlotKey(k);
      if (t.isBefore(start) || t.isAfter(now)) continue;
      if (best == null || k.compareTo(best) > 0) best = k;
    }
    return best;
  }

  /// The row to write so the current slot has an artwork (§3.2 "确保当前时段
  /// 有分配"), or null when nothing needs writing.
  ///
  /// - the current key already has a row → nothing;
  /// - the slot already shows an artwork (day period with N > 1, or rows
  ///   left by another interval) → the same artwork under the current key;
  /// - otherwise a new pick: skip artworks in the latest min(n − 1, 60)
  ///   rows, seed = YYYYMMDD × 100 + HH of the key through [mix].
  static MapEntry<String, String>? ensure({
    required Map<String, String> assignments,
    required List<String> artworkIds,
    required DateTime now,
    required RotationSetting setting,
  }) {
    final key = currentKey(now, setting);
    if (assignments.containsKey(key) || artworkIds.isEmpty) return null;

    final ids = artworkIds.toSet();
    final live = {for (final e in assignments.entries) if (ids.contains(e.value)) e.key: e.value};
    final inSlot = currentRowKey(live, now, setting);
    if (inSlot != null) return MapEntry(key, live[inSlot]!);

    final recentKeys = live.keys.toList()..sort();
    final window = math.min(artworkIds.length - 1, 60);
    final recent = recentKeys.reversed.take(window).map((k) => live[k]).toSet();
    final pool = artworkIds.where((a) => !recent.contains(a)).toList();
    final candidates = pool.isEmpty ? artworkIds : pool;
    return MapEntry(key, candidates[mix(seedFor(key)) % candidates.length]);
  }

  /// YYYYMMDD × 100 + HH (HH = 0 for a day key).
  static int seedFor(String key) {
    final t = parseSlotKey(key);
    return (t.year * 10000 + t.month * 100 + t.day) * 100 + (isHourSlotKey(key) ? t.hour : 0);
  }

  static int mix(int x) {
    var h = x * 0x9E3779B1;
    h ^= h >> 15;
    h *= 0x85EBCA77;
    h ^= h >> 13;
    return h & 0x7fffffff;
  }

  /// Applies an interval change without replacing the current artwork
  /// (§3.2 "改设置何时生效"). Returns the rows to write and the new setting
  /// (with its anchor for day rotation).
  static ({Map<String, String> writes, RotationSetting setting}) change({
    required Map<String, String> assignments,
    required DateTime now,
    required RotationSetting from,
    required RotationSetting to,
    required String? currentArtworkId,
  }) {
    final today = dateOf(now);
    final writes = <String, String>{};
    switch (to.unit) {
      case RotationUnit.hour:
        final key = currentKey(now, to);
        if (currentArtworkId != null && !assignments.containsKey(key)) writes[key] = currentArtworkId;
        return (writes: writes, setting: to.withAnchor(null));
      case RotationUnit.day:
        final key = dayKey(today);
        if (currentArtworkId != null && !assignments.containsKey(key)) writes[key] = currentArtworkId;
        final s = dateOf(slotStart(now, from));
        final anchor = addDays(s, to.value).isAfter(today) ? s : addDays(today, 1);
        return (writes: writes, setting: to.withAnchor(anchor));
    }
  }

  /// Consecutive rows with the same artwork collapsed: one entry per artwork
  /// shown, oldest first, keyed by the run's first row.
  static List<({String key, String last, String artworkId})> runs(Map<String, String> assignments) {
    final keys = assignments.keys.toList()..sort();
    final out = <({String key, String last, String artworkId})>[];
    for (final k in keys) {
      final id = assignments[k]!;
      if (out.isNotEmpty && out.last.artworkId == id) {
        out[out.length - 1] = (key: out.last.key, last: k, artworkId: id);
      } else {
        out.add((key: k, last: k, artworkId: id));
      }
    }
    return out;
  }
}
