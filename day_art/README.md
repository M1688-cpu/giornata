# Giornata（macOS 先行）

2026-11-19 起应用名为 Giornata（原 Day Art）。包名 `day_art`、Bundle ID `art.dayart.dayArt`、沙盒数据库 `day_art.sqlite` 和 `DayArt*` 类名不变，沙盒里的收藏与笔记因此保留；中文名待定。

按 Set A「展墙」细化规划、开场规划第 2 版与设置页与主题规划第 3 版实现的 Flutter 应用。这几份规划文档留在负责人本地，没有放进仓库；下文的「规划 §x」「R1–R7」都指它们。本期只做 macOS；Android 平板之后用 `flutter create --platforms=android .` 加入。

环境：Flutter 3.50.0 / Dart 3.14（Homebrew cask），Xcode 27.2，macOS 27.2。Material 组件已从框架拆到 `material_ui` 包，代码统一 `import 'package:material_ui/material_ui.dart'`。

## 运行与验证

```bash
flutter run -d macos
flutter test                                              # 排版、圆角、文件头、介绍栏、开场档位、换画时段、主题数据、开场布局、设置页、配色
flutter test --concurrency=1                              # 机器忙时用：intro_layout_test 的「5 ms 内求解」并行跑会偶尔超时
flutter test integration_test/import_test.dart -d macos   # 真机导入流程（含 Vision 主题数据，自动清理）
./tool/tour.sh build/tour                                 # 走查全部页面并逐步截图（需要屏幕录制权限）
TOUR_SCREEN=1 ./tool/tour.sh build/glass integration_test/launch_glass_test.dart [--dart-define=GLASS_PALETTE=night]
                                                          # 冷启动毛玻璃，按屏幕区域截图才看得到桌面
TOUR_SCREEN=1 ./tool/tour.sh build/glass-probe integration_test/glass_probe_test.dart
                                                          # 原生玻璃探针（设置规划 §7.1）；请求名 vid_* 录 3 秒视频
TOUR_FRAME="1280 610 1280 800" ./tool/tour.sh …           # 测试窗口开在指定位置（AppKit 坐标），结束后恢复原窗口位置
node ../design-refs/tools/theme-build.mjs --dart          # 改主题后重新生成 lib/theme/artist_palettes.g.dart（只改脚本的 FINAL 表，规划 §4.5）
dart run tool/make_focus_assets.dart                      # 由 design-refs/intro-data.js 重新生成 assets/focus/*.json
flutter build macos --release                             # 给负责人试用的包：build/macos/Build/Products/Release/Giornata.app
```

集成测试与正式 App 共用沙盒：走查开始时记下设置项（`integration_test/prefs_snapshot.dart`）和用户表（`db_snapshot.dart`），结束时原样恢复。`tool/tour.sh` 只截最新启动的 `Giornata` 进程的窗口，负责人自己开着的 Giornata 不受影响。

工程从 2026-11-13 起是 git 仓库（项目根），设置规划每一步一个提交，可按步回退。

## 结构

| 路径 | 内容 | 对应规划 |
| --- | --- | --- |
| `lib/gallery/justified_layout.dart` | 等高行两端对齐，线性划分 DP，纯函数 | R7 §8 |
| `lib/theme/tokens.dart` | `DayArtShapes`（连续曲率，容器 = 窗口圆角，32 pt 胶囊，画作直角，画作裁片 `insetRadius` 8）、四套基础配色、`DayArtPalette`（基础 4 + 艺术家 6，默认亚麻）、`accentInk` / `side` / `sideSel` | R1/R2 §2–3、设置规划 §4 |
| `lib/theme/artist_palettes.g.dart`、`assets/themes/` | 六个艺术家主题的色值与画作资料，由 `design-refs/tools/theme-build.mjs --dart` 生成，勿手改；外观卡片用的画作裁片（宽 320） | 设置规划 §4.3–4.5 |
| `lib/ui/glass.dart` | `NativeGlass`：`AppKitView` 承载系统 `NSGlassEffectView`（方案 A），无 macOS 26 或降低透明度 / 提高对比度时退回 Flutter 绘制的 `GlassSurface` | 设置规划 §7.1 |
| `lib/ui/pages.dart` | 设置页：分组行（外观 · 每日一画 · 导入与导出 · 存储），内容列最宽 720 居中；`SettingsPage.reveal(anchor)` 供 ⌘, / ⇧⌘I 定位；换画频率 `DayPopUpButton` + 系统 `NSMenu` | 设置规划 §3、§5、§6 |
| `lib/ui/pane_controller.dart`、`shell.dart` | 三栏状态机：1200 / 900 两档、全屏、浮层；侧栏按档位记忆，介绍栏首次收起、全局记忆 `pane_info_expanded` | R3 §4、开场规划 §6 |
| `lib/ui/wall_toolbar.dart` | 赏画顶栏：同一份 `ToolbarSpec`，Mac 交给原生 NSToolbar（系统液态玻璃），其他平台用 `glass.dart` 的 Flutter 玻璃绘制 | R4 §5（S2 选 A） |
| `lib/ui/viewer.dart` | 赏画页：适合 / 缩放、双击、Hero；通过 `ViewerStatus` 向顶栏报告缩放状态 | R4 §5 |
| `lib/ui/intro.dart` | 开场：满窗裁切、两种版式、入场动画；退出时文字淡出、画作缩到赏画页实际的适合矩形 | 开场规划 §1、§5 |
| `lib/intro/intro_layout.dart`、`intro_text.dart` | 开场布局引擎（纯计算）：裁切偏移、主题避让、留白 / 局促自动选择、两种版式、极端裁切回退；TextPainter 测量与竖排 | 开场规划 §1.3–§1.6 |
| `lib/data/focus.dart`、`assets/focus/`、`tool/make_focus_assets.dart` | 每幅作品 32 × 32 主题数据（Vision 显著度、亮度、繁杂度、平均色、人脸）；表 `artwork_focus` | 开场规划 §1.2 |
| `lib/data/rotation.dart` | 换画频率与时段分配 v2（每小时 · 每 3/6/12 小时 · 每 N 天），纯函数，注入时钟 | 开场规划 §3 |
| `lib/ui/launch_glass.dart` | 没有开场时的启动毛玻璃（原生 NSVisualEffectView + Flutter 色层、凝结、模糊快照交叉淡化） | 开场规划 §4 |
| `lib/data/import_service.dart` | 文件夹 / 文件导入：文件头识别、SHA-256 去重、过小、暂存后原子移入 | R6 §7.1 |
| `lib/services/reserved.dart` | `ArtworkEnricher`、`ContentPackSource` 接口（不联网） | R6 §7.2–7.3 |
| `lib/data/database.dart` | SQLite：指南 §7 各表 + §10 拟改字段 | §10 |
| `macos/Runner/MainFlutterWindow.swift` | 透明标题栏、读取 `_cornerRadius`、全屏（工具栏随菜单栏自动隐藏）、降低透明度、访达显示、ImageIO 缩略图 / 阅读图；`DayArtToolbar`：原生 NSToolbar，按 Dart 的 spec 显示与启用按钮，点击经 `toolbarAction` 回传；`dayart/glass` 平台视图（`GlassViewFactory`）；`showMenu`（`MenuPicker`，与顶栏「更多」共用）；启动墙色读 `flutter.palette_wall` | §2.3、§5.2、§7.1、设置规划 §4.4、§7 |

## 已验证（2026-11-12，本机）

- 排版单元测试：五幅样本在 800 / 1000 / 1400 撑满；随机长宽比不裁切、保序、末行占位卡；1000 幅约 0.3 ms。
- `lib/` 中没有 `BorderRadius.circular(`，也没有字面圆角值（测试强制）。
- 导入集成测试：嵌套目录、重复、伪 jpg 与 txt 被过滤、短边 < 400 计为过小并可「仍然加入」、竖图方向正确、删除原文件后仍可打开、无暂存残留。
- 走查截图：开场（无顶栏）、今日一画、写笔记、两栏收起、画廊、打开作品并放大、日历、存储页、石墨与夜展配色（原生玻璃跟随深色外观）、真实窗口缩到 1000 pt 后介绍栏自动收起、恢复 1280 pt。
- 原生顶栏位置：展开时第一组从展墙左缘开始（侧栏 248 + 16），右侧各组止于介绍栏左侧 16 pt；数值由 `toolbarDebug` 读回核对。
- 跨午夜：应用开着过了 0 点会为新的一天分配作品，「今日一画」跟随到新日期。

## 已验证（2026-11-13，开场规划第 2 版）

- 单元测试 92 项：介绍栏首次收起与记忆（§6.4）；开场三档判断与迁移（§2.3）；换画时段 v2 全部 §3.3 用例；样本主题数据与 `design-refs/intro-data.js` 一致；§1.5.1 期望表 10 行（A、矩形、版式）全部一致，所有结果层级 0、在安全区内，单次求解约 3.6 ms（调试 JIT）。
- 导入集成测试：导入后 `artwork_focus` 有记录，棋局检出 4 张人脸，与内置样本显著度平均差 0.0037；移除作品后主题数据随之删除。
- 走查截图：五幅开场（莫奈竖排留白、草莓横排留白，其余三幅左下角题签）；开场时窗口拖到 760 × 560 再拖回，版式不变；退出过渡 5 帧，末帧与赏画页适合矩形重合（差 < 1 pt），介绍栏展开时落到 624 宽；设置卡片、每小时换画、‹ 跳到上一幅；历史「每日一画」；冷启动毛玻璃（石灰 / 夜展）与空格跳过。

## 已验证（2026-11-13，设置页与主题规划第 3 版）

- 玻璃探针（§7.1）选**方案 A**：搜索栏玻璃与工具栏按钮同材质（亚麻、夜展）；侧栏收起 / 展开 / 浮层滑入 / 开场末尾淡入时原生与 Flutter 矩形一致（≤ 0.05 pt），视频逐帧无滞后；滚动中 17 个玻璃控件与各行对齐（≤ 0.001 pt）；弹层与对话框遮罩盖在玻璃上；搜索栏可输入、可聚焦。证据 `build/glass-probe/`、`build/glass-probe-2/`。`NSSwitch` 实测 54 × 24 pt。
- 单元测试 123 项（新增 `settings_nav_test`、`settings_layout_test`、`rotation_popup_test`、`controls_test`、`palette_test`）：侧栏只剩「设置」；⌘, / ⇧⌘I 定位；窗口 720 / 860 / 968 / 1280 / 1800 时内容列留白 0 / 70 / 0 / 156 / 416；各说明文字与 `theme-5.png` 一致；换画频率菜单分组、打勾、「自定义…」展开步进器；六个艺术家主题达到 §4.1 全部对比度下限、与 `theme-data.js` 逐值一致、墙与侧栏同色相；基础四套色值不变；未知主题名回落亚麻；`palette_wall` 随主题写入。
- `theme-build.mjs` 修了 `reach()` 四舍五入卡住的问题（浪的正文对凹面原为 9.7，低于下限 10）；只有浪的 t1 / t2 / t3 / line / button 变了 1–4 个单位，其余主题与各套不变。
- Release 包已重建。

## 未完成 / 待测

- 设置规划第 6–8 步的桌面走查（四套基础主题与六个艺术家主题的设置页 / 赏画页截图、星月夜冷启动不闪白、`import_test`）已写好，尚未在本机运行；改后截图组待补进 `build/settings-tour-2026-11-13/after/`。
- 搜索快捷键改为 ⌘F（与访达、备忘录一致），搜索框里不再显示快捷键字样。原 ⌘K 失效的原因：侧栏已展开时聚焦只排在「下一帧」回调里，却没有请求新帧，要等别的重绘才生效；现已补 `scheduleFrame()`，并加了键盘兜底处理。真实按键 ⌘F 与中文输入法候选窗位置仍需负责人手动确认（本机没有辅助功能权限）。
- 2026-11-13 修正：设置里的系统玻璃控件四周各留 6 pt 给系统描边与阴影（原先贴着视图边被裁，胶囊两端看起来断开），并在胶囊上叠一条连续的细边；开关滑块按 2 pt 间距重新定位，可按住左右拖动，按住时滑块变成玻璃透镜；画廊、笔记里点缩略图时，缩略图沿开场退出同款曲线放大到赏画位置（`lib/ui/open_flight.dart`）。以上已过单元测试，桌面截图未实测。
- 2026-11-19 修正：从赏画页回画廊时画作不再重排抖动（原因：介绍栏收起的 280 ms 里画廊每帧按变宽的宽度重排；现在内联介绍栏随赏画页立即让出宽度，画廊首帧即最终排版，介绍栏的副本盖在上面滑出）；返回时画作沿同款曲线缩回原缩略图（`OpenFlight.back`），画廊的筛选与滚动位置在往返后保留。侧栏去掉「浏览」标题、设置前的空档和底部「已离线可用」，「画库」改名「画廊」、「历史」改名「足迹」，选中项改为一枚会滑动、途中略拉长的系统玻璃透镜。画廊末尾的虚线导入卡片改为 56 pt 玻璃加号，点开直接弹出访达选图并立即导入（文件夹导入与结果明细仍在设置里）。以上已过单元测试并重建 Release，桌面截图未实测。
- 2026-11-24 修正：文件夹导入的文件名若为 `艺术家《作品名》`（可带 `（1906）` 区分年份），拆成画家、题名、年代（`lib/data/import_name.dart`）；其他文件名照旧整体作题名。数据库升到 v3，启动时把已导入、题名仍是原文件名且画家为空的作品原地拆分（用户改过的不动）；作品包更新把这种拆出来的值也视作「未改动」，照常覆盖为包里的资料。已过单元测试并重建 Release；迁移逻辑用真实库副本核对 500/500 条可拆，应用内效果未实测。
- 2026-11-24 补年份：文件夹导入的 500 幅按原图 SHA-256 对上 `masterpieces-500/dist/collection.json`，把年份直接写进负责人本机库（490 幅取 `date_display`，9 幅包里缺 `date_display` 改用 `year`，1 幅保留文件名后缀年份），500/500 有年份。作品包读取与 `tools/10_pack.py` 在 `date_display` 为空时都退回 `year`（包未重新打）。
- 未经负责人确认的默认值：D5 开关自绘（系统尺寸 54 × 24，轨道用主题点缀色）；D6 画作裁片圆角 8。

- S2 已定（2026-11-13）：Mac 顶栏用原生 NSToolbar。S1（角形叠放比对）与 S3（Android 玻璃，Cresto 配方）未做。
- 原生顶栏：全屏下的自动隐藏、「降低透明度」下的样式、「更多」原生菜单只经代码路径验证，未截图实测（走查用的是与原生点击相同的 `toolbarAction` 消息）。
- 「从照片导入」（PHPicker）、收藏与笔记的 JSON 备份、官方样本库下载、AI 整理：只有占位入口。
- 开场与启动动画的「减少动态效果」「降低透明度 / 提高对比度」降级只经代码与单元测试，未在系统设置下实测；夜展配色冷启动无白闪需手动重启确认；profile 模式掉帧未录。
- 用户备份文件尚未实现：轮换与开场字段的导出导入只有 `AppState.backupSettings()` / `restoreBackupSettings()` 接口。
- 真实拖动窗口宽度的重排观感、全屏时顶栏的自动隐藏、⌃⌘S / ⌥⌘I 快捷键冲突需手动核验。
- 高清图按需加载（指南 §6）未做；内置样本仍是 5 幅 600 px 预览图。
- 2026-11-25：sample:02 由霍珀《夜游者》（美国版权状态不明）换成列宾《伏尔加河上的纤夫》（公有领域，取自 masterpieces-500，600 × 278）；主题数据只重算这一幅，§1.5.1 期望值用 JS 参考实现重算；已有的库在启动时按图片路径认出旧样本并原地改写（ID 不变，收藏、笔记、足迹保留）。其余四幅预览图的授权仍待核。
- 数据字段用了规划 §10 的拟改值（`user:` 前缀、`source_kind` 等），尚待协调者并入指南 §7。
