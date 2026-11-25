// Right info pane: the exhibition label (展签), viewing tip, details, notes.

import 'package:material_ui/material_ui.dart';

import '../data/categories.dart';
import '../data/models.dart';
import '../theme/tokens.dart';
import 'icons.dart';
import 'widgets.dart';

class InfoPane extends StatelessWidget {
  const InfoPane({super.key, required this.artwork});
  final Artwork? artwork;

  @override
  Widget build(BuildContext context) {
    final c = DayArtColors.of(context);
    final art = artwork;
    return Container(
      decoration: BoxDecoration(
        color: c.bg,
        border: Border(left: BorderSide(color: c.line)),
      ),
      child: art == null
          ? Center(child: Text('选择一幅作品查看展签', style: TextStyle(fontSize: 13, color: c.t3)))
          : _InfoContent(art: art),
    );
  }
}

class _InfoContent extends StatelessWidget {
  const _InfoContent({required this.art});
  final Artwork art;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = DayArtColors.of(context);
    final notes = s.notesFor(art.id);

    Widget row(String k, String? v, {bool mono = false, bool faint = false}) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 64, child: Text(k, style: TextStyle(fontSize: 13, color: c.t3))),
            Expanded(
              child: Text(
                (v == null || v.isEmpty) ? '待核' : v,
                style: mono
                    ? DayArtType.monoStyle(13, c.t1)
                    : TextStyle(fontSize: 13, color: (faint || v == null || v == '待核') ? c.t3 : c.t1),
              ),
            ),
          ]),
        );

    return CustomScrollView(slivers: [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
        sliver: SliverList.list(children: [
          // The label card.
          DayCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(art.title, style: DayArtType.serifStyle(28, 32, c.t1)),
              const SizedBox(height: 4),
              Text(art.artist?.isNotEmpty == true ? art.artist! : '画家未知',
                  style: TextStyle(fontSize: 14, color: art.artist?.isNotEmpty == true ? c.t2 : c.t3)),
              Container(
                margin: const EdgeInsets.only(top: 16),
                padding: const EdgeInsets.only(top: 16),
                decoration: BoxDecoration(border: Border(top: BorderSide(color: c.line))),
                child: Column(children: [
                  row('年代', art.year, mono: true),
                  if (!art.isUserImport) row('媒材', art.medium),
                  if (!art.isUserImport) row('馆藏', art.collection),
                  for (final f in const [Facet.movement, Facet.genre, Facet.composition])
                    if (facetValues(art, f) case final v when v.isNotEmpty)
                      row(
                        f == Facet.composition ? '构图' : f.label,
                        [for (final k in v) f.nameOf(k)].join(' · ') + (f == Facet.composition ? '（草稿）' : ''),
                      ),
                  if (art.isUserImport) row('文件', art.originalFilename, faint: true),
                  row('作品 ID', art.id, mono: true),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 24),
          if (art.tip != null) ...[
            SectionHeading('观画提示', tag: art.tipStatus == 'draft' ? '草稿' : null),
            Text(art.tip!, style: DayArtType.serifStyle(17, 28, c.t1, weight: FontWeight.w400)),
            const SizedBox(height: 24),
          ] else ...[
            const SectionHeading('介绍'),
            Text('尚无介绍，可手动填写。', style: TextStyle(fontSize: 13, color: c.t3)),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              DayButton(label: '编辑资料', quiet: true, icon: DIcon.note, onPressed: () => showFactsEditor(context, art)),
              const DayButton(
                label: '用 AI 整理',
                quiet: true,
                icon: DIcon.sparkle,
                tooltip: '即将提供：在设置中配置自己的 AI 服务后可用',
              ),
            ]),
            const SizedBox(height: 24),
          ],
          if (art.details.isNotEmpty) ...[
            const SectionHeading('可以留意的细节'),
            for (final (i, d) in art.details.indexed)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(border: Border(top: BorderSide(color: c.line))),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: 24, child: Text('${i + 1}', style: DayArtType.monoStyle(13, c.accentInk))),
                  Expanded(child: Text(d, style: TextStyle(fontSize: 13, height: 20 / 13, color: c.t2))),
                ]),
              ),
            const SizedBox(height: 24),
          ],
        ]),
      ),
      SliverFillRemaining(
        hasScrollBody: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionHeading('笔记', tag: '${notes.length}'),
              for (final n in notes.take(3))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: GestureDetector(
                    onTap: () => showNoteEditor(context, art.id, existing: n),
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: DayCard(
                        recessed: true,
                        padding: const EdgeInsets.all(12),
                        child: SizedBox(
                          width: double.infinity,
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(formatTimestamp(n.updatedAt), style: DayArtType.monoStyle(12, c.t3)),
                            const SizedBox(height: 4),
                            Text(n.body, style: TextStyle(fontSize: 13, height: 20 / 13, color: c.t2)),
                          ]),
                        ),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 4),
              Wrap(spacing: 8, runSpacing: 8, children: [
                DayButton(label: '写笔记', icon: DIcon.note, onPressed: () => showNoteEditor(context, art.id)),
                DayButton(label: '来源说明', quiet: true, onPressed: () => showSourceInfo(context, art)),
              ]),
            ],
          ),
        ),
      ),
    ]);
  }
}

Future<void> showNoteEditor(BuildContext context, String artworkId, {Note? existing}) {
  final s = AppScope.read(context);
  final ctrl = TextEditingController(text: existing?.body ?? '');
  final art = s.byId(artworkId);
  return showDayDialog(
    context,
    title: existing == null ? '写笔记' : '编辑笔记',
    body: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (art != null) Text('${art.title} · ${art.id}', style: TextStyle(fontSize: 12, color: DayArtColors.of(ctx).t3)),
      const SizedBox(height: 12),
      DayTextField(controller: ctrl, multiline: true, autofocus: true, hint: '写下你看到的…'),
      const SizedBox(height: 16),
      Row(children: [
        if (existing != null)
          DayButton(
            label: '删除',
            quiet: true,
            icon: DIcon.trash,
            onPressed: () {
              s.deleteNote(existing.id);
              Navigator.of(ctx).pop();
            },
          ),
        const Spacer(),
        DayButton(label: '取消', quiet: true, onPressed: () => Navigator.of(ctx).pop()),
        const SizedBox(width: 8),
        DayButton(
          label: '保存',
          onPressed: () {
            if (ctrl.text.trim().isNotEmpty) s.saveNote(artworkId, ctrl.text, existing: existing);
            Navigator.of(ctx).pop();
          },
        ),
      ]),
    ]),
  );
}

Future<void> showSourceInfo(BuildContext context, Artwork art) {
  final c = DayArtColors.of(context);
  Widget line(String k, String? v) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 72, child: Text(k, style: TextStyle(color: c.t3))),
          Expanded(child: SelectableText(v ?? '待核', style: TextStyle(color: c.t1))),
        ]),
      );
  return showDayDialog(
    context,
    title: '来源说明',
    body: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      line('作品 ID', art.id),
      line('来源', switch (art.sourceKind) {
        SourceKind.bundledSample => '内置样本',
        SourceKind.officialPack => '官方样本库',
        SourceKind.userImport => '用户导入',
      }),
      if (art.originalFilename != null) line('原文件名', art.originalFilename),
      line('图像许可', art.read.license),
      line('像素', '${art.read.width} × ${art.read.height}'),
      if (art.sourceNote != null) ...[
        const SizedBox(height: 8),
        Text(art.sourceNote!, style: TextStyle(color: c.t2)),
      ],
      const SizedBox(height: 16),
      Align(alignment: Alignment.centerRight, child: DayButton(label: '好', onPressed: () => Navigator.of(ctx).pop())),
    ]),
  );
}

Future<void> showFactsEditor(BuildContext context, Artwork art) {
  final s = AppScope.read(context);
  final title = TextEditingController(text: art.title);
  final artist = TextEditingController(text: art.artist ?? '');
  final year = TextEditingController(text: art.year ?? '');
  return showDayDialog(
    context,
    title: '编辑资料',
    body: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      DayTextField(controller: title, hint: '题名', autofocus: true),
      const SizedBox(height: 8),
      DayTextField(controller: artist, hint: '画家'),
      const SizedBox(height: 8),
      DayTextField(controller: year, hint: '年代'),
      const SizedBox(height: 16),
      Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        DayButton(label: '取消', quiet: true, onPressed: () => Navigator.of(ctx).pop()),
        const SizedBox(width: 8),
        DayButton(
          label: '保存',
          onPressed: () {
            s.updateFacts(art.id,
                title: title.text.trim().isEmpty ? null : title.text.trim(),
                artist: artist.text.trim(),
                year: year.text.trim());
            Navigator.of(ctx).pop();
          },
        ),
      ]),
    ]),
  );
}

Future<void> showRemoveDialog(BuildContext context, Artwork art) {
  final s = AppScope.read(context);
  return showDayDialog<void>(
    context,
    title: '从画廊移除',
    body: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('移除「${art.title}」及其复制进 App 的图片、收藏与笔记。原文件不受影响。此操作无法撤销。'),
      const SizedBox(height: 16),
      Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        DayButton(label: '取消', quiet: true, onPressed: () => Navigator.of(ctx).pop()),
        const SizedBox(width: 8),
        DayButton(
          label: '移除',
          icon: DIcon.trash,
          onPressed: () {
            Navigator.of(ctx).pop();
            s.removeImported(art.id);
          },
        ),
      ]),
    ]),
  );
}
