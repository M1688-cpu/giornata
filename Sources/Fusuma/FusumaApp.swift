import SwiftUI
import AppKit

/// Fusuma 入口：纯菜单栏 App（Info.plist 的 LSUIElement=YES）。
/// 菜单栏图标与悬浮面板归 PanelController，设置窗口归 DockPolicyManager，
/// 平铺逻辑归 TilingController。
@main
struct FusumaApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate

    var body: some Scene {
        // SwiftUI App 至少要一个 Scene；设置真身是 DockPolicyManager 的 NSWindow。
        Settings { EmptyView() }
            .commands {
                CommandGroup(replacing: .appSettings) {
                    Button(L10n.shared.t(.settings)) { DockPolicyManager.shared.openSettings() }
                        .keyboardShortcut(",", modifiers: .command)
                }
            }
    }
}

private final class AppDelegate: NSObject, NSApplicationDelegate {
    private var watchdog: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        PanelController.shared.setup()
        HotkeyManager.shared.onAction = { TilingController.shared.perform($0) }
        HotkeyManager.shared.start()

        if AccessibilityPermission.isGranted {
            TilingController.shared.start()
        } else {
            AccessibilityPermission.request()
        }
        // 菜单栏 App 收不到授权变化的回调：每 2 秒检查一次，授权后自动开始平铺，
        // 顺带检查台前调度开关。
        let timer = Timer(timeInterval: 2, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        watchdog = timer

        hidePlaceholderSettingsWindow()
        NotificationCenter.default.addObserver(
            self, selector: #selector(windowOcclusionChanged(_:)),
            name: NSWindow.didChangeOcclusionStateNotification, object: nil)
    }

    @objc private func tick() {
        guard AccessibilityPermission.isGranted else { return }
        TilingController.shared.tick()
    }

    /// macOS 27 会把占位 Settings 场景实体化成一个空白窗口（MoniSwitch 实测），收起它。
    private func hidePlaceholderSettingsWindow() {
        for window in NSApp.windows where window.identifier?.rawValue == "com_apple_SwiftUI_Settings_window" {
            window.orderOut(nil)
        }
    }

    @objc private func windowOcclusionChanged(_ note: Notification) {
        guard let window = note.object as? NSWindow,
              window.identifier?.rawValue == "com_apple_SwiftUI_Settings_window",
              window.isVisible else { return }
        window.orderOut(nil)
    }
}
