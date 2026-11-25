# Giornata 仓库封面（S1，已留档）

> 2026-11-24 封面改用 S3（见上一级 `README.md`），这一版从 `design-refs/cover/` 原样移到这里，字体改为引用上一级的 `../fonts/`。下文的重新渲染命令改在本目录执行。

2026-11-24。用作 GitHub 仓库的 Social preview。负责人从 6 个方向里选了 S1「灰泥测绘」（canvas-design skill 出的稿），又按负责人的意见改成了浅色版。其余 5 个方向没有收进项目。

| 文件 | 用途 |
| --- | --- |
| `giornata-social-preview.png` | 1280 × 640，791 KB。在仓库 Settings → General → Social preview 上传（GitHub 上限 1 MB） |
| `giornata-social-preview@2x.png` | 2560 × 1280，给 README 头图或其他需要高清的地方 |
| `poster.html` | 源文件（SVG + JS）。种子固定，每次渲染结果完全一样 |
| `fonts/` | Instrument Serif、DM Mono 及各自的 OFL 授权 |

## 画面

- **右侧**：一面湿壁画墙的灰泥分块测绘图。墙分三层脚手架高度（I–III），每层由手抹的接缝切成一块一块，每块是一天的工作量。椭圆是单独用一天画完的脸，里面标着它是第几天（03、06、10、15）；大块不编号。第 III 层的斜线表示还没画到的日子，那里的 15 也淡一些。
- **今天**：坐在接缝上的朱砂半日，和应用图标 L1 是同一个形。灰泥色 `#F4EFE6` `#EDE6DA` `#EAE2D4` `#E3DACA`、接缝色 `#B5A58A` 和朱砂 `#D4502E` 都取自 L1 浅色图标。
- **左侧**：名字和一句英文，下面是湿壁画匠的工具，只用 `#8A7B64` 的线勾大概轮廓，不上色、不加阴影，工具头都朝向墙。从上到下：
  - 勾线圆笔：笔尖那一点朱砂是左侧唯一的颜色，和右边的半日呼应
  - 扁平笔
  - 抹灰泥用的尖头抹刀
  - 三只颜料碟

## 相对初稿的改动

负责人的要求：
- 删去中文标语、图例、「macOS · Flutter · offline」、「tav. 1 — rilievo delle giornate」，以及大块里的编号（椭圆里的编号保留）
- 配色改为浅色，与图标一致
- 左侧空出的地方放绘画工具，用简洁的线条画轮廓，不做拟真
- 文字重新排

## 重新渲染

```bash
cd design-refs/cover
"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless=new --disable-gpu --hide-scrollbars \
  --force-device-scale-factor=2 --window-size=1280,640 \
  --screenshot=giornata-social-preview@2x.png "file://$PWD/poster.html"
sips -Z 1280 giornata-social-preview@2x.png --out giornata-social-preview.png
```

只改 `poster.html`。墙怎么分块由脚本里的 `seed=20261119` 决定，换一个种子就是另一面墙，这时今天那块的横向位置 `scx` 要跟着调，避开竖向接缝。
