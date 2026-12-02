import Foundation
import Combine

/// 中英双语文案表（沿用 MoniSwitch 的做法：不用 .strings 文件，一张字典表）。
enum Language: String, CaseIterable, Identifiable {
    case zh, en
    var id: String { rawValue }
    var displayName: String { self == .zh ? "简体中文" : "English" }
}

enum TextKey: String {
    // 通用
    case appName, settings, settingsTitle, quit, retile, on, off, cancel
    // 面板
    case tilingOn, tilingOff, tilingCount, tilingCountOne, tilingPaused, stageManagerOn
    case needsAccessibility, grantAccess, screenWindows, screenWindowsOne, windowCount, noWindows, stacked
    case layoutGrid, layoutColumns, layoutRows, layoutSide
    case layoutGridHelp, layoutColumnsHelp, layoutRowsHelp, layoutSideHelp
    // 设置页
    case tabGeneral, tabLayout, tabKeyboard, tabFloat, tabAbout
    case launchAtLogin, language, gap, mainSize, permission, permissionGranted, permissionMissing, openSystemSettings
    case defaultLayout, defaultCount, defaultHelp
    case shortcutsHelp, recordPrompt, shortcutOff
    case floatHelp, floatAdd, floatEmpty, floatRemove
    case aboutText, versionLabel
    case groupGeneral, groupPermission, groupArrange, groupDefaults, groupShortcuts, groupFloating
    case launchAtLoginFootnote, tilingFootnote
    // 快捷键动作
    case actLayoutGrid, actLayoutColumns, actLayoutRows, actLayoutSide
    case actPromote, actNextInTile, actPrevInTile
    case actSwapLeft, actSwapRight, actSwapUp, actSwapDown
    case actToggleTiling, actToggleFloat, actRetile
}

final class L10n: ObservableObject {
    static let shared = L10n()

    @Published var lang: Language {
        didSet { UserDefaults.standard.set(lang.rawValue, forKey: "appLanguage") }
    }

    private init() {
        let saved = UserDefaults.standard.string(forKey: "appLanguage")
        let preferred = Locale.preferredLanguages.first ?? "zh"
        lang = saved.flatMap(Language.init(rawValue:)) ?? (preferred.hasPrefix("zh") ? .zh : .en)
    }

    func t(_ key: TextKey) -> String {
        Self.table[key]?[lang] ?? Self.table[key]?[.en] ?? key.rawValue
    }

    func t(_ key: TextKey, _ args: CVarArg...) -> String {
        String(format: t(key), arguments: args)
    }

    private static let table: [TextKey: [Language: String]] = [
        .appName: [.zh: "Giornata", .en: "Giornata"],
        .settings: [.zh: "设置…", .en: "Settings…"],
        .settingsTitle: [.zh: "Giornata 设置", .en: "Giornata Settings"],
        .quit: [.zh: "退出 Giornata", .en: "Quit Giornata"],
        .retile: [.zh: "立即重新排列", .en: "Rearrange Now"],
        .on: [.zh: "开", .en: "On"],
        .off: [.zh: "关", .en: "Off"],
        .cancel: [.zh: "取消", .en: "Cancel"],

        .tilingOn: [.zh: "自动平铺", .en: "Auto Tiling"],
        .tilingOff: [.zh: "自动平铺已关闭", .en: "Auto tiling is off"],
        .tilingCount: [.zh: "正在排列 %d 个窗口", .en: "Arranging %d windows"],
        .tilingCountOne: [.zh: "正在排列 1 个窗口", .en: "Arranging 1 window"],
        .tilingPaused: [.zh: "已暂停", .en: "Paused"],
        .stageManagerOn: [.zh: "台前调度开启时暂停排列", .en: "Paused while Stage Manager is on"],
        .needsAccessibility: [.zh: "需要辅助功能权限才能移动窗口", .en: "Accessibility access is needed to move windows"],
        .grantAccess: [.zh: "授予权限…", .en: "Grant Access…"],
        .screenWindows: [.zh: "%d 个窗口", .en: "%d windows"],
        .screenWindowsOne: [.zh: "1 个窗口", .en: "1 window"],
        .windowCount: [.zh: "窗口数", .en: "Windows"],
        .noWindows: [.zh: "这块屏幕上还没有窗口", .en: "No windows on this screen yet"],
        .stacked: [.zh: "叠放 %d", .en: "%d stacked"],
        .layoutGrid: [.zh: "网格", .en: "Grid"],
        .layoutColumns: [.zh: "分栏", .en: "Columns"],
        .layoutRows: [.zh: "分行", .en: "Rows"],
        .layoutSide: [.zh: "侧栏", .en: "Side"],
        .layoutGridHelp: [.zh: "一个主窗口，其余两两分列", .en: "A main window, the rest split beside it"],
        .layoutColumnsHelp: [.zh: "所有窗口左右并排", .en: "All windows side by side"],
        .layoutRowsHelp: [.zh: "所有窗口全宽上下排列", .en: "All windows full width, stacked vertically"],
        .layoutSideHelp: [.zh: "左边主窗口，右边一列", .en: "Main window left, a column on the right"],

        .tabGeneral: [.zh: "通用", .en: "General"],
        .tabLayout: [.zh: "布局", .en: "Layout"],
        .tabKeyboard: [.zh: "快捷键", .en: "Keyboard"],
        .tabFloat: [.zh: "浮动 App", .en: "Floating Apps"],
        .tabAbout: [.zh: "关于", .en: "About"],
        .launchAtLogin: [.zh: "登录时启动", .en: "Launch at login"],
        .language: [.zh: "语言", .en: "Language"],
        .gap: [.zh: "窗口间距", .en: "Window gap"],
        .mainSize: [.zh: "主窗口大小", .en: "Main window size"],
        .permission: [.zh: "辅助功能权限", .en: "Accessibility"],
        .permissionGranted: [.zh: "已授权", .en: "Granted"],
        .permissionMissing: [.zh: "未授权：Giornata 无法移动窗口", .en: "Not granted: Giornata can't move windows"],
        .openSystemSettings: [.zh: "打开系统设置", .en: "Open System Settings"],
        .defaultLayout: [.zh: "默认布局", .en: "Default layout"],
        .defaultCount: [.zh: "默认窗口数", .en: "Default window count"],
        .defaultHelp: [.zh: "新屏幕从这里开始。单块屏幕的布局和窗口数在菜单栏面板里改，会被记住。",
                       .en: "New screens start here. Change a single screen from the menu bar panel; it is remembered."],
        .shortcutsHelp: [.zh: "点按键位后按下新组合键。Esc 取消，Delete 关闭该快捷键。",
                         .en: "Click a shortcut, then press new keys. Esc cancels, Delete turns it off."],
        .recordPrompt: [.zh: "请按键…", .en: "Press keys…"],
        .shortcutOff: [.zh: "关", .en: "Off"],
        .floatHelp: [.zh: "这些 App 的窗口不参与平铺。", .en: "Windows of these apps are never tiled."],
        .floatAdd: [.zh: "添加 App…", .en: "Add App…"],
        .floatEmpty: [.zh: "暂无。也可以用快捷键让当前窗口浮动。", .en: "None yet. You can also float the active window with a shortcut."],
        .floatRemove: [.zh: "移除", .en: "Remove"],
        .aboutText: [.zh: "Giornata 自动把窗口排成整齐的格子。", .en: "Giornata arranges your windows into tidy tiles."],
        .versionLabel: [.zh: "版本", .en: "Version"],
        .groupGeneral: [.zh: "通用", .en: "General"],
        .groupPermission: [.zh: "辅助功能权限", .en: "Accessibility"],
        .groupArrange: [.zh: "排列", .en: "Arrangement"],
        .groupDefaults: [.zh: "新屏幕默认", .en: "Defaults for New Screens"],
        .groupShortcuts: [.zh: "快捷键", .en: "Shortcuts"],
        .groupFloating: [.zh: "不参与平铺的 App", .en: "Apps That Float"],
        .launchAtLoginFootnote: [.zh: "登录 Mac 后自动在菜单栏启动", .en: "Start in the menu bar when you log in"],
        .tilingFootnote: [.zh: "关闭后窗口保持原位，不再自动排列", .en: "When off, windows stay where they are"],

        .actLayoutGrid: [.zh: "切换到网格", .en: "Grid layout"],
        .actLayoutColumns: [.zh: "切换到分栏", .en: "Columns layout"],
        .actLayoutRows: [.zh: "切换到分行", .en: "Rows layout"],
        .actLayoutSide: [.zh: "切换到侧栏", .en: "Side layout"],
        .actPromote: [.zh: "设为主窗口", .en: "Make main window"],
        .actNextInTile: [.zh: "此格下一个窗口", .en: "Next window in tile"],
        .actPrevInTile: [.zh: "此格上一个窗口", .en: "Previous window in tile"],
        .actSwapLeft: [.zh: "和左边交换", .en: "Swap left"],
        .actSwapRight: [.zh: "和右边交换", .en: "Swap right"],
        .actSwapUp: [.zh: "和上面交换", .en: "Swap up"],
        .actSwapDown: [.zh: "和下面交换", .en: "Swap down"],
        .actToggleTiling: [.zh: "开关自动平铺", .en: "Toggle auto tiling"],
        .actToggleFloat: [.zh: "浮动 / 放回当前窗口", .en: "Float / tile active window"],
        .actRetile: [.zh: "立即重新排列", .en: "Rearrange now"],
    ]
}
