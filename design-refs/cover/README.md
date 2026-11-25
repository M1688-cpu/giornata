# Giornata 仓库封面

2026-11-24。用作 GitHub 仓库的 Social preview。负责人先选了 S1「灰泥测绘」，后来改用 S3「趁湿 · Sinopia Engine」（algorithmic-art skill 出的稿），并按要求做了修改。S1 浅色版原样移到 `s1-intonaco/` 留档。

| 文件 | 用途 |
| --- | --- |
| `giornata-social-preview.jpg` | 1280 × 640，223 KB。在仓库 Settings → General → Social preview 上传（GitHub 上限 1 MB） |
| `giornata-social-preview@2x.jpg` | 2560 × 1280，844 KB，给 README 头图或其他需要高清的地方 |
| `poster.html` | 由 `src/` 生成的成品页，莫奈原图以 base64 内嵌。浏览器直接打开即可；加 `?tune` 显示调参面板，加 `?labels` 显示分块色块图 |
| `src/poster.src.html` | 源码（p5.js），只改这个文件 |
| `src/monet-1000.jpg` | 莫奈《日出·印象》（1872，公有领域），1000 px 宽 |
| `src/build.py` | 把图片内嵌进源码，生成 `poster.html` |
| `render.sh` | 构建、渲染、导出两张 JPEG，并打印接缝检查结果 |
| `lib/p5.min.js` | p5.js 1.7.0（LGPL-2.1） |
| `fonts/` | Instrument Serif、DM Mono 及各自的 OFL 授权 |
| `s1-intonaco/` | 上一版 S1 浅色封面 |

## 画面

一面正在画的湿壁画墙，画的是莫奈《日出·印象》。墙分四层脚手架高度，每层由手抹的接缝分成若干块，每块是一天的工作量（giornata）。顺序是从上往下、同一层从左往右。

- **已画的块**：几万笔短笔触，颜色取自原画对应位置，方向沿亮度等值线。
- **今天这块**：左下角刚抹好的细灰泥（intonaco），颜色在 `#F2EDE3` 附近，接近 L1 图标的浅灰泥。名字、标语和出处都写在这一块上。它和已画区之间的接缝颜色最深。
- **还没画的块**：底层右侧，露出粗灰泥和红赭色底稿线（sinopia），底稿由原画边缘检测得到。

## 相对 S3 初稿的改动

负责人的要求：
- 删掉底部那行中文
- 文字不能被已画区和灰泥区之间的分割线侵入
- 调整布局

做法：
- 删去「每天一幅名画，挂在一面安静的墙上」。
- 文字从右下移到左下。标题 78 → 116 px，标语 21 → 26 px。出处缩短为 `after Monet, Impression, soleil levant · seed 1872`，字距调到和标题等宽，三行左右对齐。
- 文字不再落在随机分出的块上。程序先量出三行字的墨迹框，再向外扩 75 px（接缝最大摆幅 35 px，另加 40 px 留白），以此生成「今天」这块灰泥。接缝只会出现在这块的边上，碰不到字。
- 初稿里文字右边夹着一条很窄的已画区。现在改为按每块剩余区域的重心判断：底层位于文字块右侧的块都算未画，底部从左到右连成一片。
- 灰泥颗粒改用坐标哈希，同一颗种子每次渲染逐像素相同（两次渲染的 MD5 一致）。

## 重新渲染与检查

```bash
sh design-refs/cover/render.sh
```

输出的 JSON 是页面渲染完成后自己做的检查：
- `minSeamDistance`：文字墨迹框到最近一个不属于「今天」这块的像素的距离，单位是逻辑像素，当前为 57.9。
- `seamPixelsInsideInk`：墨迹框内的接缝像素数，必须为 0。

改字、改字号或换种子之后跑一遍，看这两个数即可。种子在 `DEFAULTS.seed`（1872），文字在 `LINES`，接缝离字的留白在 `CLEAR`。
