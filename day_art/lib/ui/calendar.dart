// Calendar popover: only days with an assignment are selectable. A day
// opens on its first slot; with hour rotation the cell shows 「共 n 幅」
// (intro plan §3.2).

import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../theme/tokens.dart';
import 'icons.dart';

class CalendarPopover extends StatefulWidget {
  const CalendarPopover({
    super.key,
    required this.initialMonth,
    required this.slotsPerDay,
    required this.selected,
    required this.today,
    required this.onPick,
  });

  final DateTime initialMonth;

  /// `YYYY-MM-DD` → artworks shown that day.
  final Map<String, int> slotsPerDay;
  final DateTime selected;
  final DateTime today;
  final ValueChanged<DateTime> onPick;

  @override
  State<CalendarPopover> createState() => _CalendarPopoverState();
}

class _CalendarPopoverState extends State<CalendarPopover> {
  late DateTime _month = DateTime(widget.initialMonth.year, widget.initialMonth.month);

  DateTime? get _firstAssigned {
    if (widget.slotsPerDay.isEmpty) return null;
    return parseDayKey(widget.slotsPerDay.keys.reduce((a, b) => a.compareTo(b) <= 0 ? a : b));
  }

  @override
  Widget build(BuildContext context) {
    final c = DayArtColors.of(context);
    final first = DateTime(_month.year, _month.month, 1);
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final lead = first.weekday - 1; // Monday first
    final canPrev = _firstAssigned != null &&
        DateTime(_firstAssigned!.year, _firstAssigned!.month).isBefore(_month);
    final canNext = DateTime(widget.today.year, widget.today.month).isAfter(_month);

    Widget arrow(DIcon icon, bool enabled, int delta) => IconButtonLite(
          icon: icon,
          enabled: enabled,
          onTap: () => setState(() => _month = DateTime(_month.year, _month.month + delta)),
        );

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          arrow(DIcon.left, canPrev, -1),
          Expanded(
            child: Center(
              child: Text('${_month.year}年${_month.month}月',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: c.t1)),
            ),
          ),
          arrow(DIcon.right, canNext, 1),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          for (final w in const ['一', '二', '三', '四', '五', '六', '日'])
            Expanded(child: Center(child: Text(w, style: TextStyle(fontSize: 11, color: c.t3)))),
        ]),
        const SizedBox(height: 4),
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (var i = 0; i < lead; i++) const SizedBox(),
            for (var d = 1; d <= daysInMonth; d++) _day(context, DateTime(_month.year, _month.month, d)),
          ],
        ),
        const SizedBox(height: 4),
        Text('只有分配过作品的日子可以选择', style: TextStyle(fontSize: 11, color: c.t3)),
      ]),
    );
  }

  Widget _day(BuildContext context, DateTime d) {
    final c = DayArtColors.of(context);
    final count = widget.slotsPerDay[dayKey(d)] ?? 0;
    final has = count > 0;
    final sel = d == widget.selected;
    final isToday = d == widget.today;
    return GestureDetector(
      onTap: has ? () => widget.onPick(d) : null,
      child: MouseRegion(
        cursor: has ? SystemMouseCursors.click : SystemMouseCursors.basic,
        child: Container(
          margin: const EdgeInsets.all(2),
          decoration: ShapeDecoration(
            color: sel ? c.button : Colors.transparent,
            shape: const CircleBorder(),
          ),
          child: Stack(alignment: Alignment.center, children: [
            Text('${d.day}',
                style: DayArtType.monoStyle(12, sel ? c.onButton : (has ? c.t1 : c.t3.withValues(alpha: 0.5)))
                    .copyWith(fontWeight: isToday ? FontWeight.w600 : FontWeight.w400)),
            if (count > 1)
              Positioned(
                right: 0,
                bottom: 0,
                child: Text('共 $count 幅',
                    style: TextStyle(fontSize: 8, height: 1, color: sel ? c.onButton : c.t3)),
              )
            else if (has && !sel)
              Positioned(
                bottom: 4,
                child: Container(width: 4, height: 4, decoration: ShapeDecoration(color: c.accent, shape: const CircleBorder())),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Small 32 pt round icon button for popovers.
class IconButtonLite extends StatelessWidget {
  const IconButtonLite({super.key, required this.icon, required this.onTap, this.enabled = true});
  final DIcon icon;
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final c = DayArtColors.of(context);
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        child: SizedBox(
          width: DayArtShapes.controlHeight,
          height: DayArtShapes.controlHeight,
          child: Center(child: DayIcon(icon, size: 16, color: enabled ? c.t2 : c.t3.withValues(alpha: 0.4))),
        ),
      ),
    );
  }
}
