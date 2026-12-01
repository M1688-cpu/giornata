import AppKit
import SwiftUI

/// 打开设置时临时切到 `.regular`（出现 Dock 图标、能成为前台），关掉后切回 `.accessory`。
/// 设置窗口是自己管的 NSWindow，不依赖 SwiftUI Settings 场景（MoniSwitch 同款）。
final class DockPolicyManager: NSObject, NSWindowDelegate {
    static let shared = DockPolicyManager()
    private var settingsWindow: NSWindow?

    private override init() { super.init() }

    @MainActor
    func openSettings(tab: SettingsView.Tab? = nil) {
        if let tab { SettingsNavigation.shared.selectedTab = tab }
        AppSettings.shared.syncLaunchAtLoginStatus()
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)

        if settingsWindow == nil {
            let root = SettingsView()
                .environmentObject(L10n.shared)
                .environmentObject(AppSettings.shared)
                .environmentObject(HotkeyManager.shared)
            let window = NSWindow(contentViewController: NSHostingController(rootView: root))
            window.title = L10n.shared.t(.settingsTitle)
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.setContentSize(NSSize(width: 680, height: 760))
            window.minSize = NSSize(width: 620, height: 560)
            window.isMovableByWindowBackground = false
            window.isReleasedWhenClosed = false
            window.center()
            window.delegate = self
            settingsWindow = window
        }
        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ notification: Notification) {
        settingsWindow = nil
        HotkeyManager.shared.cancelRecording()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            NSApp.setActivationPolicy(.accessory)
        }
    }
}
