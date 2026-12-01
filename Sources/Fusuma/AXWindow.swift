import AppKit
import ApplicationServices

/// 私有接口：用 dlsym 运行时加载，拿不到就降级（MoniSwitch 的 PrivateAPI 做法）。
enum PrivateAPI {
    /// `_AXUIElementGetWindow`：AX 窗口元素 → CGWindowID。yabai、Rectangle、AeroSpace 都在用。
    typealias GetWindowFn = @convention(c) (AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError
    static let axGetWindow: GetWindowFn? = {
        guard let handle = dlopen("/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices", RTLD_LAZY),
              let sym = dlsym(handle, "_AXUIElementGetWindow") else { return nil }
        return unsafeBitCast(sym, to: GetWindowFn.self)
    }()
}

/// 辅助功能权限。菜单栏 App 收不到授权变化回调，靠 AppDelegate 每 2 秒轮询。
enum AccessibilityPermission {
    static var isGranted: Bool { AXIsProcessTrusted() }

    @discardableResult
    static func request() -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    static func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
}

/// 一个 AX 窗口元素的轻量封装。坐标都是 AX 坐标系（主屏左上角为原点，y 向下）。
struct AXWindow {
    let element: AXUIElement
    let pid: pid_t
    let id: WindowID

    init?(element: AXUIElement, pid: pid_t) {
        var wid: CGWindowID = 0
        guard let getWindow = PrivateAPI.axGetWindow,
              getWindow(element, &wid) == .success, wid != 0 else { return nil }
        self.element = element
        self.pid = pid
        self.id = wid
    }

    // MARK: - 读取

    var role: String? { element.string(kAXRoleAttribute) }
    var subrole: String? { element.string(kAXSubroleAttribute) }
    var isMinimized: Bool { element.bool(kAXMinimizedAttribute) ?? false }
    var isFullScreen: Bool { element.bool("AXFullScreen") ?? false }
    var isModal: Bool { element.bool(kAXModalAttribute) ?? false }
    var canResize: Bool { element.isSettable(kAXSizeAttribute) }
    var canMove: Bool { element.isSettable(kAXPositionAttribute) }
    var hasCloseButton: Bool { element.copy(kAXCloseButtonAttribute) != nil }

    var frame: CGRect? {
        guard let origin = element.point(kAXPositionAttribute),
              let size = element.size(kAXSizeAttribute) else { return nil }
        return CGRect(origin: origin, size: size)
    }

    // MARK: - 写入

    /// 设置位置和大小。先关掉 App 的 AXEnhancedUserInterface（开着时某些 App 会做动画，
    /// 导致尺寸写入被吞），写完再恢复。顺序：先尺寸、再位置、再尺寸——跨屏移动时
    /// 目标屏放不下原尺寸会被系统夹住，第二次写尺寸兜底。
    func setFrame(_ rect: CGRect) {
        let app = AXUIElementCreateApplication(pid)
        let enhanced = app.bool("AXEnhancedUserInterface") ?? false
        if enhanced { AXUIElementSetAttributeValue(app, "AXEnhancedUserInterface" as CFString, kCFBooleanFalse) }
        element.setSize(rect.size)
        element.setPoint(rect.origin)
        element.setSize(rect.size)
        if enhanced { AXUIElementSetAttributeValue(app, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue) }
    }

    func raise() {
        AXUIElementPerformAction(element, kAXRaiseAction as CFString)
    }

    /// 把窗口带到最前：先 raise 窗口，再激活所属 App。
    func focus() {
        raise()
        AXUIElementSetAttributeValue(element, kAXMainAttribute as CFString, kCFBooleanTrue)
        NSRunningApplication(processIdentifier: pid)?.activate()
    }
}

extension AXUIElement {
    func copy(_ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(self, attribute as CFString, &value) == .success else { return nil }
        return value
    }

    func string(_ attribute: String) -> String? { copy(attribute) as? String }
    func bool(_ attribute: String) -> Bool? { (copy(attribute) as? NSNumber)?.boolValue }

    func elements(_ attribute: String) -> [AXUIElement] {
        (copy(attribute) as? [AnyObject])?.map { $0 as! AXUIElement } ?? []
    }

    func element(_ attribute: String) -> AXUIElement? {
        guard let value = copy(attribute), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    func isSettable(_ attribute: String) -> Bool {
        var settable = DarwinBoolean(false)
        return AXUIElementIsAttributeSettable(self, attribute as CFString, &settable) == .success && settable.boolValue
    }

    func point(_ attribute: String) -> CGPoint? {
        guard let value = copy(attribute), CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero
        return AXValueGetValue(value as! AXValue, .cgPoint, &point) ? point : nil
    }

    func size(_ attribute: String) -> CGSize? {
        guard let value = copy(attribute), CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var size = CGSize.zero
        return AXValueGetValue(value as! AXValue, .cgSize, &size) ? size : nil
    }

    func setPoint(_ point: CGPoint) {
        var p = point
        if let value = AXValueCreate(.cgPoint, &p) {
            AXUIElementSetAttributeValue(self, kAXPositionAttribute as CFString, value)
        }
    }

    func setSize(_ size: CGSize) {
        var s = size
        if let value = AXValueCreate(.cgSize, &s) {
            AXUIElementSetAttributeValue(self, kAXSizeAttribute as CFString, value)
        }
    }
}

/// AX 坐标（左上原点）与 AppKit 坐标（主屏左下原点）互转。
enum ScreenGeometry {
    static var primaryHeight: CGFloat { NSScreen.screens.first?.frame.height ?? 0 }

    static func axRect(fromAppKit rect: CGRect) -> CGRect {
        CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    static func appKitRect(fromAX rect: CGRect) -> CGRect {
        CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    static func appKitPoint(fromAX p: CGPoint) -> CGPoint { CGPoint(x: p.x, y: primaryHeight - p.y) }
    static func axPoint(fromAppKit p: CGPoint) -> CGPoint { CGPoint(x: p.x, y: primaryHeight - p.y) }

    /// 屏幕的可用区域（去掉菜单栏和程序坞），AX 坐标。
    static func usableAXRect(of screen: NSScreen) -> CGRect { axRect(fromAppKit: screen.visibleFrame) }

    /// 屏幕的稳定标识（显示器 UUID，拿不到时用名字）。
    static func key(for screen: NSScreen) -> String {
        if let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
           let uuid = CGDisplayCreateUUIDFromDisplayID(number.uint32Value)?.takeRetainedValue() {
            return CFUUIDCreateString(nil, uuid) as String
        }
        return screen.localizedName
    }
}
