// Left sidebar (Set A Mac: 248 pt, edge-attached, no own radius).

import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../data/samples.dart';
import '../platform/mac_window.dart';
import '../theme/tokens.dart';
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
    Widget nav(Section sec, DIcon icon, String label, {int? count}) => _NavItem(
          icon: icon,
          label: label,
          count: count,
          selected: current == sec && (sec != Section.today || s.openedArtworkId == null),
          onTap: () {
            if (sec == Section.today) s.showToday();
            if (sec != Section.gallery) s.setSearch('');
            s.go(sec);
          },
        );

    return Container(
      decoration: BoxDecoration(
        color: c.glass,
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
                hint: '搜索标题或画家',
                prefix: DayIcon(DIcon.search, size: 16, color: c.t3),
                suffix: Text('⌘K', style: DayArtType.monoStyle(11, c.t3)),
                onChanged: s.setSearch,
                glass: true,
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  const _Label('浏览'),
                  nav(Section.today, DIcon.sun, '今日一画'),
                  nav(Section.gallery, DIcon.grid, '画库', count: s.artworks.length),
                  nav(Section.favorites, DIcon.heart, '收藏', count: s.favorites.length),
                  nav(Section.notes, DIcon.note, '笔记', count: s.notes.length),
                  nav(Section.history, DIcon.clock, '历史'),
                  const _Label('内容'),
                  nav(Section.storage, DIcon.drive, '存储与内容包'),
                  nav(Section.importExport, DIcon.exp, '导入与导出'),
                ],
              ),
            ),
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 12),
              padding: const EdgeInsets.fromLTRB(8, 12, 8, 16),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: c.line))),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    DayIcon(DIcon.ok, size: 16, color: c.t2),
                    const SizedBox(width: 8),
                    Text('已离线可用', style: TextStyle(fontSize: 12, height: 16 / 12, color: c.t2)),
                  ]),
                  const SizedBox(height: 4),
                  Text(
                    '$samplePackLabel · ${s.artworks.length} 幅',
                    style: DayArtType.monoStyle(12, c.t3),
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

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 24, 8, 8),
        child: Text(text,
            style: TextStyle(fontSize: 12, height: 16 / 12, color: DayArtColors.of(context).t3)),
      );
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
      padding: const EdgeInsets.only(bottom: 2),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            height: DayArtShapes.controlHeight,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: ShapeDecoration(
              color: sel ? c.s1 : (_hover ? c.line : Colors.transparent),
              shape: DayArtShapes.control(side: sel ? BorderSide(color: c.line) : BorderSide.none),
              shadows: sel
                  ? [BoxShadow(color: c.glassHighlight, offset: const Offset(0, -0.5), spreadRadius: -0.5)]
                  : null,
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
