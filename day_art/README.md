# Day Art（macOS 先行）

按 [Set A「展墙」细化规划](../Day_Art_SetA_Plan.md) 与 [开场规划第 2 版](../Day_Art_Intro_Plan.md) 实现的 Flutter 应用。本期只做 macOS；Android 平板之后用 `flutter create --platforms=android .` 加入。

环境：Flutter 3.50.0 / Dart 3.14（Homebrew cask），Xcode 27.2，macOS 27.2。Material 组件已从框架拆到 `material_ui` 包，代码统一 `import 'package:material_ui/material_ui.dart'`。

## 运行与验证

```bash
flutter run -d macos
flutter test                                              # 排版、圆角、文件头、介绍栏、开场档位、换画时段、主题数据、开场布局
flutter test integration_test/import_test.dart -d macos   # 真机导入流程（含 Vision 主题数据，自动清理）
./tool/tour.sh build/tour                                 # 走查全部页面并逐步截图（需要屏幕录制权限）
TOUR_SCREEN=1 ./tool/tour.sh build/glass integration_test/launch_glass_test.dart [--dart-define=GLASS_PALETTE=night]
                                                          # 冷启动毛玻璃，按屏幕区域截图才看得到桌面
dart run tool/make_focus_assets.dart                      # 由 design-refs/intro-data.js 重新生成 assets/focus/*.json
flutter build macos --release                             # 给负责人试用的包：build/macos/Build/Products/Release/day_art.app
```

集成测试与正式 App 共用沙盒：走查开始时记下设置项（`integration_test/prefs_snapshot.dart`）和用户表（`db_snapshot.dart`），结束时原样恢复。

## 结构

| 路径 | 内容 | 对应规划 |
| --- | --- | --- |
| `lib/gallery/justified_layout.dart` | 等高行两端对齐，线性划分 DP，纯函数 | R7 §8 |
| `lib/theme/tokens.dart` | `DayArtShapes`（连续曲率，容器 = 窗口圆角，32 pt 胶囊，画作直角）、四套配色 | R1/R2 §2–3 |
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
| `macos/Runner/MainFlutterWindow.swift` | 透明标题栏、读取 `_cornerRadius`、全屏（工具栏随菜单栏自动隐藏）、降低透明度、访达显示、ImageIO 缩略图 / 阅读图；`DayArtToolbar`：原生 NSToolbar，按 Dart 的 spec 显示与启用按钮，点击经 `toolbarAction` 回传 | §2.3、§5.2、§7.1 |

## 已验证（2026-11-12，本机）

- 排版单元测试：五幅样本在 800 / 1000 / 1400 撑满；随机长宽比不裁切、保序、末行占位卡；1000 幅约 0.3 ms。
- `lib/` 中没有 `BorderRadius.circular(`，也没有字面圆角值（测试强制）。
- 导入集成测试：嵌套目录、重复、伪 jpg 与 txt 被过滤、短边 < 400 计为过小并可「仍然加入」、竖图方向正确、删除原文件后仍可打开、无暂存残留。
- 走查截图：开场（无顶栏）、今日一画、写笔记、两栏收起、画库、打开作品并放大、日历、存储页、石墨与夜展配色（原生玻璃跟随深色外观）、真实窗口缩到 1000 pt 后介绍栏自动收起、恢复 1280 pt。
- 原生顶栏位置：展开时第一组从展墙左缘开始（侧栏 248 + 16），右侧各组止于介绍栏左侧 16 pt；数值由 `toolbarDebug` 读回核对。
- 跨午夜：应用开着过了 0 点会为新的一天分配作品，「今日一画」跟随到新日期。

## 已验证（2026-11-13，开场规划第 2 版）

- 单元测试 92 项：介绍栏首次收起与记忆（§6.4）；开场三档判断与迁移（§2.3）；换画时段 v2 全部 §3.3 用例；样本主题数据与 `design-refs/intro-data.js` 一致；§1.5.1 期望表 10 行（A、矩形、版式）全部一致，所有结果层级 0、在安全区内，单次求解约 3.6 ms（调试 JIT）。
- 导入集成测试：导入后 `artwork_focus` 有记录，棋局检出 4 张人脸，与内置样本显著度平均差 0.0037；移除作品后主题数据随之删除。
- 走查截图：五幅开场（莫奈竖排留白、草莓横排留白，其余三幅左下角题签）；开场时窗口拖到 760 × 560 再拖回，版式不变；退出过渡 5 帧，末帧与赏画页适合矩形重合（差 < 1 pt），介绍栏展开时落到 624 宽；设置卡片、每小时换画、‹ 跳到上一幅；历史「每日一画」；冷启动毛玻璃（石灰 / 夜展）与空格跳过。

## 未完成 / 待测

- S2 已定（2026-11-13）：Mac 顶栏用原生 NSToolbar。S1（角形叠放比对）与 S3（Android 玻璃，Cresto 配方）未做。
- 原生顶栏：全屏下的自动隐藏、「降低透明度」下的样式、「更多」原生菜单只经代码路径验证，未截图实测（走查用的是与原生点击相同的 `toolbarAction` 消息）。
- 「从照片导入」（PHPicker）、收藏与笔记的 JSON 备份、官方样本库下载、AI 整理：只有占位入口。
- 开场与启动动画的「减少动态效果」「降低透明度 / 提高对比度」降级只经代码与单元测试，未在系统设置下实测；夜展配色冷启动无白闪需手动重启确认；profile 模式掉帧未录。
- 用户备份文件尚未实现：轮换与开场字段的导出导入只有 `AppState.backupSettings()` / `restoreBackupSettings()` 接口。
- 真实拖动窗口宽度的重排观感、全屏时顶栏的自动隐藏、⌃⌘S / ⌥⌘I 快捷键冲突需手动核验。
- 高清图按需加载（指南 §6）未做；内置样本仍是 5 幅 600 px 预览图。
- 数据字段用了规划 §10 的拟改值（`user:` 前缀、`source_kind` 等），尚待协调者并入指南 §7。
