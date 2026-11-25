// 设置 (settings plan §3): appearance, 每日一画, import, storage, AI.

import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../data/import_service.dart';
import '../data/models.dart';
import '../data/pack_service.dart';
import '../data/rotation.dart';
import '../platform/mac_window.dart';
import '../theme/tokens.dart';
import 'icons.dart';
import 'widgets.dart';

class _PageFrame extends StatelessWidget {
  const _PageFrame({required this.title, required this.children});

  static const maxWidth = 720.0;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = DayArtColors.of(context);
    // Settings plan §5: the scroll view fills the content area (scroll bar at
    // the window edge); the column is at most 720 wide (32 padding each side)
    // and centred once the content area is wider. Short pages: lay out every
    // panel so Scrollable.ensureVisible can reach any of them.
    return SingleChildScrollView(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          key: SettingsPage.columnKey,
          constraints: const BoxConstraints(maxWidth: _PageFrame.maxWidth),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(32, 76, 32, 48),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(title, style: DayArtType.serifStyle(28, 32, c.t1)),
              const SizedBox(height: 24),
              ...children,
            ]),
          ),
        ),
      ),
    );
  }
}

/// Group heading above a rows card (settings plan §6, D1).
class _Group extends StatelessWidget {
  const _Group({super.key, required this.title, required this.child, this.first = false});
  final String title;
  final Widget child;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final c = DayArtColors.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: EdgeInsets.fromLTRB(4, first ? 0 : 24, 4, 8),
        child: Text(title, style: TextStyle(fontSize: 13, height: 20 / 13, color: c.t2)),
      ),
      child,
    ]);
  }
}

/// Rounded card of rows separated by hairlines.
class _Rows extends StatelessWidget {
  const _Rows({required this.children, this.padding = const EdgeInsets.symmetric(horizontal: 20)});
  final List<Widget> children;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final c = DayArtColors.of(context);
    return Container(
      padding: padding,
      decoration: ShapeDecoration(color: c.s1, shape: DayArtShapes.container(side: BorderSide(color: c.line))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, row) in children.indexed) ...[
          if (i > 0) Divider(height: 1, thickness: 1, color: c.line),
          row,
        ],
      ]),
    );
  }
}

/// One settings row: name and a one-line note on the left, control on the
/// right, optional content below (import progress, custom rotation).
class _Row extends StatelessWidget {
  const _Row({required this.title, this.note, this.noteWidget, this.trailing, this.below});
  final String title;
  final String? note;
  final Widget? noteWidget;
  final Widget? trailing;
  final Widget? below;

  @override
  Widget build(BuildContext context) {
    final c = DayArtColors.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: TextStyle(fontSize: 13, height: 20 / 13, color: c.t1)),
                if (note != null)
                  Text(note!, style: TextStyle(fontSize: 12, height: 16 / 12, color: c.t3)),
                ?noteWidget,
              ]),
            ),
            if (trailing != null) ...[const SizedBox(width: 12), trailing!],
          ]),
          if (below != null) ...[const SizedBox(height: 12), below!],
        ]),
      ),
    );
  }
}

/// 「即将提供」 in place of a control that does not exist yet (§6.3).
class _Soon extends StatelessWidget {
  const _Soon();
  @override
  Widget build(BuildContext context) =>
      Text('即将提供', style: TextStyle(fontSize: 12, color: DayArtColors.of(context).t3));
}

/// `/Users/<name>/…` → `~/…` (§6.1).
String abbreviateHome(String path) => path.replaceFirst(RegExp(r'^/Users/[^/]+'), '~');

// ---- Import (settings › 导入与导出) ----------------------------------------

/// Import job state lives on the settings page's State (plan §3): switching
/// away and back while a job runs keeps the same ImportJob only as long as
/// the page stays mounted, as before the merge.
mixin _ImportJobs<T extends StatefulWidget> on State<T> {
  ImportJob? job;

  bool get importBusy {
    final j = job;
    return j != null && (j.phase == ImportPhase.scanning || j.phase == ImportPhase.running);
  }

  Future<void> pickFolder() async {
    final dir = await getDirectoryPath(confirmButtonText: '导入');
    if (dir == null || !mounted) return;
    final j = ImportJob(AppScope.read(context), 'folder');
    setState(() => job = j);
    await j.scanFolder(dir);
  }

  Future<void> pickFiles() async {
    final files = await openFiles(acceptedTypeGroups: [
      XTypeGroup(label: '图片', extensions: importExtensions.toList(), uniformTypeIdentifiers: const ['public.image']),
    ], confirmButtonText: '导入');
    if (files.isEmpty || !mounted) return;
    final j = ImportJob(AppScope.read(context), 'files');
    setState(() => job = j);
    await j.scanFiles([for (final f in files) f.path]);
  }
}

class _JobView extends StatelessWidget {
  const _JobView({required this.job});
  final ImportJob job;

  @override
  Widget build(BuildContext context) {
    final c = DayArtColors.of(context);
    final small = TextStyle(fontSize: 13, height: 20 / 13, color: c.t2);
    switch (job.phase) {
      case ImportPhase.scanning:
        return Row(children: [
          const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 1.5)),
          const SizedBox(width: 12),
          Text('正在扫描…', style: small),
        ]);
      case ImportPhase.ready:
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
            job.candidates.isEmpty
                ? '没有找到可导入的图片。'
                : '找到 ${job.candidates.length} 张图片，预计占用 ${formatBytes(job.estimatedBytes)}'
                    '${job.skippedOther > 0 ? '；${job.skippedOther} 个其他文件已忽略' : ''}。',
            style: small,
          ),
          if (job.candidates.isNotEmpty) ...[
            const SizedBox(height: 12),
            DayButton(label: '开始导入', onPressed: () => job.run()),
          ],
        ]);
      case ImportPhase.running:
        final total = job.candidates.length;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ClipPath(
            clipper: ShapeBorderClipper(shape: DayArtShapes.control()),
            child: LinearProgressIndicator(
              value: total == 0 ? null : job.processed / total,
              minHeight: 4,
              color: c.accent,
              backgroundColor: c.s2,
            ),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: Text('${job.processed} / $total  ${job.current ?? ''}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: DayArtType.monoStyle(12, c.t3)),
            ),
            DayButton(label: job.cancelling ? '正在取消…' : '取消', quiet: true, onPressed: job.cancelling ? null : job.cancel),
          ]),
        ]);
      case ImportPhase.done:
      case ImportPhase.cancelled:
        return _Results(job: job);
    }
  }
}

class _Results extends StatelessWidget {
  const _Results({required this.job});
  final ImportJob job;

  @override
  Widget build(BuildContext context) {
    final c = DayArtColors.of(context);
    final s = AppScope.read(context);
    Widget group(ImportOutcome o, String label) {
      final items = job.results.where((r) => r.outcome == o).toList();
      return Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: EdgeInsets.zero,
          dense: true,
          enabled: items.isNotEmpty,
          title: Text('$label  ${items.length}', style: TextStyle(fontSize: 13, color: items.isEmpty ? c.t3 : c.t1)),
          children: [
            for (final r in items.take(200))
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text('${r.name}${r.message != null ? '  · ${r.message}' : ''}',
                      style: DayArtType.monoStyle(12, c.t3)),
                ),
              ),
            if (o == ImportOutcome.tooSmall && items.isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(top: 8, bottom: 8),
                  child: DayButton(
                    label: '仍然加入这 ${items.length} 张',
                    quiet: true,
                    onPressed: () => job.run(force: true, only: [for (final r in items) r.path]),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(job.phase == ImportPhase.cancelled ? '已取消。已处理的作品已保留。' : '导入完成。',
          style: TextStyle(fontSize: 13, color: c.t1, fontWeight: FontWeight.w500)),
      const SizedBox(height: 4),
      group(ImportOutcome.imported, '已导入'),
      group(ImportOutcome.duplicate, '重复'),
      group(ImportOutcome.tooSmall, '过小（短边 < $minShortEdge px）'),
      group(ImportOutcome.failed, '无法读取'),
      const SizedBox(height: 8),
      if (job.count(ImportOutcome.imported) > 0)
        DayButton(label: '在画廊中查看', icon: DIcon.grid, onPressed: () => s.go(Section.gallery)),
    ]);
  }
}

// ---- Content packs (settings › 作品包) -------------------------------------

/// 名画 500 幅: download the 标准版 or 高清原图 from the catalog, or install
/// a pack file. Works already in the gallery (e.g. imported from the same
/// folder) are matched by checksum and updated in place.
class _PackCard extends StatefulWidget {
  const _PackCard();

  static const pack = 'masterpieces-500';

  @override
  State<_PackCard> createState() => _PackCardState();
}

class _PackCardState extends State<_PackCard> {
  PackStatus? _status;
  int _seen = -1;

  Future<void> _refresh(AppState s) async {
    final st = await PackStatus.load(s, _PackCard.pack);
    if (mounted) setState(() => _status = st);
  }

  Future<void> _download(String kind) async {
    final s = AppScope.read(context);
    if (PackJob.current.value?.busy == true) return;
    await PackJob(s).installFromCatalog(kind);
    if (mounted) await _refresh(s);
  }

  Future<void> _fromFile() async {
    final s = AppScope.read(context);
    if (PackJob.current.value?.busy == true) return;
    final f = await openFile(acceptedTypeGroups: const [
      XTypeGroup(label: '作品包', extensions: ['tar'], uniformTypeIdentifiers: ['public.tar-archive']),
    ], confirmButtonText: '安装');
    if (f == null || !mounted) return;
    await PackJob(s).installFromFile(f.path);
    if (mounted) await _refresh(s);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    // Re-count when the library changes (an import, another install).
    if (_seen != s.artworks.length) {
      _seen = s.artworks.length;
      _refresh(s);
    }
    return ValueListenableBuilder(
      valueListenable: PackJob.current,
      builder: (context, job, _) {
        final busy = job?.busy == true;
        final st = _status;
        final note = st == null
            ? '公有领域 · 按画家、流派、题材、构图分类'
            : '已有 ${st.present} / ${st.total} 幅 · 原图 ${st.withOriginal} 幅';
        return _Rows(children: [
          _Row(
            title: '名画 500 幅',
            note: note,
            trailing: Wrap(spacing: 8, children: [
              DayButton(
                label: st != null && st.present == st.total ? '检查更新' : '下载 · 约 950 MB',
                onPressed: busy ? null : () => _download('standard'),
              ),
              DayButton(
                label: '高清原图 · 约 2 GB',
                glass: true,
                onPressed: busy || (st != null && st.withOriginal == st.total) ? null : () => _download('hd'),
              ),
            ]),
            below: job == null ? null : ListenableBuilder(listenable: job, builder: (context, _) => _PackJobView(job: job)),
          ),
          _Row(
            title: '从文件安装',
            note: '离线安装已下载的 .tar 作品包',
            trailing: DayButton(label: '选择作品包…', quiet: true, onPressed: busy ? null : _fromFile),
          ),
          const _Row(title: '分类来源', note: '流派题材取自维基数据 · 构图为编辑草稿'),
        ]);
      },
    );
  }
}

class _PackJobView extends StatelessWidget {
  const _PackJobView({required this.job});
  final PackJob job;

  @override
  Widget build(BuildContext context) {
    final c = DayArtColors.of(context);
    final small = TextStyle(fontSize: 13, height: 20 / 13, color: c.t2);
    if (!job.busy) {
      return Text(job.message ?? '', style: small.copyWith(color: job.phase == PackPhase.failed ? c.accentInk : c.t1));
    }
    final label = switch (job.phase) {
      PackPhase.downloading => '下载中  ${formatBytes(job.done)} / ${formatBytes(job.total)}',
      PackPhase.verifying => '正在校验下载…',
      PackPhase.extracting => '解包并校验  ${job.done} / ${job.total}',
      PackPhase.installing => '加入画廊  ${job.done} / ${job.total}',
      _ => job.message ?? '准备中…',
    };
    final value = job.total > 0 && job.phase != PackPhase.verifying ? job.done / job.total : null;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ClipPath(
        clipper: ShapeBorderClipper(shape: DayArtShapes.control()),
        child: LinearProgressIndicator(value: value, minHeight: 4, color: c.accent, backgroundColor: c.s2),
      ),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: DayArtType.monoStyle(12, c.t3))),
        DayButton(label: job.cancelling ? '正在取消…' : '取消', quiet: true, onPressed: job.cancelling ? null : job.cancel),
      ]),
    ]);
  }
}

// ---- Settings ------------------------------------------------------------

/// Cards the menu commands scroll to: ⌘, → 每日一画, ⇧⌘I → 导入作品.
enum SettingsAnchor { intro, import }

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.onReplayIntro, this.onPreviewLaunch});
  final VoidCallback onReplayIntro;
  final VoidCallback? onPreviewLaunch;

  /// A menu command asks the page to scroll to a card, which may happen
  /// before the page exists.
  static final _revealRequest = ValueNotifier(0);
  static SettingsAnchor? _revealPending;
  static void reveal(SettingsAnchor anchor) {
    _revealPending = anchor;
    _revealRequest.value++;
  }

  /// The centred content column (tests measure its margins).
  static const columnKey = ValueKey('settings-column');

  /// Opens settings scrolled to [anchor] (文件 › 导入作品…, gallery placeholder).
  static void open(AppState s, SettingsAnchor anchor) {
    s.go(Section.settings);
    reveal(anchor);
  }

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> with _ImportJobs {
  int? _bytes;
  final _anchors = {for (final a in SettingsAnchor.values) a: GlobalKey()};

  @override
  void initState() {
    super.initState();
    _measure();
    SettingsPage._revealRequest.addListener(_reveal);
    _reveal();
  }

  @override
  void dispose() {
    SettingsPage._revealRequest.removeListener(_reveal);
    super.dispose();
  }

  void _reveal() {
    if (SettingsPage._revealPending == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final anchor = SettingsPage._revealPending;
      final ctx = anchor == null ? null : _anchors[anchor]!.currentContext;
      if (ctx == null || !mounted) return;
      SettingsPage._revealPending = null;
      Scrollable.ensureVisible(ctx,
          alignment: 0.1, duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic);
    });
    // The page may already be up and idle: make sure a frame runs the callback.
    WidgetsBinding.instance.scheduleFrame();
  }

  Future<void> _measure() async {
    final path = AppScope.read(context).dataDir;
    if (path.isEmpty) return;
    var total = 0;
    await for (final e in Directory(path).list(recursive: true, followLinks: false)) {
      if (e is File) total += await e.length();
    }
    if (mounted) setState(() => _bytes = total);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = DayArtColors.of(context);
    final imports = s.artworks.where((a) => a.isUserImport).length;
    final packed = s.artworks.where((a) => a.sourceKind == SourceKind.officialPack).length;
    final job = this.job;

    return _PageFrame(title: '设置', children: [
      _Group(
        first: true,
        title: '外观',
        child: const _Rows(padding: EdgeInsets.all(20), children: [_AppearancePicker()]),
      ),
      _Group(
        key: _anchors[SettingsAnchor.intro],
        title: '每日一画',
        child: _Rows(children: [
          _Row(
            title: '开场',
            note: introModeNote(s.introMode),
            trailing: DaySegmented<IntroMode>(
              segments: const [
                (IntroMode.firstLaunch, '首次启动'),
                (IntroMode.everyLaunch, '每次启动'),
                (IntroMode.off, '关闭'),
              ],
              selected: s.introMode,
              onChanged: (m) => s.introMode = m,
            ),
          ),
          _Row(
            title: '启动动画',
            note: '没有开场时播放',
            trailing: DaySwitch(
              value: s.launchAnimationEnabled,
              onChanged: (v) => s.launchAnimationEnabled = v,
            ),
          ),
          const _RotationRow(),
          _Row(
            title: '预览',
            trailing: Wrap(spacing: 8, children: [
              DayButton(label: '重播开场', glass: true, onPressed: widget.onReplayIntro),
              DayButton(label: '启动动画', glass: true, onPressed: widget.onPreviewLaunch),
            ]),
          ),
        ]),
      ),
      _Group(
        key: _anchors[SettingsAnchor.import],
        title: '导入与导出',
        child: _Rows(children: [
          _Row(
            title: '导入作品',
            note: '复制进画廊 · 离线可看',
            trailing: Wrap(spacing: 8, children: [
              DayButton(label: '选择文件夹…', onPressed: importBusy ? null : pickFolder),
              DayButton(label: '选择图片…', glass: true, onPressed: importBusy ? null : pickFiles),
            ]),
            below: job == null ? null : ListenableBuilder(listenable: job, builder: (context, _) => _JobView(job: job)),
          ),
          const _Row(title: '从照片导入', trailing: _Soon()),
          const _Row(title: '备份', note: '收藏、笔记与历史', trailing: _Soon()),
        ]),
      ),
      const _Group(title: '作品包', child: _PackCard()),
      _Group(
        title: '存储',
        child: _Rows(children: [
          _Row(
            title: '本机内容',
            note: '内置 ${s.artworks.length - imports - packed} 幅'
                '${packed > 0 ? ' · 名画 $packed 幅' : ''} · 导入 $imports 幅',
            trailing: Text(_bytes == null ? '计算中…' : formatBytes(_bytes!), style: DayArtType.monoStyle(12, c.t2)),
          ),
          _Row(
            title: '数据目录',
            noteWidget: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: SelectableText(abbreviateHome(s.dataDir), style: DayArtType.monoStyle(11, c.t3)),
            ),
          ),
          const _Row(title: 'AI 整理', note: '自备服务 · 起草题名与介绍', trailing: _Soon()),
        ]),
      ),
    ]);
  }
}

/// Note under 开场 (§6.1).
String introModeNote(IntroMode m) => switch (m) {
      IntroMode.firstLaunch => '每幅新画播放一次',
      IntroMode.everyLaunch => '每次打开都播放',
      IntroMode.off => '不播放开场',
    };

/// Rotation frequency (intro plan §3.1; settings plan §6.2): presets short
/// to long, then 自定义 (hours ∈ {1, 2, 3, 4, 6, 8, 12} or 1–30 days).
class _RotationRow extends StatefulWidget {
  const _RotationRow();

  @override
  State<_RotationRow> createState() => _RotationRowState();
}

class _RotationRowState extends State<_RotationRow> {
  bool _customOpen = false;

  static int _step(RotationSetting r, int dir) {
    if (r.unit == RotationUnit.day) return (r.value + dir).clamp(1, RotationSetting.maxDays);
    const v = RotationSetting.hourValues;
    return v[(v.indexOf(r.value) + dir).clamp(0, v.length - 1)];
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final r = s.rotation;
    final preset = rotationPresets.where((p) => p.matches(r)).firstOrNull;
    final showCustom = _customOpen || preset == null;

    void set(RotationUnit unit, int value) => s.setRotation(unit, value);

    return _Row(
      title: '换画频率',
      note: rotationNote(s),
      trailing: DayPopUpButton(
        label: rotationLabel(r),
        items: rotationMenu(r),
        onSelected: (id) {
          if (id == customId) {
            setState(() => _customOpen = true);
            return;
          }
          final p = rotationPresets.firstWhere((p) => presetId(p) == id);
          setState(() => _customOpen = false);
          set(p.unit, p.value);
        },
      ),
      below: !showCustom
          ? null
          : Row(children: [
              DaySegmented<RotationUnit>(
                segments: const [(RotationUnit.hour, '小时'), (RotationUnit.day, '天')],
                selected: r.unit,
                onChanged: (u) => set(u, r.value),
              ),
              const SizedBox(width: 12),
              _Stepper(
                label: '每 ${r.value} ${r.unit == RotationUnit.hour ? '小时' : '天'}',
                onMinus: _step(r, -1) == r.value ? null : () => set(r.unit, _step(r, -1)),
                onPlus: _step(r, 1) == r.value ? null : () => set(r.unit, _step(r, 1)),
              ),
            ]),
    );
  }
}

const customId = 'custom';
String presetId(RotationPreset p) => '${p.unit.name}:${p.value}';

/// Button text: the preset's name, else 「每 N 小时」 / 「每 N 天」 (§6.2).
String rotationLabel(RotationSetting r) =>
    rotationPresets.where((p) => p.matches(r)).firstOrNull?.label ??
    '每 ${r.value} ${r.unit == RotationUnit.hour ? '小时' : '天'}';

/// Hour presets · day presets · 自定义…; the current one checked, 自定义…
/// when no preset matches.
List<MenuEntry> rotationMenu(RotationSetting r) {
  final preset = rotationPresets.where((p) => p.matches(r)).firstOrNull;
  MenuEntry item(RotationPreset p) => MenuEntry(presetId(p), p.label, checked: p == preset);
  return [
    for (final p in rotationPresets.where((p) => p.unit == RotationUnit.hour)) item(p),
    const MenuEntry.separator(),
    for (final p in rotationPresets.where((p) => p.unit == RotationUnit.day)) item(p),
    const MenuEntry.separator(),
    MenuEntry(customId, '自定义…', checked: preset == null),
  ];
}

/// 「下一幅 18:00」 (§6.1; the 「当前这幅…起」 part is gone).
String rotationNote(AppState s) {
  final next = s.nextSlotStart;
  final hourly = s.rotation.unit == RotationUnit.hour;
  final when = hourly
      ? (Rotation.dateOf(next) == s.today ? formatClock(next) : formatSlotTime(next))
      : formatDayLabel(next);
  return '下一幅 $when';
}

/// − value + in one s2 capsule.
class _Stepper extends StatelessWidget {
  const _Stepper({required this.label, required this.onMinus, required this.onPlus});
  final String label;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;

  @override
  Widget build(BuildContext context) {
    final c = DayArtColors.of(context);
    Widget button(DIcon icon, VoidCallback? onTap, String tip) => Tooltip(
          message: tip,
          child: MouseRegion(
            cursor: onTap == null ? SystemMouseCursors.basic : SystemMouseCursors.click,
            child: GestureDetector(
              onTap: onTap,
              child: SizedBox(
                width: DayArtShapes.controlHeight,
                height: DayArtShapes.controlHeight,
                child: Center(
                    child: DayIcon(icon, size: 14, color: onTap == null ? c.t3.withValues(alpha: 0.4) : c.t1)),
              ),
            ),
          ),
        );
    return Container(
      height: DayArtShapes.controlHeight,
      decoration: ShapeDecoration(color: c.s2, shape: DayArtShapes.control()),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        button(DIcon.minus, onMinus, '减少'),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 64),
          child: Text(label, textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: c.t1)),
        ),
        button(DIcon.plus, onPlus, '增加'),
      ]),
    );
  }
}

/// 外观 (settings plan §4.4): base palettes as labelled chips, then the
/// artist themes as painting crops with a wall : sidebar : accent bar.
/// Selecting either applies at once and saves `palette`.
class _AppearancePicker extends StatelessWidget {
  const _AppearancePicker();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = DayArtColors.of(context);
    final groups = {
      for (final g in PaletteGroup.values) g: [for (final p in DayArtPalette.values) if (p.group == g) p],
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final p in groups[PaletteGroup.base]!)
          _PaletteChip(palette: p, selected: s.palette == p, onTap: () => s.palette = p),
      ]),
      Padding(padding: const EdgeInsets.symmetric(vertical: 16), child: Divider(height: 1, color: c.line)),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final (i, p) in groups[PaletteGroup.artist]!.indexed) ...[
          if (i > 0) const SizedBox(width: 12),
          Expanded(child: _ArtistTile(palette: p, selected: s.palette == p, onTap: () => s.palette = p)),
        ],
      ]),
    ]);
  }
}

class _PaletteChip extends StatelessWidget {
  const _PaletteChip({required this.palette, required this.selected, required this.onTap});
  final DayArtPalette palette;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = DayArtColors.of(context);
    final p = DayArtColors.forPalette(palette);
    return Semantics(
      button: true,
      selected: selected,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            height: DayArtShapes.controlHeight,
            padding: const EdgeInsets.fromLTRB(8, 0, 12, 0),
            decoration: ShapeDecoration(
              shape: DayArtShapes.control(
                  side: selected ? BorderSide(color: c.accent, width: 2) : BorderSide(color: c.line)),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 16,
                height: 16,
                decoration: ShapeDecoration(
                  color: p.bg,
                  shape: const CircleBorder(side: BorderSide(color: Color(0x59808080))),
                ),
              ),
              const SizedBox(width: 8),
              Text(palette.label, style: TextStyle(fontSize: 13, color: selected ? c.t1 : c.t2)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _ArtistTile extends StatelessWidget {
  const _ArtistTile({required this.palette, required this.selected, required this.onTap});
  final DayArtPalette palette;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = DayArtColors.of(context);
    final p = DayArtColors.forPalette(palette);
    final art = artistThemes[palette]!;
    return Semantics(
      button: true,
      selected: selected,
      label: '${art.name} · ${art.artist}《${art.work}》',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              height: 84,
              // Ring over the crop: 2 pt accent when selected, else a hairline.
              foregroundDecoration: ShapeDecoration(
                shape: DayArtShapes.inset(
                    side: selected ? BorderSide(color: c.accent, width: 2) : BorderSide(color: c.line)),
              ),
              child: ClipPath(
                clipper: ShapeBorderClipper(shape: DayArtShapes.inset()),
                child: Image.asset(art.image, fit: BoxFit.cover, filterQuality: FilterQuality.medium),
              ),
            ),
            const SizedBox(height: 8),
            ClipPath(
              clipper: const ShapeBorderClipper(shape: DayArtShapes.bar),
              child: SizedBox(
                height: 6,
                child: Row(children: [
                  Expanded(flex: 2, child: ColoredBox(color: p.bg)),
                  Expanded(child: ColoredBox(color: p.side)),
                  Expanded(child: ColoredBox(color: p.accent)),
                ]),
              ),
            ),
            const SizedBox(height: 6),
            Text(art.name, style: TextStyle(fontSize: 13, height: 20 / 13, fontWeight: FontWeight.w500, color: c.t1)),
            Text(art.artist, style: TextStyle(fontSize: 12, height: 16 / 12, color: c.t3)),
          ]),
        ),
      ),
    );
  }
}
