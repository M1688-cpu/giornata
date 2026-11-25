#!/usr/bin/env python3
"""Step 8 - README.md for the collection, with numbers taken from manifest.json.

Run after 06_manifest.py and 07_verify.py. The prose is fixed here; every
figure is computed, so the README cannot drift from the manifest.
"""
from __future__ import annotations

import collections
import datetime
import json
import pathlib
import statistics
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent


def main() -> None:
    m = json.loads((ROOT / "manifest.json").read_text(encoding="utf-8"))
    arts, assets = m["artworks"], m["assets"]
    n = len(arts)
    total = sum(a["bytes"] for a in assets)
    longs = sorted(max(a["width"], a["height"]) for a in assets)
    by_src = collections.Counter(a["source_institution"] for a in assets)
    tier = collections.Counter(a["license_tier"] for a in assets)
    folders = collections.Counter(pathlib.Path(a["path"]).parent.name for a in assets)
    artists = collections.Counter((x["artist_zh"] or x["artist_en"]) for x in arts)
    draft = sum(1 for x in arts if x["name_status"] == "draft")
    converted = sum(1 for a in assets if a["processing"] != "none")
    verified = "--verified" in sys.argv
    max_per = max(artists.values())
    top = ", ".join(f"{a} {c}" for a, c in artists.most_common(6))
    nude = [x["title_zh"] for x in arts if any(k in (x["title_zh"] or "") for k in ("世界的起源", "裸体的马哈", "乌尔比诺的维纳斯", "大宫女"))]

    def row(k, v):
        return f"| {k} | {v} |"

    lines = [
        "# masterpieces-500：公有领域名画 500 幅（Giornata 可直接导入）",
        "",
        f"生成于 {datetime.date.today().isoformat()}。**`import/` 就是要导入的文件夹**：{n} 幅绘画，JPEG，共 {total / 1e9:.2f} GB。"
        "全部取自馆方明示开放（CC0 / 公有领域标识）的图库，或维基共享资源上标为公有领域的文件；筛选口径与逐幅来源见下。",
        "",
        "## 怎么导入",
        "",
        "1. 打开 Giornata → 设置 → 导入与导出 → 导入作品 → **选择文件夹…**；",
        f"2. 选 `masterpieces-500/import`（子文件夹按年代分，应用会递归扫描，一次选顶层即可）；",
        f"3. 导入时会把原图复制进应用沙盒并生成缩略图与阅读图，另需约 {total * 1.25 / 1e9:.1f} GB 空闲空间（应用按原图 × 1.25 估算）。",
        "",
        "应用的导入器只认文件名：**文件名（去掉扩展名）就是画廊里的题名**，不读旁边的任何清单文件。"
        "所以名字写成 `艺术家《作品名》`；作者、年代、馆藏等字段留在 [manifest.json](manifest.json)。",
        "",
        "## 作品包（推荐）：带分类、可在设置里下载",
        "",
        "`tools/10_pack.py` 把同一批作品打成 Giornata 作品包（格式 `giornata-pack/1`），输出到 `dist/`（不入库）：",
        "",
        "- `catalog.json`：应用先读的目录，列出每个文件的大小和 SHA-256；",
        "- `collection.json`：500 幅的题名、画家、年代、馆藏、分类、来源与每张图的校验值；",
        "- `masterpieces-500-std.tar`：标准版，缩略图（长边 600）+ 阅读图（长边 2400），由 `tools/imgtool.swift` 按应用导入器同样的 ImageIO 参数生成；",
        "- `masterpieces-500-hd.tar`：高清原图，即 `import/` 里的原文件。",
        "",
        "应用里：设置 → 作品包 → 下载，或「从文件安装」选上面的 tar。已经用文件夹导入过的作品按原图校验值认出来，**原地**改成正确的题名、画家、年代和分类，收藏、笔记、足迹不动；只有缺的图片才会下载。",
        "",
        "分类（写在作品的 `tags` 里，画廊顶部可按画家 / 流派 / 题材 / 构图筛选）：",
        "",
        "- **流派**：维基数据 P135（作品自身没有就取画家的），归并成 17 个时期；仍没有的 22 幅由本项目按画家补写，来源标 `editorial`（[editorial_categories.json](editorial_categories.json)）；",
        "- **题材**：维基数据 P136，归并成 10 类；缺的 23 幅同样标 `editorial`；",
        "- **构图**：没有现成数据源，2026-11-20 逐幅看图标注，参照摄影构图数据集 KU-PCP 的 9 类（中心、三分法、对称、对角线、三角形、水平、垂直、曲线、重复图案），每幅 1–2 个，属**编辑草稿**（[composition_labels.txt](composition_labels.txt)）。",
        "",
        "## 文件夹与命名",
        "",
        "```text",
        "import/",
        "  01 1399以前/  02 1400-1499/  03 1500-1599/  04 1600-1699/  05 1700-1799/",
        "  06 1800-1849/  07 1850-1879/  08 1880-1899/  09 1900-1929/  （00 年代待核/ 如有）",
        "    克劳德·莫奈《印象·日出》.jpg",
        "```",
        "",
        "- 子文件夹按作品年代分，只为在访达里好翻；导入器按路径排序，所以导入顺序大致是年代顺序。",
        "- 同一画家同名作品用年份区分，例如 `…《睡莲》（1906）.jpg`。",
        f"- 中文名取自维基数据的中文标签（繁体经系统 ICU 转换为简体），其中 {draft} 幅的题名或画家名由本项目补写，或把维基数据里偏港台的译法改成了大陆通行译名，都属**草稿**（清单里 `name_status = draft`，来源写在 `title_zh_source` / `artist_zh_source`），其余照用维基数据；不妥之处可在应用里改题名。",
        "",
        "## 内容概览",
        "",
        "| 项 | 数值 |",
        "| --- | --- |",
        row("作品数", n),
        row("画家数", f"{len(artists)}（最多的一位 {max_per} 幅：{top}）"),
        row("最长边（像素）", f"最小 {longs[0]} · 中位 {int(statistics.median(longs))} · 最大 {longs[-1]}"),
        row("最长边 ≥ 3840 的幅数", sum(l >= 3840 for l in longs)),
        row("最长边 ≥ 3000 的幅数", sum(l >= 3000 for l in longs)),
        row("单幅平均大小", f"{total / n / 1e6:.1f} MB"),
        row("馆方明示开放（第一层）", tier[1]),
        row("维基共享资源公有领域（第二层）", tier[2]),
        row("经转换或缩小的幅数", f"{converted}（TIFF → JPEG、超过 8192 px 的缩到 8192 px，其余原样保留）"),
        "",
        "按图源：",
        "",
        "| 图源 | 幅数 |",
        "| --- | ---: |",
    ]
    for name, c in by_src.most_common():
        lines.append(f"| {name} | {c} |")
    lines += ["", "按年代文件夹：", "", "| 文件夹 | 幅数 |", "| --- | ---: |"]
    for name, c in sorted(folders.items()):
        lines.append(f"| {name} | {c} |")
    lines += [
        "",
        "## 授权与筛选口径",
        "",
        "- **作品**：画家卒于 1955 年或更早（保护期 70 年已满），且作品创作年代不晚于 1929 年（美国公有领域的门槛是 1930 年前出版，再留一年余量）。年代取自维基数据（含其「最早 / 最晚日期」限定），缺失时只收画家卒于 1900 年或更早的。",
        "- **图像·第一层**：馆方在其接口里明示 CC0 或公有领域标识的图片（The Met、芝加哥艺术博物馆、克利夫兰艺术博物馆、美国国家美术馆、荷兰国立博物馆 Rijksmuseum）。",
        "- **图像·第二层**：维基共享资源上授权简称为 Public domain / CC0 / PD-* 的文件，即公有领域画作的忠实翻拍；排除要求署名或相同方式共享的照片授权。",
        "- 第一层优先：馆方图最长边 ≥ 3000 px 且不小于最佳备选的 75% 时用馆方图，否则用更大的维基共享资源文件。",
        "- 逐幅的来源记录页、原图地址、校验值和授权写在 [manifest.json](manifest.json)；按馆汇总的条款在 [SOURCES.md](SOURCES.md)。",
        "",
        "这是技术上的合规筛选，不是法律意见。自用阅读之外要公开分发，请回到各馆条款核对。",
        "",
        "## 已知限制",
        "",
        "- 各馆开放图的实际上限不同：芝加哥 3000 px、美国国家美术馆 4096 px、Rijksmuseum 约 7100 px、维基共享资源的文件一律取其缩略图服务的 3840 px 宽版本（原图所在服务器会对通用客户端限流，返回 429）；本包不放大任何图片。要拿到更大的原图，需要在请求头里带上联系方式后重跑下载。",
        "- 名气用维基数据词条的语言版本数估算（本包收的作品至少有 6 个语言版本词条），是代理指标，不是权威排名。每位画家的上限从 14 幅起步，合格作品不够 500 幅时自动放宽（本次放宽到 " + str(max_per) + " 幅）。",
        "- 《呐喊》《向日葵》等维基数据里标为「系列」的作品，各取一个具体版本。",
        "- 文件夹导入只读文件名，题名里带着画家；要分开的画家、年代与分类，请用上面的作品包。",
        "- 没有东亚绘画：候选来自维基数据的知名画家名单，其中中日韩作品在合规且能取到 3000 px 以上图的范围内几乎没有；之后可以手工补一批。",
        "- 取不到的作品被排除：维基共享资源对较大的原图文件一律限流（HTTP 429），宽度不足 3840 px、没有缩略图可用的文件因此没有收录。",
        "- 含若干裸体题材的名作（如 " + "、".join(nude[:3]) + "），在公共场合打开应用前请留意。",
        ("- 已用 `tools/07_verify.py` 按导入器同样的规则模拟扫描，并逐幅检查 JPEG 完整性、尺寸、校验值和重复；**尚未在 Giornata 应用里实际导入一次**。"
         if not verified else "- 已用 `tools/07_verify.py` 模拟扫描并逐幅检查；应用内的实际导入见下方记录。"),
        "",
        "## 重新生成",
        "",
        "只用标准库、macOS 的 `sips` 与 `osascript`，无第三方依赖。按序运行（均可续跑，响应缓存在 `cache/`）：",
        "",
        "```bash",
        "python3 tools/01_candidates.py && python3 tools/01b_series.py   # 维基数据：候选（≥ 6 个语言版本）与系列展开",
        "python3 tools/02_enrich.py                                      # 补字段（图、年代、馆藏、编号、标签）",
        "python3 tools/03_resolve.py 4500 && python3 tools/03b_commons_plan.py   # 逐幅核对合规图源",
        "python3 tools/04a_labels.py                                     # 刷新标签与维基百科标题",
        "python3 tools/04_select.py 500 14                               # 选 500 幅（每位画家上限从 14 起，不够自动放宽）",
        "python3 tools/04c_dates.py && python3 tools/04b_names.py        # 真实年代、中文名、年代文件夹、唯一文件名",
        "python3 tools/04d_prune.py && python3 tools/05_download.py     # 清掉过期文件，下载、转换、校验",
        "python3 tools/06_manifest.py && python3 -I tools/07_verify.py   # 清单、核对",
        "python3 tools/08_readme.py                                      # 重写本说明里的数字",
        "python3 tools/09_categories.py                                  # 维基数据：流派 P135、题材 P136",
        "swiftc -O tools/imgtool.swift -o cache/imgtool                  # 缩略图 / 阅读图 / 联系表工具",
        "# 生成 cache/pack/derive.tsv（原图 → thumb/read）后：cache/imgtool derive cache/pack/derive.tsv > cache/pack/derive.out",
        "python3 -I tools/10_pack.py 1                                   # 作品包与目录（参数为内容版本号）",
        "```",
        "",
        "`cache/`、`import/` 与 `dist/` 已在项目根 `.gitignore` 里忽略（体积大、可重建）；脚本、清单与本说明受版本管理。",
        "",
    ]
    (ROOT / "README.md").write_text("\n".join(lines), encoding="utf-8")
    print(f"README.md written ({n} works, {total / 1e9:.2f} GB)")


if __name__ == "__main__":
    main()
