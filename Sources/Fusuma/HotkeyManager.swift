import AppKit
import Carbon
import Combine
import os

/// 一个组合键：Carbon keyCode + Carbon 修饰键位。
struct KeyCombo: Codable, Equatable, Hashable {
    var keyCode: UInt32
    var modifiers: UInt32

    static let hyper = UInt32(controlKey | optionKey)   // ⌃⌥
    static func ctrlOpt(_ key: Int) -> KeyCombo { KeyCombo(keyCode: UInt32(key), modifiers: hyper) }
}

/// 可绑定快捷键的动作。顺序即设置页的显示顺序。
enum HotkeyAction: String, CaseIterable, Codable, Identifiable {
    case layoutGrid, layoutColumns, layoutRows, layoutSide
    case promote, nextInTile, prevInTile
    case swapLeft, swapRight, swapUp, swapDown
    case toggleFloat, retile, toggleTiling

    var id: String { rawValue }

    var titleKey: TextKey {
        switch self {
        case .layoutGrid: .actLayoutGrid
        case .layoutColumns: .actLayoutColumns
        case .layoutRows: .actLayoutRows
        case .layoutSide: .actLayoutSide
        case .promote: .actPromote
        case .nextInTile: .actNextInTile
        case .prevInTile: .actPrevInTile
        case .swapLeft: .actSwapLeft
        case .swapRight: .actSwapRight
        case .swapUp: .actSwapUp
        case .swapDown: .actSwapDown
        case .toggleFloat: .actToggleFloat
        case .retile: .actRetile
        case .toggleTiling: .actToggleTiling
        }
    }

    /// 默认全部以 ⌃⌥ 开头。
    static let defaultBindings: [HotkeyAction: KeyCombo?] = [
        .layoutGrid: .ctrlOpt(kVK_ANSI_1), .layoutColumns: .ctrlOpt(kVK_ANSI_2),
        .layoutRows: .ctrlOpt(kVK_ANSI_3), .layoutSide: .ctrlOpt(kVK_ANSI_4),
        .promote: .ctrlOpt(kVK_Return),
        .nextInTile: .ctrlOpt(kVK_ANSI_RightBracket), .prevInTile: .ctrlOpt(kVK_ANSI_LeftBracket),
        .swapLeft: .ctrlOpt(kVK_LeftArrow), .swapRight: .ctrlOpt(kVK_RightArrow),
        .swapUp: .ctrlOpt(kVK_UpArrow), .swapDown: .ctrlOpt(kVK_DownArrow),
        .toggleFloat: .ctrlOpt(kVK_ANSI_F), .retile: .ctrlOpt(kVK_ANSI_R),
        .toggleTiling: .ctrlOpt(kVK_ANSI_T),
    ]
}

/// Carbon `RegisterEventHotKey` 全局快捷键（无需辅助功能权限）。
///
/// 沿用 MoniSwitch 踩过的两个坑：
/// 1. 事件处理器装在 `GetEventDispatcherTarget()`，否则 SwiftUI App 收不到事件。
/// 2. 读命中的 id 要读完整的 `EventHotKeyID` 结构体再取 `.id`。
final class HotkeyManager: ObservableObject {
    static let shared = HotkeyManager()

    /// 命中动作时回调（主线程）。
    var onAction: ((HotkeyAction) -> Void)?
    @Published private(set) var recordingAction: HotkeyAction?

    private let signature = OSType(0x4655_534D)   // 'FUSM'
    private var handlerInstalled = false
    private var registered: [EventHotKeyRef] = []
    private var idToAction: [UInt32: HotkeyAction] = [:]
    private var recordMonitor: Any?
    private var cancellable: AnyCancellable?
    private let log = Logger(subsystem: "com.fusuma.app", category: "hotkey")

    private init() {}

    func start() {
        installEventHandler()
        cancellable = AppSettings.shared.$hotkeys
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.reregister($0) }
    }

    private func installEventHandler() {
        guard !handlerInstalled else { return }
        handlerInstalled = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetEventDispatcherTarget(), { _, event, userData in
            guard let event, let userData else { return noErr }
            let manager = Unmanaged<HotkeyManager>.fromOpaque(userData).takeUnretainedValue()
            var hotKeyID = EventHotKeyID()
            GetEventParameter(event, UInt32(kEventParamDirectObject), UInt32(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
            if let action = manager.idToAction[hotKeyID.id] {
                DispatchQueue.main.async { manager.onAction?(action) }
            }
            return noErr
        }, 1, &spec, selfPtr, nil)
    }

    /// 先全部注销再全部注册：一次原子刷新，避免增删竞态。
    private func reregister(_ bindings: [HotkeyAction: KeyCombo?]) {
        for ref in registered { UnregisterEventHotKey(ref) }
        registered.removeAll()
        idToAction.removeAll()
        guard recordingAction == nil else { return }   // 录键时暂停，免得按下即触发
        for (index, action) in HotkeyAction.allCases.enumerated() {
            guard let combo = bindings[action] ?? nil else { continue }
            let id = UInt32(index + 1)
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(combo.keyCode, combo.modifiers,
                                             EventHotKeyID(signature: signature, id: id),
                                             GetEventDispatcherTarget(), 0, &ref)
            if status == noErr, let ref {
                registered.append(ref)
                idToAction[id] = action
            } else {
                log.error("注册快捷键失败 \(action.rawValue, privacy: .public): \(status)")
            }
        }
    }

    // MARK: - 录键

    func startRecording(_ action: HotkeyAction) {
        cancelRecording()
        recordingAction = action
        reregister([:])
        recordMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            return self.handleRecord(event, for: action) ? nil : event
        }
    }

    func cancelRecording() {
        if let recordMonitor { NSEvent.removeMonitor(recordMonitor) }
        recordMonitor = nil
        guard recordingAction != nil else { return }
        recordingAction = nil
        reregister(AppSettings.shared.hotkeys)
    }

    /// 返回 true 表示吞掉这次按键。
    private func handleRecord(_ event: NSEvent, for action: HotkeyAction) -> Bool {
        switch Int(event.keyCode) {
        case kVK_Escape:
            cancelRecording()
            return true
        case kVK_Delete, kVK_ForwardDelete:
            guard carbonModifiers(event.modifierFlags) == 0 else { break }
            cancelRecording()
            AppSettings.shared.hotkeys[action] = .some(nil)
            return true
        default:
            break
        }
        let mods = carbonModifiers(event.modifierFlags)
        guard mods != 0 else { return true }
        let combo = KeyCombo(keyCode: UInt32(event.keyCode), modifiers: mods)
        var keys = AppSettings.shared.hotkeys
        // 同一组合只能属于一个动作：抢过来，原动作置空。
        for (other, existing) in keys where other != action && existing == combo { keys[other] = .some(nil) }
        keys[action] = combo
        recordingAction = nil
        if let recordMonitor { NSEvent.removeMonitor(recordMonitor) }
        recordMonitor = nil
        AppSettings.shared.hotkeys = keys
        reregister(keys)
        return true
    }

    private func carbonModifiers(_ flags: NSEvent.ModifierFlags) -> UInt32 {
        var result: UInt32 = 0
        if flags.contains(.command) { result |= UInt32(cmdKey) }
        if flags.contains(.shift) { result |= UInt32(shiftKey) }
        if flags.contains(.option) { result |= UInt32(optionKey) }
        if flags.contains(.control) { result |= UInt32(controlKey) }
        return result
    }

    // MARK: - 显示

    static func displayString(_ combo: KeyCombo) -> String {
        var s = ""
        if combo.modifiers & UInt32(controlKey) != 0 { s += "⌃" }
        if combo.modifiers & UInt32(optionKey) != 0 { s += "⌥" }
        if combo.modifiers & UInt32(shiftKey) != 0 { s += "⇧" }
        if combo.modifiers & UInt32(cmdKey) != 0 { s += "⌘" }
        return s + (keyNames[Int(combo.keyCode)] ?? "#\(combo.keyCode)")
    }

    private static let keyNames: [Int: String] = {
        var names: [Int: String] = [
            kVK_ANSI_A: "A", kVK_ANSI_B: "B", kVK_ANSI_C: "C", kVK_ANSI_D: "D", kVK_ANSI_E: "E",
            kVK_ANSI_F: "F", kVK_ANSI_G: "G", kVK_ANSI_H: "H", kVK_ANSI_I: "I", kVK_ANSI_J: "J",
            kVK_ANSI_K: "K", kVK_ANSI_L: "L", kVK_ANSI_M: "M", kVK_ANSI_N: "N", kVK_ANSI_O: "O",
            kVK_ANSI_P: "P", kVK_ANSI_Q: "Q", kVK_ANSI_R: "R", kVK_ANSI_S: "S", kVK_ANSI_T: "T",
            kVK_ANSI_U: "U", kVK_ANSI_V: "V", kVK_ANSI_W: "W", kVK_ANSI_X: "X", kVK_ANSI_Y: "Y",
            kVK_ANSI_Z: "Z",
            kVK_ANSI_0: "0", kVK_ANSI_1: "1", kVK_ANSI_2: "2", kVK_ANSI_3: "3", kVK_ANSI_4: "4",
            kVK_ANSI_5: "5", kVK_ANSI_6: "6", kVK_ANSI_7: "7", kVK_ANSI_8: "8", kVK_ANSI_9: "9",
            kVK_ANSI_Minus: "-", kVK_ANSI_Equal: "=", kVK_ANSI_LeftBracket: "[", kVK_ANSI_RightBracket: "]",
            kVK_ANSI_Semicolon: ";", kVK_ANSI_Quote: "'", kVK_ANSI_Comma: ",", kVK_ANSI_Period: ".",
            kVK_ANSI_Slash: "/", kVK_ANSI_Backslash: "\\", kVK_ANSI_Grave: "`",
            kVK_Return: "↩", kVK_Tab: "⇥", kVK_Space: "Space", kVK_Delete: "⌫", kVK_Escape: "Esc",
            kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
            kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
        ]
        let fKeys = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12]
        for (i, key) in fKeys.enumerated() { names[key] = "F\(i + 1)" }
        return names
    }()
}
