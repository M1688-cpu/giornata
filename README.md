<!-- 截图和动图都在 docs/screenshots/，换成同名文件即可，清单见 docs/screenshots/README.md -->

<p align="center">
  <img src="design-refs/cover/giornata-social-preview@2x.jpg" width="100%" alt="Giornata 封面：一面正在画的湿壁画墙，画的是莫奈《日出·印象》，左下角刚抹好的一块灰泥上写着 Giornata">
</p>

<div align="center">

# Giornata

**每天一幅名画，挂在你的 Mac 上。**

开场、画廊、赏画和笔记都在一个窗口里。画存在本机，不用账号，断网也能看。

简体中文 · [English](README.en.md)

<p align="center">
  <a href="#从源码构建"><img src="https://img.shields.io/badge/macOS-12%2B-4E7075?logo=apple&amp;logoColor=white" alt="macOS 12 或更新"></a>
  <a href="https://flutter.dev"><img src="https://img.shields.io/badge/Flutter-3.50-4E7075?logo=flutter&amp;logoColor=white" alt="Flutter 3.50"></a>
  <a href="#下载"><img src="https://img.shields.io/badge/release-%E5%87%86%E5%A4%87%E4%B8%AD-8A8172" alt="安装包准备中"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-C9512F" alt="MIT 许可证"></a>
</p>

[功能](#功能) · [快捷键](#快捷键) · [下载](#下载) · [从源码构建](#从源码构建) · [作品与授权](#作品与授权)

</div>

<p align="center">
  <img src="docs/screenshots/hero.png" width="900" alt="今日一画：整幅画铺满展墙，右侧是介绍栏">
</p>

## 关于名字

湿壁画要趁灰泥没干时上色，画家每天早上只抹够当天画得完的那一块。这一块在意大利语里叫 giornata，意思就是「一天」，一面墙由许多这样的块拼成。Giornata 每天给你换一幅画。

封面由 [`design-refs/cover/`](design-refs/cover/) 里的 p5.js 程序生成：墙上画的是莫奈的《日出·印象》，左下角那块刚抹好的灰泥是「今天」。

Giornata 的界面目前只有中文，只做了 macOS 版。

## 功能

### 今日一画

<p align="center"><img src="docs/screenshots/intro.gif" width="820" alt="开场动画：画作铺满窗口，题名落在画面空处"></p>

打开 App 先是开场。当天的画铺满窗口，题名、画家和日期写在画面空处。App 先用 Apple Vision 算出画里的主体和人脸，再决定字放在哪里：留白够大时用大字竖排或横排，局促时缩成角落里的一张题签。字和背景对比不够时，会垫一层半透明底或加阴影。按空格、回车或 Esc 进入。

换画频率可以设成每小时，每 3、6、12 小时，或者每 N 天。⌘← 和 ⌘→ 翻到前一幅和后一幅，⌘T 回到今天。

### 画廊

<p align="center"><img src="docs/screenshots/gallery.png" width="820" alt="画廊：等高行排列的画作，顶部是筛选"></p>

所有作品按等高行排开，两端对齐，画面不裁切。顶部可以按画家、流派、题材和构图筛选，⌘F 打开搜索。

### 赏画和介绍栏

<p align="center"><img src="docs/screenshots/viewer.gif" width="820" alt="从画廊点开一幅画，放大到赏画位置后继续放大细节"></p>

点开缩略图，画会沿一条曲线放大到赏画位置，回到画廊时再缩回原来的格子。⌘= 和 ⌘- 缩放，⌘0 在适合窗口和 100% 之间切换，双击也能放大。右侧介绍栏写着观画提示、看点、年代和馆藏，笔记可以直接写在下面。

### 收藏、笔记和足迹

<p align="center"><img src="docs/screenshots/history.png" width="820" alt="足迹：按天排列的每日一画"></p>

⌘D 收藏，⌘N 写笔记。足迹按天记下你看过的画，日历里能翻回任何一天的每日一画。

### 外观

<table>
  <tr>
    <td width="50%"><img src="docs/screenshots/theme-linen.png" alt="亚麻主题"></td>
    <td width="50%"><img src="docs/screenshots/theme-night.png" alt="夜展主题"></td>
  </tr>
  <tr>
    <td align="center">亚麻（默认）</td>
    <td align="center">夜展</td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/screenshots/theme-starry.png" alt="星月夜主题"></td>
    <td width="50%"><img src="docs/screenshots/theme-jiangshan.png" alt="青绿主题"></td>
  </tr>
  <tr>
    <td align="center">星月夜</td>
    <td align="center">青绿</td>
  </tr>
</table>

基础配色有四套：石灰、亚麻、石墨、夜展。另外六个主题的颜色取自名画：日出和草垛取自莫奈，星月夜取自梵高，浪取自葛饰北斋，珍珠取自维米尔，青绿取自王希孟的《千里江山图》。这六个主题的正文和按钮颜色都按对比度下限校过。

顶栏是系统原生的 NSToolbar。在 macOS 26 上，顶栏、侧栏搜索框和设置里的控件用的是系统的液态玻璃；旧系统上，或者打开了「降低透明度」，这些控件会换成 App 自己画的半透明材质。

### 导入自己的画

<p align="center"><img src="docs/screenshots/settings.png" width="820" alt="设置：外观主题和作品包"></p>

在 设置 → 导入与导出 里选文件夹或单个文件。App 按文件头识别图片，用 SHA-256 去掉重复，短边不到 400 px 的会提示过小（仍然可以加入）。原图会复制进 App 沙盒，原文件删掉以后也能打开。文件名写成 `艺术家《作品名》（年份）` 时，会自动拆成画家、题名和年代。

### 作品包（准备中）

[`masterpieces-500/`](masterpieces-500/) 是整理 500 幅公有领域名画的脚本。作品年代从 1305 年到 1916 年，每幅都记了馆藏、原图地址和校验值，并按流派、题材和构图分了类。打包后分两档：标准版约 954 MB，含缩略图和长边 2400 px 的阅读图；高清版约 1.97 GB，是原图。

作品包会放在 Releases，发布后在 设置 → 作品包 里下载。如果你已经用文件夹导入过同一批画，App 会按原图的校验值认出它们，原地补上题名、画家、年代和分类，收藏和笔记都不动。

## 快捷键

| 快捷键 | 作用 | 快捷键 | 作用 |
| --- | --- | --- | --- |
| ⌘T | 今日一画 | ⌘F | 搜索 |
| ⌘← / ⌘→ | 前一天 / 后一天（按小时换画时是上一幅 / 下一幅） | ⌘D | 收藏 |
| ⌘= / ⌘- | 放大 / 缩小 | ⌘N | 写笔记 |
| ⌘0 | 适合窗口 / 100% | ⇧⌘I | 导入作品 |
| ⌃⌘S | 切换侧栏 | ⌥⌘I | 切换介绍栏 |
| ⌃⌘F | 全屏 | ⌘, | 设置 |

## 隐私

画、收藏、笔记和设置都存在 App 沙盒里（`~/Library/Containers/art.dayart.dayArt`）。没有账号，也没有统计。App 只在下载作品包时联网。

## 下载

还没有安装包。第一个版本会等应用内下载作品包的功能做完，再放到 [Releases](https://github.com/M1688-cpu/giornata/releases)。现在想用的话，可以从源码构建。

## 从源码构建

需要 Xcode 和 Flutter 3.50（Dart 3.14）。最低系统版本设的是 macOS 12，目前只在 macOS 27 上实际跑过；液态玻璃效果要 macOS 26 或更新。

```sh
git clone https://github.com/M1688-cpu/giornata.git
cd giornata/day_art
flutter pub get
flutter run -d macos             # 调试运行
flutter test                     # 单元测试
flutter build macos --release    # 产物在 build/macos/Build/Products/Release/Giornata.app
```

集成测试、截图走查脚本和各模块说明见 [day_art/README.md](day_art/README.md)。

## 仓库里有什么

| 路径 | 内容 |
| --- | --- |
| [`day_art/`](day_art/) | Flutter 应用，目前只有 macOS 目标 |
| [`masterpieces-500/`](masterpieces-500/) | 作品包的选画、下载、校验、分类和打包脚本，以及作品清单 |
| [`design-refs/cover/`](design-refs/cover/) | 仓库封面的 p5.js 源码和渲染脚本 |
| [`design-refs/icons/`](design-refs/icons/) | 八套图标方案，App 用的是 L1 |
| [`design-refs/tools/`](design-refs/tools/) | 生成艺术家主题配色和开场主题数据的脚本 |
| [`docs/screenshots/`](docs/screenshots/) | README 里的截图和动图 |

## 作品与授权

代码用 MIT 许可证。

App 内置五幅样本。列宾《伏尔加河上的纤夫》的预览图来自维基共享资源的公有领域翻拍图。莫奈、安圭索拉、蒙克和穆瓦永的四幅画本身属于公有领域，但预览图的授权还在核对，之后会换成馆方开放的图。

仓库里没有作品包的图片。脚本只从两类地方取图：馆方标明 CC0 或公有领域的开放图库，以及维基共享资源上标为公有领域的文件。500 幅里，维基共享资源 386 幅，大都会艺术博物馆 57 幅，华盛顿国家美术馆 34 幅，芝加哥艺术博物馆 11 幅，荷兰国立博物馆 10 幅，克利夫兰艺术博物馆 2 幅。逐幅来源见 [masterpieces-500/SOURCES.md](masterpieces-500/SOURCES.md)。

封面用到莫奈《日出·印象》（1872 年，公有领域）、Instrument Serif 和 DM Mono 两款字体（OFL）以及 p5.js（LGPL-2.1），各自的授权文件放在 `design-refs/cover/` 里。

## 致谢

- [Flutter](https://flutter.dev)，以及 sqflite、shared_preferences、file_selector、flutter_svg 等社区包
- 维基数据提供了作品的流派和题材；上面几家博物馆的开放图库提供了作品包的图片
- 图标方案用到 [logo-design-skill](https://github.com/kaankiziltug/logo-design-skill)、[huashu-design](https://github.com/alchaincyf/huashu-design) 和 [icon-composer-mcp](https://github.com/ethbak/icon-composer-mcp)

## 许可证

[MIT](LICENSE)
