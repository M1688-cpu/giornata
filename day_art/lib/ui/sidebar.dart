// Left sidebar (Set A Mac: 248 pt, edge-attached, no own radius).

import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../platform/mac_window.dart';
import '../theme/tokens.dart';
import 'glass.dart';
import 'icons.dart';
import 'widgets.dart';

class Sidebar extends StatefulWidget {
  const Sidebar({super.key, required this.searchFocus});
  final FocusNode searchFocus;

  @override
  State<Sidebar> createState() => _SidebarState();
}

class _SidebarState extends State<Sidebar> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = DayArtColors.of(context);
    if (s.searchQuery.isEmpty && _search.text.isNotEmpty) _search.clear();

    final current = s.section;
    bool isSelected(Section sec) => current == sec && (sec != Section.today || s.openedArtworkId == null);
    final entries = <(Section, DIcon, String, int?)>[
      (Section.today, DIcon.sun, '今日一画', null),
      (Section.gallery, DIcon.grid, '画廊', s.artworks.length),
      (Section.favorites, DIcon.heart, '收藏', s.favorites.length),
      (Section.notes, DIcon.note, '笔记', s.notes.length),
      (Section.history, DIcon.clock, '足迹', null),
      (Section.settings, DIcon.settings, '设置', null),
    ];

    return Container(
      decoration: BoxDecoration(
        color: c.side,
        border: Border(right: BorderSide(color: c.line)),
      ),
      child: DefaultTextStyle(
        style: TextStyle(fontSize: 14, height: 20 / 14, color: c.t2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Traffic-light row doubles as a window drag area.
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: (_) => MacWindow.startDrag(),
              onDoubleTap: MacWindow.zoomWindow,
              child: const SizedBox(height: 40),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Text('Day Art', style: DayArtType.serifStyle(17, 20, c.t1)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: DayTextField(
                controller: _search,
                focusNode: widget.searchFocus,
                hint: '搜索',
                prefix: DayIcon(DIcon.search, size: 16, color: c.t3),
                onChanged: s.setSearch,
                glass: true,
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 20, 12, 16),
                children: [
                  _NavGroup(
                    selected: entries.indexWhere((e) => isSelected(e.$1)),
                    children: [
                      for (final (sec, icon, label, count) in entries)
                        _NavItem(
                          icon: icon,
                          label: label,
                          count: count,
                          selected: isSelected(sec),
                          onTap: () {
                            if (sec == Section.today) s.showToday();
                            if (sec != Section.gallery) s.setSearch('');
                            s.go(sec);
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The nav rows over one Liquid Glass lens that slides to the selected row.
/// The leading edge runs ahead and the trailing edge catches up, so the lens
/// stretches on the way and narrows a touch, like a drop, then settles.
class _NavGroup extends StatefulWidget {
  const _NavGroup({required this.selected, required this.children});

  /// Index of the selected row; -1 hides the lens.
  final int selected;
  final List<Widget> children;

  static const pitch = DayArtShapes.controlHeight + _NavItem.gap;

  /// The glass lens (tests read its rect).
  static const lensKey = ValueKey('nav-lens');

  @override
  State<_NavGroup> createState() => _NavGroupState();
}

class _NavGroupState extends State<_NavGroup> with SingleTickerProviderStateMixin {
  static const _h = DayArtShapes.controlHeight;
  static const _lead = Cubic(.2, .8, .25, 1.06);
  static const _trail = Cubic(.5, 0, .2, 1);

  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 440), value: 1);

  /// Lens edges when the current move started, and where it is going.
  late double _fromTop = _rowTop(widget.selected), _fromBottom = _fromTop + _h;
  late double _toTop = _fromTop;

  static double _rowTop(int i) => i < 0 ? 0 : i * _NavGroup.pitch;

  @override
  void didUpdateWidget(_NavGroup old) {
    super.didUpdateWidget(old);
    if (widget.selected == old.selected || widget.selected < 0) return;
    if (old.selected < 0) {
      // Appearing: in place, no travel.
      _fromTop = _toTop = _rowTop(widget.selected);
      _fromBottom = _fromTop + _h;
      _c.value = 1;
      return;
    }
    // Retarget from wherever the lens is now (clicks mid-move stay smooth).
    final (top, bottom) = _edges();
    _fromTop = top;
    _fromBottom = bottom;
    _toTop = _rowTop(widget.selected);
    _c.forward(from: 0);
  }

  (double, double) _edges() {
    final t = _c.value;
    final down = _toTop >= _fromTop;
    final top = lerpDouble(_fromTop, _toTop, (down ? _trail : _lead).transform(t));
    final bottom = lerpDouble(_fromBottom, _toTop + _h, (down ? _lead : _trail).transform(t));
    return (top, bottom);
  }

  static double lerpDouble(double a, double b, double t) => a + (b - a) * t;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final (top, bottom) = _edges();
          final stretch = (bottom - top - _h).clamp(0.0, double.infinity);
          final squeeze = (stretch * 0.05).clamp(0.0, 4.0);
          return Positioned(
            top: top,
            height: bottom - top,
            left: squeeze,
            right: squeeze,
            child: IgnorePointer(
              key: _NavGroup.lensKey,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 160),
                opacity: widget.selected < 0 ? 0 : 1,
                child: const NativeGlass(child: SizedBox.expand()),
              ),
            ),
          );
        },
      ),
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: widget.children),
    ]);
  }
}

class _NavItem extends StatefulWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.count,
  });
  final DIcon icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int? count;

  static const gap = 2.0;

  @override
  State<_NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<_NavItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = DayArtColors.of(context);
    final sel = widget.selected;
    return Padding(
      padding: const EdgeInsets.only(bottom: _NavItem.gap),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            height: DayArtShapes.controlHeight,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            // The selected row shows the group's glass lens through it.
            decoration: ShapeDecoration(
              color: !sel && _hover ? c.line : Colors.transparent,
              shape: DayArtShapes.control(),
            ),
            child: Row(children: [
              DayIcon(widget.icon, color: sel ? c.t1 : c.t2),
              const SizedBox(width: 8),
              Expanded(
                child: Text(widget.label,
                    style: TextStyle(fontSize: 14, color: sel ? c.t1 : c.t2)),
              ),
              if (widget.count != null)
                Text('${widget.count}', style: DayArtType.monoStyle(12, c.t3)),
            ]),
          ),
        ),
      ),
    );
  }
}
