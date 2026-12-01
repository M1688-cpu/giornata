import Foundation
import Combine
import ServiceManagement
import os

/// 单块屏幕记住的布局和窗口数。
struct ScreenConfig: Codable, Equatable {
    var layout: LayoutKind
    var capacity: Int
}

/// 偏好设置：每个 @Published 在 didSet 里写 UserDefaults（MoniSwitch 同款写法）。
final class AppSettings: ObservableObject {
    static let shared = AppSettings()
    private let defaults = UserDefaults.standard
    private let log = Logger(subsystem: "com.fusuma.app", category: "settings")

    private enum Key {
        static let tilingEnabled = "tilingEnabled"
        static let gap = "gap"
        static let mainRatio = "mainRatio"
        static let defaultLayout = "defaultLayout"
        static let defaultCapacity = "defaultCapacity"
        static let screenConfigs = "screenConfigs"
        static let floatingBundleIDs = "floatingBundleIDs"
        static let hotkeys = "hotkeys"
    }

    static let capacityRange = 1...8
    static let mainRatioOptions: [Double] = [0.5, 0.6]

    @Published var tilingEnabled: Bool { didSet { save(tilingEnabled, oldValue, Key.tilingEnabled) } }
    @Published var gap: Double { didSet { save(gap, oldValue, Key.gap) } }
    @Published var mainRatio: Double { didSet { save(mainRatio, oldValue, Key.mainRatio) } }
    @Published var defaultLayout: LayoutKind {
        didSet { if oldValue != defaultLayout { defaults.set(defaultLayout.rawValue, forKey: Key.defaultLayout) } }
    }
    @Published var defaultCapacity: Int { didSet { save(defaultCapacity, oldValue, Key.defaultCapacity) } }
    /// 屏幕标识 → 该屏记住的配置。
    @Published var screenConfigs: [String: ScreenConfig] {
        didSet { if oldValue != screenConfigs { saveJSON(screenConfigs, Key.screenConfigs) } }
    }
    @Published var floatingBundleIDs: [String] {
        didSet { save(floatingBundleIDs, oldValue, Key.floatingBundleIDs) }
    }
    /// 动作 → 组合键；值为 nil 表示用户关掉了这个快捷键。
    @Published var hotkeys: [HotkeyAction: KeyCombo?] {
        didSet { if oldValue != hotkeys { saveJSON(hotkeys.mapKeys(\.rawValue), Key.hotkeys) } }
    }
    @Published var launchAtLogin: Bool = false {
        didSet { if oldValue != launchAtLogin, !isApplyingLoginItem { applyLaunchAtLogin() } }
    }
    private var isApplyingLoginItem = false

    private init() {
        defaults.register(defaults: [
            Key.tilingEnabled: true, Key.gap: 8.0, Key.mainRatio: 0.5,
            Key.defaultLayout: LayoutKind.side.rawValue, Key.defaultCapacity: 3,
        ])
        tilingEnabled = defaults.bool(forKey: Key.tilingEnabled)
        gap = defaults.double(forKey: Key.gap)
        mainRatio = defaults.double(forKey: Key.mainRatio)
        defaultLayout = LayoutKind(rawValue: defaults.string(forKey: Key.defaultLayout) ?? "") ?? .side
        defaultCapacity = defaults.integer(forKey: Key.defaultCapacity)
        screenConfigs = Self.loadJSON([String: ScreenConfig].self, Key.screenConfigs) ?? [:]
        floatingBundleIDs = defaults.stringArray(forKey: Key.floatingBundleIDs) ?? []
        let storedHotkeys = Self.loadJSON([String: KeyCombo?].self, Key.hotkeys) ?? [:]
        var keys = HotkeyAction.defaultBindings
        for (raw, combo) in storedHotkeys {
            if let action = HotkeyAction(rawValue: raw) { keys[action] = combo }
        }
        hotkeys = keys
        syncLaunchAtLoginStatus()
    }

    func config(forScreen key: String) -> ScreenConfig {
        screenConfigs[key] ?? ScreenConfig(layout: defaultLayout, capacity: defaultCapacity)
    }

    func setConfig(_ config: ScreenConfig, forScreen key: String) {
        screenConfigs[key] = config
    }

    func syncLaunchAtLoginStatus() {
        isApplyingLoginItem = true
        launchAtLogin = SMAppService.mainApp.status == .enabled
        isApplyingLoginItem = false
    }

    private func applyLaunchAtLogin() {
        do {
            if launchAtLogin { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            log.error("登录项切换失败: \(error.localizedDescription, privacy: .public)")
            syncLaunchAtLoginStatus()
        }
    }

    // MARK: - 持久化

    private func save<T: Equatable>(_ value: T, _ old: T, _ key: String) {
        if value != old { defaults.set(value, forKey: key) }
    }

    private func saveJSON<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }

    private static func loadJSON<T: Decodable>(_ type: T.Type, _ key: String) -> T? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }
}

extension Dictionary {
    func mapKeys<K: Hashable>(_ transform: (Key) -> K) -> [K: Value] {
        Dictionary<K, Value>(uniqueKeysWithValues: map { (transform($0.key), $0.value) })
    }
}
