# Giornata 应用图标 · 8 套

2026-11-19。名字：意大利语 **Giornata**，湿壁画里画家一天画完的那一块灰泥，对应「一天一幅」。中文名待定（「画历」在 App Store 已有同名艺术日历 App）。简报见 [BRIEF.md](BRIEF.md)，总览见 [overview.png](overview.png)。

2026-11-19 负责人选定 **L1**，已装进 App：`day_art/macos/Runner/AppIcon.icon`（macOS 26 起用，浅色 / 深色 / 着色），`AppIcon.appiconset` 换成 L1 浅色 PNG 给旧系统。

| 套 | 做法 | 一句话 | 主色 |
| --- | --- | --- | --- |
| [L1 日出一块](L1-giornate/) | logo-design-skill | 灰泥接缝拼成墙，今天那一块是坐在接缝上的半个日 | 亚麻灰泥 + 朱砂 |
| [L2 两天的 G](L2-seamed-g/) | logo-design-skill | 拱形 G 被一道灰泥接缝分成两块，右边是今天画的 | 墨 + 朱砂 |
| [H1 书衣](H1-book-jacket/) | huashu-design（民国书衣） | 双线框里一张空白题签，盖一方刻着「日」的白文印，下面墨山水纹 | 土黄纸 + 墨 + 朱红 |
| [H2 卡纸](H2-passe-partout/) | huashu-design（玻璃分层） | 两层下宽上窄的装裱卡纸，中间一小幅青绿色域 | 卡纸白 + 青绿 + 赭金 |
| [F1 夜展](F1-night-gallery/) | 自由发挥 | 夜里一束射灯落在一幅金框小画上，画里是缩小的《印象·日出》 | 夜展蓝黑 + 金箔 |
| [F2 日晷](F2-meridiana/) | 自由发挥 | 意大利老墙上画的湿壁画日晷，影子落在一点钟那条线上 | 赭黄墙 + 褐 + 朱砂 |
| [F3 一笔](F3-impasto/) | 自由发挥 | 亚麻画布上一道厚涂朱砂油彩，尾部干笔分叉 | 亚麻 + 朱砂 |
| [F4 展签](F4-placard/) | 自由发挥 | App 自己的布局：一幅深色画（只有一颗珍珠）旁边一张展签 | 石灰墙 + 墨 + 朱砂点 |

## 每套里有什么

- `Giornata.icon`：macOS 26 的 Icon Composer 文件，含液态玻璃分层、深色和着色外观。可以直接用 Xcode 自带的 Icon Composer 打开。
- `preview/`：用 `ictool` 渲染的 1024 预览，包括 light、dark、tinted-light、tinted-dark、clear-light、clear-dark；`strip.png` 是并排对照。
- `AppIcon.appiconset/`：给 macOS 26 以前系统用的 16–1024 全套 PNG（图标主体按 Apple 模板放在 824 的区域里）。
- `flat.svg`：浅色外观的平面合成，用来跑 logo-design 的检查。
- `src/`：`make.py` 生成各图层 SVG，`spec.json` 写分组、玻璃参数、深色和着色的单独设色。

## 测试

- logo-design 的 `svg_audit.py` 和 `preview_sheet.py`（[process/tests/preview.png](process/tests/preview.png)）：8 套在 32 px 下都能互相分清。F2 原本有 16.5° / 33° 这样「差一点没对齐」的角度，已改成 15° 一格。其余警告都是有意为之：F1 的光锥渐变、F3 的画布纹理、出血到画布外的图层。
- 「单色 / 反白」两项对满版 App 图标不适用（整块方圆形会变成一个色块），改用 macOS 的着色和透明外观检查，8 套在这两种外观里主体都看得见。
- 没做的：huashu-design 的外观账本和参考板截图需要 Python 版 playwright，本机没装，跳过了；没有在真实 Dock 里装上看过。

## 过程文件

- `process/logo-design/`：概念清单、四轮黑白稿、概念对照图 `concepts.png`。
- `process/huashu-design/`：六张方向卡 `directions.md`、缩略图 `thumbs.png`、选择记录、打磨记录。
- `process/*.png`：各套逐轮修改的对照图。

## 重新生成

脚本在 `tools/`。需要一个装了 `shapely` 和 `pillow` 的 Python 环境 `tools/venv`，以及 `npm install --prefix tools/icm icon-composer-mcp@1.1.1`（`build_icon.py` 按这两个相对路径找；本机原环境在会话临时目录里，没有一起复制过来）。

```bash
cd design-refs/icons/L1-giornate/src && ../../tools/venv/bin/python make.py ../../tools && ../../tools/venv/bin/python ../../tools/build_icon.py ..
```

用到的外部项目：[logo-design-skill](https://github.com/kaankiziltug/logo-design-skill)（MIT）、[huashu-design](https://github.com/alchaincyf/huashu-design)（MIT）、[icon-composer-mcp](https://github.com/ethbak/icon-composer-mcp)（MIT），渲染用 Xcode 27.2 自带的 Icon Composer `ictool`。
