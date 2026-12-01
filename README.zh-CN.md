<!-- 截图和动图放在 docs/screenshots/，用同名文件覆盖即可，清单见 docs/screenshots/README.md -->

<p align="center">
  <img src="docs/icon.png" width="128" alt="Giornata 图标">
</p>

<div align="center">

# Giornata

**macOS 菜单栏里的自动平铺窗口管理器。**

打开一个窗口，Giornata 就给它分一个格子。屏幕排满以后，新窗口叠在你正在用的那一格上，格子上方有个小把手，用它在叠起来的窗口之间切换。

[English](README.md) · 简体中文

<p align="center">
  <a href="#下载"><img src="https://img.shields.io/badge/macOS-14%2B-4E7075?logo=apple&amp;logoColor=white" alt="macOS 14 或更高"></a>
  <a href="#从源码编译"><img src="https://img.shields.io/badge/Swift-6-4E7075?logo=swift&amp;logoColor=white" alt="Swift 6"></a>
  <a href="https://github.com/M1688-cpu/giornata/releases/latest"><img src="https://img.shields.io/github/v/release/M1688-cpu/giornata?color=8A8172" alt="最新版本"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-C9512F" alt="MIT 许可证"></a>
</p>

[功能](#功能) · [快捷键](#快捷键) · [下载](#下载) · [从源码编译](#从源码编译)

</div>

<p align="center">
  <img src="docs/screenshots/hero.gif" width="900" alt="接连打开几个窗口，各自落进格子">
</p>

## 功能

### 自动平铺

新窗口进主格，原来的窗口依次往后挪一格。关掉一个窗口，后面的会补上来。最小化的窗口和被隐藏的 App 的窗口会先离开布局，恢复后再回来。打开台前调度时平铺暂停，关掉后自动重新排列。

### 四种布局

<table>
  <tr>
    <td width="50%"><img src="docs/screenshots/layout-side.png" alt="侧栏布局"></td>
    <td width="50%"><img src="docs/screenshots/layout-grid.png" alt="网格布局"></td>
  </tr>
  <tr>
    <td align="center">侧栏（默认）</td>
    <td align="center">网格</td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/screenshots/layout-columns.png" alt="分栏布局"></td>
    <td width="50%"><img src="docs/screenshots/layout-rows.png" alt="分行布局"></td>
  </tr>
  <tr>
    <td align="center">分栏</td>
    <td align="center">分行</td>
  </tr>
</table>

侧栏是左边一个主窗口，其余在右边排成一列。网格把窗口分成左右两列：3 个窗口是左大右二，4 个是 2 × 2，5 个是左二右三。分栏让所有窗口左右并排，分行让它们占满宽度上下排列。竖着放的屏幕上，侧栏和网格会转过来，主格在上面。

每块屏幕各自记住布局和窗口数（1 到 8，默认 3）。在菜单栏面板里改，或者用 ⌃⌥1 到 ⌃⌥4 切换布局。

### 叠放

<p align="center"><img src="docs/screenshots/stacking.gif" width="820" alt="第四个窗口叠到一格上，再用把手切换"></p>

屏幕上的窗口数到了上限，再开的窗口会叠到你正在用的那一格上面，原来的窗口留在后面，大小位置不变。叠了几个窗口的格子上方浮着一排小泡，一个窗口一个，前台那个大一些。鼠标移上去，小泡展开成一排 App 图标，点哪个就切到哪个窗口。键盘上用 ⌃⌥] 和 ⌃⌥[ 在一叠里前后切换。

有些 App 的窗口缩不到某个尺寸以下。Giornata 按 App 记住这个最小尺寸，放不下的窗口会叠进放得下的格子，先试主格，哪格都放不下才让它浮动。窗口离开原来的格子去叠放时，那一叠里放得下的窗口会补进空出来的格子，格子数不变。

### 拖放

<p align="center"><img src="docs/screenshots/drag.gif" width="820" alt="把窗口拖到另一格上，那一格高亮，松手"></p>

把平铺中的窗口拖到另一个格子上，那一格会高亮。松手后，窗口叠到那一格的最上面。只有被拖的这个窗口会动；原来的格子空了的话，由那一叠里的窗口补上。没拖到格子上就松手，窗口会弹回原位。拖到另一块屏幕的格子上也一样。

### 键盘

<p align="center"><img src="docs/screenshots/keyboard.gif" width="820" alt="用方向键交换格子，用数字键切换布局"></p>

默认快捷键都以 ⌃⌥ 开头。方向键把当前窗口和相邻的格子对调，回车把它设为主窗口，F 让它离开布局、在屏幕中间浮动，再按一次放回去。每个快捷键都可以在「设置 → 快捷键」里改掉或关掉，完整列表见[下面](#快捷键)。

### 菜单栏面板

<p align="center"><img src="docs/screenshots/panel.png" width="820" alt="菜单栏面板，一块屏幕上有一格叠了窗口"></p>

点菜单栏图标会打开一块玻璃面板。最上面是自动平铺开关和一行状态。下面每块屏幕一栏：四种布局、窗口数加减，以及这块屏幕上的格子，叠放的格子会标出叠了几个窗口。布局缩略图和实际排窗口用的是同一段代码，所以看到的就是排出来的样子。最下面是设置、立即重新排列和退出。

macOS 26 及以上，面板和把手用 Liquid Glass；macOS 14 和 15 用系统材质。

### 设置

<p align="center"><img src="docs/screenshots/settings.png" width="820" alt="设置窗口"></p>

- 通用：语言（简体中文或英文）、登录时启动、自动平铺开关，以及辅助功能权限是否已授予。
- 布局：窗口间距（0 到 24 pt，默认 8）和主窗口占屏幕的比例（50% 或 60%）。这一页还能设置新屏幕默认用的布局和窗口数。
- 快捷键：点一下录新的组合键，按 Delete 关掉。
- 浮动 App：这里列出的 App，窗口永远不参与平铺。只想让一个窗口浮动的话，用 ⌃⌥F，不用把整个 App 加进来。

## 快捷键

| 按键 | 操作 | 按键 | 操作 |
| --- | --- | --- | --- |
| ⌃⌥1 | 网格布局 | ⌃⌥↩ | 设为主窗口 |
| ⌃⌥2 | 分栏布局 | ⌃⌥] / ⌃⌥[ | 此格下一个 / 上一个窗口 |
| ⌃⌥3 | 分行布局 | ⌃⌥← → ↑ ↓ | 和相邻的格子交换 |
| ⌃⌥4 | 侧栏布局 | ⌃⌥F | 让当前窗口浮动，或放回布局 |
| ⌃⌥R | 立即重新排列 | ⌃⌥T | 开关自动平铺 |

Loop 等窗口工具也用 ⌃⌥ 加方向键。两个 App 注册了同一组按键时，Giornata 收不到，需要在其中一个里改掉。

## 权限和隐私

Giornata 要有辅助功能权限才能移动和缩放窗口，第一次启动时会请求。当时跳过也没关系，面板上会出现一个按钮，直接打开系统设置里对应的页面，授权后平铺会自己开始。快捷键用 Carbon 全局热键注册，不需要额外权限。

设置存在 App 的偏好里（`com.fusuma.app`）。没有账号，不做统计，也不联网。

## 下载

在 [Releases](https://github.com/M1688-cpu/giornata/releases/latest) 下载 `Giornata.dmg`，打开后把 Giornata 拖进「应用程序」。需要 macOS 14 或更高版本，Apple 芯片。

App 没有经过 Apple 公证。第一次打开如果被拦下，到「系统设置 → 隐私与安全性」点「仍要打开」。

## 从源码编译

需要 macOS 14 或更高版本，以及 Swift 6（Xcode 或命令行工具都行）。打包脚本会用找到的最新 macOS SDK 编译；Liquid Glass 控件要求 macOS 26 或更新的 SDK。

```sh
git clone https://github.com/M1688-cpu/giornata.git
cd giornata
bash Support/run-tests.sh          # 单元测试（Swift Testing）
bash Support/setup-dev-signing.sh  # 可选，只需一次：创建 "Fusuma Dev" 签名身份
bash Support/build-app.sh          # 生成 Support/Giornata.app 和 Support/Giornata.dmg
```

只想快速编个调试版，直接 `swift build`。`run-tests.sh` 默认用命令行工具里的 MacOSX26.5 SDK，想换别的 SDK 就设置 `FUSUMA_SDKROOT`。生成 DMG 需要 [create-dmg](https://github.com/sindresorhus/create-dmg)（`npm install --global create-dmg`）。

没有 "Fusuma Dev" 身份时，App 用 ad-hoc 签名，每次重新打包后 macOS 都会重新要辅助功能权限。Fusuma 是开发时的名字，Swift 模块、源码目录、Bundle ID 和签名身份都还用它。

## 仓库里有什么

| 路径 | 内容 |
| --- | --- |
| [`Sources/Fusuma/`](Sources/Fusuma/) | App 源码 |
| [`Tests/FusumaTests/`](Tests/FusumaTests/) | 单元测试：布局几何、平铺模型、学到的最小尺寸、把手布局 |
| [`Support/`](Support/) | 编译、测试、签名脚本和 `Info.plist` |
| [`Resources/`](Resources/) | App 图标 |
| [`docs/screenshots/`](docs/screenshots/) | 这份 README 用的图 |

2026 年 11 月以前，这个仓库放的是另一个同名 App：每天在 Mac 上看一幅名画。它的代码留在 git 历史里，最后一个提交是 `af1b027`。

## 许可证

[MIT](LICENSE)
