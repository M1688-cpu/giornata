import AppKit
import ApplicationServices
import os

/// 窗口事件。全部在主线程投递。
enum WindowEvent {
    case created(AXWindow)
    case destroyed(WindowID)
    case moved(WindowID)
    case resized(WindowID)
    case minimized(WindowID)
    case deminimized(WindowID)
    case focusChanged(pid_t)
    case appHidden(pid_t)
    case appShown(pid_t)
    case appLaunched(pid_t)
    case appTerminated(pid_t)
    case spaceChanged
}

/// 监听所有普通 App 的窗口：每个 App 一个 AXObserver。
///
/// - App 级通知（新窗口、焦点变化、隐藏/显示）注册在 App 元素上。
/// - 窗口级通知（关闭、移动、缩放、最小化）注册在每个窗口元素上，refcon 里塞 WindowID，
///   这样窗口销毁后（`_AXUIElementGetWindow` 已失效）也知道是谁。
final class WindowObserver {
    static let shared = WindowObserver()

    var onEvent: ((WindowEvent) -> Void)?

    private var observers: [pid_t: AXObserver] = [:]
    private var observedWindows: [pid_t: Set<WindowID>] = [:]
    private var workspaceTokens: [NSObjectProtocol] = []
    private let log = Logger(subsystem: "com.fusuma.app", category: "observer")

    private static let appNotifications = [
        kAXWindowCreatedNotification, kAXFocusedWindowChangedNotification,
        kAXApplicationHiddenNotification, kAXApplicationShownNotification,
    ]
    private static let windowNotifications = [
        kAXUIElementDestroyedNotification, kAXWindowMovedNotification, kAXWindowResizedNotification,
        kAXWindowMiniaturizedNotification, kAXWindowDeminiaturizedNotification,
    ]

    private init() {}

    func start() {
        guard workspaceTokens.isEmpty else { return }
        let center = NSWorkspace.shared.notificationCenter
        workspaceTokens = [
            center.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] note in
                guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
                // 刚启动的 App 可能还没准备好 AX，多试几次。原生 App（系统设置、App Store）
                // 往往在注册 AXObserver 之前就建好了窗口，收不到 WindowCreated，
                // 所以每次都发 appLaunched，让控制器按桌面实际情况补收。
                for delay in [0.3, 1.0, 2.5] {
                    DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                        self?.observe(app)
                        self?.onEvent?(.appLaunched(app.processIdentifier))
                    }
                }
            },
            center.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] note in
                guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
                self?.forget(app.processIdentifier)
                self?.onEvent?(.appTerminated(app.processIdentifier))
            },
            center.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
                guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
                self?.onEvent?(.focusChanged(app.processIdentifier))
            },
            center.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
                self?.onEvent?(.spaceChanged)
            },
        ]
        for app in NSWorkspace.shared.runningApplications { observe(app) }
    }

    /// 可平铺的 App：普通 App，且不是自己。
    static func isCandidate(_ app: NSRunningApplication) -> Bool {
        app.activationPolicy == .regular && app.processIdentifier != getpid() && !app.isTerminated
    }

    /// 这个 App 当前所有窗口（AX 顺序大致是前到后）。
    func windows(of pid: pid_t) -> [AXWindow] {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.5)
        return app.elements(kAXWindowsAttribute).compactMap { AXWindow(element: $0, pid: pid) }
    }

    func focusedWindow(of pid: pid_t) -> AXWindow? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.5)
        return app.element(kAXFocusedWindowAttribute).flatMap { AXWindow(element: $0, pid: pid) }
    }

    func observe(_ app: NSRunningApplication) {
        let pid = app.processIdentifier
        guard Self.isCandidate(app), observers[pid] == nil else { return }
        var observer: AXObserver?
        guard AXObserverCreate(pid, Self.callback, &observer) == .success, let observer else { return }
        let appElement = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(appElement, 0.5)
        var anySucceeded = false
        for name in Self.appNotifications {
            if AXObserverAddNotification(observer, appElement, name as CFString, nil) == .success { anySucceeded = true }
        }
        // App 还没就绪（常见于刚启动）：不登记，等下一次重试。
        guard anySucceeded else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        observers[pid] = observer
        for window in windows(of: pid) { watch(window) }
    }

    /// 给一个窗口注册窗口级通知（幂等）。
    func watch(_ window: AXWindow) {
        guard let observer = observers[window.pid],
              observedWindows[window.pid, default: []].insert(window.id).inserted else { return }
        let refcon = UnsafeMutableRawPointer(bitPattern: UInt(window.id))
        for name in Self.windowNotifications {
            AXObserverAddNotification(observer, window.element, name as CFString, refcon)
        }
    }

    private func forget(_ pid: pid_t) {
        if let observer = observers.removeValue(forKey: pid) {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        }
        observedWindows[pid] = nil
    }

    // MARK: - 回调

    private static let callback: AXObserverCallback = { _, element, notification, refcon in
        WindowObserver.shared.handle(element: element, name: notification as String, refcon: refcon)
    }

    private func handle(element: AXUIElement, name: String, refcon: UnsafeMutableRawPointer?) {
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        let windowID = refcon.map { WindowID(UInt(bitPattern: $0)) }

        switch name {
        case kAXWindowCreatedNotification:
            guard let window = AXWindow(element: element, pid: pid) else { return }
            watch(window)
            onEvent?(.created(window))
        case kAXFocusedWindowChangedNotification:
            onEvent?(.focusChanged(pid))
        case kAXApplicationHiddenNotification:
            onEvent?(.appHidden(pid))
        case kAXApplicationShownNotification:
            onEvent?(.appShown(pid))
        case kAXUIElementDestroyedNotification:
            guard let windowID else { return }
            observedWindows[pid]?.remove(windowID)
            onEvent?(.destroyed(windowID))
        case kAXWindowMovedNotification:
            if let windowID { onEvent?(.moved(windowID)) }
        case kAXWindowResizedNotification:
            if let windowID { onEvent?(.resized(windowID)) }
        case kAXWindowMiniaturizedNotification:
            if let windowID { onEvent?(.minimized(windowID)) }
        case kAXWindowDeminiaturizedNotification:
            if let windowID { onEvent?(.deminimized(windowID)) }
        default:
            break
        }
    }
}
