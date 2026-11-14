// 设置 (settings plan §3): appearance, 每日一画, import, storage, AI.

import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../data/import_service.dart';
import '../data/models.dart';
import '../data/rotation.dart';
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

class _Panel extends StatelessWidget {
  const _Panel({super.key, required this.title, this.tag, required this.children});
  final String title;
  final String? tag;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: DayCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SectionHeading(title, tag: tag),
            ...children,
          ]),
        ),
      );
}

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
        DayButton(label: '在画库中查看', icon: DIcon.grid, onPressed: () => s.go(Section.gallery)),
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
    final body = TextStyle(fontSize: 13, height: 20 / 13, color: c.t2);
    final imports = s.artworks.where((a) => a.isUserImport).length;
    final job = this.job;

    return _PageFrame(title: '设置', children: [
      _Panel(title: '外观', children: [
        Wrap(spacing: 12, runSpacing: 12, children: [
          for (final p in DayArtPalette.values) _PaletteSwatch(palette: p, selected: s.palette == p, onTap: () => s.palette = p),
        ]),
      ]),
      _Panel(key: _anchors[SettingsAnchor.intro], title: '开场与每日一画', children: [
        _IntroSettings(onReplayIntro: widget.onReplayIntro, onPreviewLaunch: widget.onPreviewLaunch),
        const SizedBox(height: 20),
        Divider(height: 1, color: c.line),
        const SizedBox(height: 20),
        const _RotationSettings(),
      ]),
      _Panel(key: _anchors[SettingsAnchor.import], title: '导入作品', tag: '复制进 App 管理', children: [
        Text('导入时会复制原图并生成缩略图与阅读图。之后移动或删除原文件不影响画库，离线也能看。', style: body),
        const SizedBox(height: 16),
        Wrap(spacing: 8, runSpacing: 8, children: [
          DayButton(label: '选择文件夹…', icon: DIcon.folder, onPressed: importBusy ? null : pickFolder),
          DayButton(label: '选择图片文件…', icon: DIcon.image, quiet: true, onPressed: importBusy ? null : pickFiles),
          const DayButton(label: '从照片导入', quiet: true, tooltip: '即将提供：系统照片选择器（PHPicker）'),
        ]),
        if (job != null) ...[
          const SizedBox(height: 20),
          ListenableBuilder(listenable: job, builder: (context, _) => _JobView(job: job)),
        ],
      ]),
      _Panel(title: '备份', tag: '即将提供', children: [
        Text('收藏、笔记与历史的 JSON 导出与导入（指南 §5.1、阶段 C）。', style: TextStyle(fontSize: 13, color: c.t3)),
      ]),
      _Panel(title: '本机内容', children: [
        Text('内置样本 ${s.artworks.length - imports} 幅 · 导入作品 $imports 幅', style: body),
        const SizedBox(height: 4),
        Text('数据目录占用 ${_bytes == null ? '计算中…' : formatBytes(_bytes!)}', style: body),
        const SizedBox(height: 4),
        SelectableText(s.dataDir, style: DayArtType.monoStyle(11, c.t3)),
      ]),
      _Panel(title: '官方样本库', tag: '即将提供', children: [
        Text('从官方清单下载更多作品（缩略图与阅读图）。下载可断点续传、逐个文件校验，失败时保留旧内容。', style: body),
        const SizedBox(height: 12),
        const DayButton(label: '下载官方样本库', quiet: true, icon: DIcon.exp),
      ]),
      _Panel(title: '用 AI 整理', tag: '即将提供', children: [
        Text('使用你自己的 AI 服务（OpenAI 兼容 / Anthropic / 自定义）为导入的作品起草题名与介绍。'
            '密钥只存系统钥匙串；每次发送图片前都会确认；结果标为「AI 草稿」，确认后才生效。', style: body),
        const SizedBox(height: 12),
        const DayButton(label: '配置 AI 服务', quiet: true, icon: DIcon.sparkle),
      ]),
    ]);
  }
}

/// Intro mode, launch animation (intro plan §2.1).
class _IntroSettings extends StatelessWidget {
  const _IntroSettings({required this.onReplayIntro, required this.onPreviewLaunch});
  final VoidCallback onReplayIntro;
  final VoidCallback? onPreviewLaunch;

  static String describe(IntroMode m) => switch (m) {
        IntroMode.firstLaunch => '每换一幅新画，第一次打开时播放',
        IntroMode.everyLaunch => '每次打开 Day Art 都播放',
        IntroMode.off => '不播放开场',
      };

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = DayArtColors.of(context);
    final label = TextStyle(fontSize: 13, height: 20 / 13, color: c.t1);
    final hint = TextStyle(fontSize: 12, height: 16 / 12, color: c.t3);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text('开场', style: label)),
        DaySegmented<IntroMode>(
          segments: const [
            (IntroMode.firstLaunch, '首次启动'),
            (IntroMode.everyLaunch, '每次启动'),
            (IntroMode.off, '关闭'),
          ],
          selected: s.introMode,
          onChanged: (m) => s.introMode = m,
        ),
      ]),
      const SizedBox(height: 4),
      Text(describe(s.introMode), style: hint),
      const SizedBox(height: 16),
      Row(children: [
        Expanded(child: Text('没有开场时播放启动动画', style: label)),
        Switch.adaptive(
          value: s.launchAnimationEnabled,
          activeTrackColor: c.accent,
          onChanged: (v) => s.launchAnimationEnabled = v,
        ),
      ]),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, children: [
        DayButton(label: '重播开场', quiet: true, icon: DIcon.sun, onPressed: onReplayIntro),
        DayButton(label: '预览启动动画', quiet: true, icon: DIcon.sparkle, onPressed: onPreviewLaunch),
      ]),
    ]);
  }
}

/// Rotation frequency (intro plan §3.1): presets short to long, then 自定义
/// (hours ∈ {1, 2, 3, 4, 6, 8, 12} or 1–30 days).
class _RotationSettings extends StatefulWidget {
  const _RotationSettings();

  @override
  State<_RotationSettings> createState() => _RotationSettingsState();
}

class _RotationSettingsState extends State<_RotationSettings> {
  bool _customOpen = false;

  static int _step(RotationSetting r, int dir) {
    if (r.unit == RotationUnit.day) return (r.value + dir).clamp(1, RotationSetting.maxDays);
    const v = RotationSetting.hourValues;
    return v[(v.indexOf(r.value) + dir).clamp(0, v.length - 1)];
  }

  /// 「当前这幅 11月13日 15:00 起 · 下一幅 18:00」 (§3.1).
  static String describe(AppState s) {
    final r = s.rotation;
    final since = s.currentRunStart;
    final next = s.nextSlotStart;
    final hourly = r.unit == RotationUnit.hour;
    final parts = <String>[
      if (hourly) '一天 ${24 ~/ r.value} 幅',
      if (since != null) '当前这幅 ${hourly ? formatSlotTime(since) : '${since.month}月${since.day}日'} 起',
      '下一幅 ${hourly ? (Rotation.dateOf(next) == s.today ? formatClock(next) : formatSlotTime(next)) : formatDayLabel(next)}',
    ];
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = DayArtColors.of(context);
    final r = s.rotation;
    final preset = rotationPresets.where((p) => p.matches(r)).firstOrNull;
    final showCustom = _customOpen || preset == null;
    final label = TextStyle(fontSize: 13, height: 20 / 13, color: c.t1);

    void set(RotationUnit unit, int value) => s.setRotation(unit, value);

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('换画频率', style: label),
      const SizedBox(height: 8),
      Wrap(spacing: 4, runSpacing: 4, children: [
        for (final p in rotationPresets)
          DayChip(
            label: p.label,
            selected: p == preset,
            onTap: () {
              setState(() => _customOpen = false);
              set(p.unit, p.value);
            },
          ),
        DayChip(label: '自定义', selected: preset == null, onTap: () => setState(() => _customOpen = true)),
      ]),
      if (showCustom) ...[
        const SizedBox(height: 12),
        Row(children: [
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
      ],
      const SizedBox(height: 8),
      Text(describe(s), style: TextStyle(fontSize: 12, height: 16 / 12, color: c.t3)),
    ]);
  }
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

class _PaletteSwatch extends StatelessWidget {
  const _PaletteSwatch({required this.palette, required this.selected, required this.onTap});
  final DayArtPalette palette;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = DayArtColors.of(context);
    final p = DayArtColors.forPalette(palette);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 144,
          padding: const EdgeInsets.all(12),
          decoration: ShapeDecoration(
            color: p.bg,
            shape: DayArtShapes.container(side: BorderSide(color: selected ? c.accent : c.line, width: selected ? 2 : 1)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              for (final col in [p.t1, p.accent])
                Container(
                  width: 16,
                  height: 16,
                  margin: const EdgeInsets.only(right: 4),
                  decoration: ShapeDecoration(color: col, shape: const CircleBorder()),
                ),
            ]),
            const SizedBox(height: 12),
            Text(palette.label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: p.t1)),
            Text(palette.description, style: TextStyle(fontSize: 12, color: p.t3)),
          ]),
        ),
      ),
    );
  }
}
