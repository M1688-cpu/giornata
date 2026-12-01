import AppKit
import Combine
import os

/// 面板展示用的只读快照。
struct WindowInfo: Identifiable, Equatable {
    let id: WindowID
    let pid: pid_t
    let appName: String
    let isFront: Bool
}

struct ScreenSnapshot: Identifiable, Equatable {
    let id: String          // 屏幕标识
    let name: String
    let layout: LayoutKind
    let capacity: Int
    let maxCapacity: Int
    let tiles: [[WindowInfo]]
    var windowCount: Int { tiles.reduce(0) { $0 + $1.count } }
}

/// 自动平铺的大脑：把窗口事件折算进每块屏幕的 `ScreenTiling`，再把格子 frame 写回窗口。
///
/// 防自激：每次写 frame 后读回实际 frame 存成「期望值」。之后收到 Moved/Resized，
/// 如果当前 frame 仍等于期望值就是自己引起的，忽略；不等则视为用户拖动，交给拖动吸附处理。
/// App 拒绝缩到格子大小时，读回的实际 frame 就是新的期望值，不会反复拉扯。
final class TilingController: ObservableObject {
    static let shared = TilingController()

    @Published private(set) var snapshots: [ScreenSnapshot] = []
    @Published private(set) var isStageManagerOn = false
    @Published private(set) var isRunning = false

    private let settings = AppSettings.shared
    private let observer = WindowObserver.shared
    private var screens: [String: ScreenTiling] = [:]
    private var windows: [WindowID: AXWindow] = [:]
    private var floating: Set<WindowID> = []
    /// 被最小化或所属 App 被隐藏的窗口：它们回来时重新入列。
    private var parked: Set<WindowID> = []
    /// 缩不进格子而被自动浮动的窗口。不进 `floating`：换布局或重排时会再试一次。
    private var autoFloated: Set<WindowID> = []
    private var minimumSizes = MinimumSizeStore.load()
    private var expected: [WindowID: CGRect] = [:]
    private var lastFocused: WindowID?
    private var pendingApply: Set<String> = []
    private var applyScheduled = false
    private var cancellables: Set<AnyCancellable> = []
    private let log = Logger(subsystem: "com.fusuma.app", category: "tiling")

    let drag = DragSnapController()
    let grips = StackGripController()

    private init() {}

    var isActive: Bool { isRunning && settings.tilingEnabled && !isStageManagerOn }

    // MARK: - 生命周期

    func start() {
        guard !isRunning, AccessibilityPermission.isGranted else { return }
        isRunning = true
        observer.onEvent = { [weak self] in self?.handle($0) }
        observer.start()
        drag.controller = self
        grips.controller = self

        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)

        settings.$tilingEnabled.dropFirst().removeDuplicates()
            .sink { [weak self] enabled in DispatchQueue.main.async { enabled ? self?.retileAll() : self?.pause() } }
            .store(in: &cancellables)
        Publishers.CombineLatest(settings.$gap.removeDuplicates(), settings.$mainRatio.removeDuplicates())
            .dropFirst()
            .sink { [weak self] _ in DispatchQueue.main.async { self?.applyAll() } }
            .store(in: &cancellables)
        settings.$floatingBundleIDs.dropFirst()
            .sink { [weak self] _ in DispatchQueue.main.async { self?.retileAll() } }
            .store(in: &cancellables)

        refreshStageManager()
        retileAll()
    }

    /// 权限看门狗每 2 秒调用一次：顺带检查台前调度。
    func tick() {
        if !isRunning { start(); return }
        let wasOn = isStageManagerOn
        refreshStageManager()
        if wasOn && !isStageManagerOn { retileAll() }
        if !wasOn && isStageManagerOn { pause() }
    }

    private func refreshStageManager() {
        let value = CFPreferencesCopyAppValue("GloballyEnabled" as CFString, "com.apple.WindowManager" as CFString)
        isStageManagerOn = (value as? Bool) ?? false
    }

    private func pause() {
        grips.update(tiles: [])
        drag.cancel()
        publish()
    }

    // MARK: - 全量重建

    /// 从头扫描所有窗口，按前后层次重新入列（最前面的窗口进主格）。
    func retileAll() {
        guard isRunning else { return }
        screens.removeAll()
        windows.removeAll()
        expected.removeAll()
        parked.removeAll()
        autoFloated.removeAll()
        guard isActive else { publish(); return }
        for (_, window) in visibleCandidates().reversed() {
            insert(window, focusedTile: nil)
        }
        applyAll()
    }

    /// 当前桌面上可见、可平铺的窗口，按前到后排序。
    private func visibleCandidates() -> [(Int, AXWindow)] {
        let order = Self.onScreenOrder()
        var result: [(Int, AXWindow)] = []
        for app in NSWorkspace.shared.runningApplications where WindowObserver.isCandidate(app) && !app.isHidden {
            observer.observe(app)
            for window in observer.windows(of: app.processIdentifier) {
                guard let z = order[window.id], shouldTile(window, app: app) else { continue }
                observer.watch(window)
                result.append((z, window))
            }
        }
        return result.sorted { $0.0 < $1.0 }
    }

    /// CGWindowList 的前后顺序：WindowID → 序号（0 最前）。只含当前桌面上显示的窗口。
    private static func onScreenOrder() -> [WindowID: Int] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return [:] }
        var order: [WindowID: Int] = [:]
        for (i, info) in list.enumerated() where (info[kCGWindowLayer as String] as? Int) == 0 {
            if let id = info[kCGWindowNumber as String] as? WindowID { order[id] = i }
        }
        return order
    }

    // MARK: - 过滤

    private func shouldTile(_ window: AXWindow, app: NSRunningApplication? = nil) -> Bool {
        guard !floating.contains(window.id) else { return false }
        let app = app ?? NSRunningApplication(processIdentifier: window.pid)
        if let bundle = app?.bundleIdentifier, settings.floatingBundleIDs.contains(bundle) { return false }
        return window.role == kAXWindowRole
            && window.subrole == kAXStandardWindowSubrole
            && !window.isMinimized && !window.isFullScreen && !window.isModal
            && window.canMove && window.canResize
    }

    // MARK: - 事件

    private func handle(_ event: WindowEvent) {
        guard isActive else {
            if case .spaceChanged = event { publish() }
            return
        }
        switch event {
        case .created(let window):
            // 新窗口刚创建时 subrole 等属性可能还没就绪，稍等再判断。
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in self?.adopt(window, retries: 3) }
        case .destroyed(let id):
            autoFloated.remove(id)
            remove(id)
        case .minimized(let id):
            if remove(id) { parked.insert(id) }
        case .deminimized(let id):
            if parked.remove(id) != nil, let window = observer.windows(of: pidOf(id) ?? 0).first(where: { $0.id == id }) {
                adopt(window, retries: 0)
            } else {
                reconcile()
            }
        case .moved(let id), .resized(let id):
            userMayHaveMoved(id)
        case .focusChanged(let pid):
            if let focused = observer.focusedWindow(of: pid) {
                lastFocused = focused.id
                if let (key, t) = locate(focused.id), screens[key]!.tiles[t].front != focused.id {
                    // 用户点了叠在后面的窗口：它成为这一格的最前。
                    screens[key]!.bringToFront(focused.id)
                    publish()
                    grips.update(tiles: gripTiles())
                }
            }
        case .appHidden(let pid):
            for id in windows.values.filter({ $0.pid == pid }).map(\.id) where remove(id) { parked.insert(id) }
        case .appShown, .appLaunched, .spaceChanged:
            reconcile()
        case .appTerminated(let pid):
            for id in windows.values.filter({ $0.pid == pid }).map(\.id) { remove(id) }
        }
    }

    private func pidOf(_ id: WindowID) -> pid_t? { windows[id]?.pid }

    private func adopt(_ window: AXWindow, retries: Int) {
        guard isActive, windows[window.id] == nil else { return }
        if shouldTile(window) {
            insert(window, focusedTile: focusedTile(onScreenOf: window))
            scheduleApply(for: screenKey(containing: window.frame))
        } else if retries > 0, window.subrole == nil || window.subrole == kAXUnknownSubrole {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in self?.adopt(window, retries: retries - 1) }
        }
    }

    /// 让模型与当前桌面上实际可见的窗口一致：不可见的移出，新出现的加入。保留已有顺序。
    func reconcile() {
        guard isActive else { return }
        let visible = visibleCandidates()
        let visibleIDs = Set(visible.map(\.1.id))
        for id in Array(windows.keys) where !visibleIDs.contains(id) { remove(id, apply: false) }
        for (_, window) in visible.reversed() where windows[window.id] == nil && !autoFloated.contains(window.id) {
            insert(window, focusedTile: nil)
        }
        applyAll()
    }

    // MARK: - 模型操作

    private func insert(_ window: AXWindow, focusedTile: Int?) {
        let key = screenKey(containing: window.frame)
        windows[window.id] = window
        var model = screens[key] ?? newModel(for: key)
        model.insert(window.id, focusedTile: focusedTile)
        screens[key] = model
    }

    @discardableResult
    private func remove(_ id: WindowID, apply: Bool = true) -> Bool {
        guard windows.removeValue(forKey: id) != nil else { return false }
        expected[id] = nil
        if lastFocused == id { lastFocused = nil }
        if let (key, _) = locate(id) {
            screens[key]!.remove(id)
            if apply { scheduleApply(for: key) }
        }
        return true
    }

    private func newModel(for key: String) -> ScreenTiling {
        let config = settings.config(forScreen: key)
        var model = ScreenTiling(layout: config.layout, capacity: config.capacity)
        model.setCapacity(min(config.capacity, maxCapacity(for: key, layout: config.layout)))
        return model
    }

    func locate(_ id: WindowID) -> (String, Int)? {
        for (key, model) in screens { if let t = model.tile(of: id) { return (key, t) } }
        return nil
    }

    private func focusedTile(onScreenOf window: AXWindow) -> Int? {
        guard let focused = lastFocused, let (key, t) = locate(focused),
              key == screenKey(containing: window.frame) else { return nil }
        return t
    }

    // MARK: - 屏幕

    func screen(for key: String) -> NSScreen? {
        NSScreen.screens.first { ScreenGeometry.key(for: $0) == key }
    }

    /// 窗口中心所在的屏幕；找不到就用主屏。
    func screenKey(containing axFrame: CGRect?) -> String {
        let screens = NSScreen.screens
        if let frame = axFrame {
            let center = ScreenGeometry.appKitPoint(fromAX: CGPoint(x: frame.midX, y: frame.midY))
            if let screen = screens.first(where: { $0.frame.contains(center) }) {
                return ScreenGeometry.key(for: screen)
            }
        }
        return screens.first.map(ScreenGeometry.key(for:)) ?? "main"
    }

    func screenKey(atAX point: CGPoint) -> String? {
        let p = ScreenGeometry.appKitPoint(fromAX: point)
        return NSScreen.screens.first { $0.frame.contains(p) }.map(ScreenGeometry.key(for:))
    }

    private func maxCapacity(for key: String, layout: LayoutKind) -> Int {
        guard let screen = screen(for: key) else { return AppSettings.capacityRange.upperBound }
        let fit = LayoutEngine.maxTiles(kind: layout, in: ScreenGeometry.usableAXRect(of: screen),
                                        minTileSize: CGSize(width: 400, height: 280))
        return min(fit, AppSettings.capacityRange.upperBound)
    }

    @objc private func screensChanged() {
        // 屏幕插拔或分辨率变化：窗口按当前位置重新分配到屏幕。
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.retileAll() }
    }

    // MARK: - 写回窗口

    func tileFrames(for key: String) -> [CGRect] {
        guard let model = screens[key], let screen = screen(for: key) else { return [] }
        return LayoutEngine.frames(kind: model.layout, count: model.tiles.count,
                                   in: ScreenGeometry.usableAXRect(of: screen),
                                   mainRatio: settings.mainRatio, gap: settings.gap)
    }

    private func scheduleApply(for key: String) {
        pendingApply.insert(key)
        guard !applyScheduled else { return }
        applyScheduled = true
        // 合并同一轮里的多次变化（例如 App 一次关掉好几个窗口）。
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) { [weak self] in
            guard let self else { return }
            self.applyScheduled = false
            let keys = self.pendingApply
            self.pendingApply.removeAll()
            for key in keys { self.apply(key) }
            self.afterApply()
        }
    }

    func applyAll() {
        guard isActive else { publish(); return }
        for key in screens.keys { apply(key) }
        afterApply()
    }

    private func apply(_ key: String) {
        // 每轮只处理一个放不下的窗口：叠走或浮动后格子数变了，frame 也跟着变，要重新排。
        // 换进来的窗口也可能放不下（还没学过它的最小尺寸），但每次放不下都会学到新尺寸，
        // 轮数有限；上限给窗口数的两倍，防止意外死循环。
        for _ in 0...(2 * (screens[key]?.windowCount ?? 0)) {
            guard let misfit = applyOnce(key).first else { return }
            resolveMisfit(misfit, screenKey: key)
        }
    }

    /// 放不下的窗口叠进放得下的格子：优先主格，否则面积最大的；哪格都放不下才浮动。
    private func resolveMisfit(_ window: AXWindow, screenKey key: String) {
        let frames = tileFrames(for: key)
        let own = screens[key]?.tile(of: window.id)
        let bundle = bundleID(of: window)
        let candidates = frames.indices.filter { $0 != own && minimumSizes.fits(bundle, in: frames[$0].size) }
        let target = candidates.contains(0) ? 0
            : candidates.max { frames[$0].width * frames[$0].height < frames[$1].width * frames[$1].height }
        if let target {
            // 腾出来的格子由叠里放得下的窗口顶上，格子数不变。
            let ownSize = own.map { frames[$0].size }
            screens[key]!.moveOnto(window.id, tile: target, makeFront: window.id == lastFocused) { id in
                guard let size = ownSize, let other = self.windows[id] else { return false }
                return self.minimumSizes.fits(self.bundleID(of: other), in: size)
            }
            log.info("misfit \(window.id) → tile \(target)")
        } else {
            log.info("misfit \(window.id) floats")
            floatMisfit(window, screenKey: key)
        }
    }

    /// 写一轮 frame，返回缩不进自己格子的窗口。
    private func applyOnce(_ key: String) -> [AXWindow] {
        guard isActive, let model = screens[key] else { return [] }
        let frames = tileFrames(for: key)
        var misfits: [AXWindow] = []
        for (tile, frame) in zip(model.tiles, frames) {
            for id in tile.windows {
                guard let window = windows[id] else { continue }
                let bundle = bundleID(of: window)
                // 已知放不下：不写 frame，免得窗口先被拉扯一下。
                guard minimumSizes.fits(bundle, in: frame.size) else {
                    misfits.append(window)
                    continue
                }
                if let current = window.frame, current.isClose(to: frame) {
                    expected[id] = current
                    continue
                }
                window.setFrame(frame)
                let actual = window.frame ?? frame
                expected[id] = actual
                if !minimumSizes.learn(bundle, requested: frame.size, actual: actual.size) {
                    minimumSizes.save()
                    misfits.append(window)
                }
            }
        }
        return misfits
    }

    /// 放不下的窗口：移出布局，按自身尺寸居中浮动。
    private func floatMisfit(_ window: AXWindow, screenKey key: String) {
        screens[key]?.remove(window.id)
        windows[window.id] = nil
        expected[window.id] = nil
        autoFloated.insert(window.id)
        guard let screen = screen(for: key), let size = window.frame?.size else { return }
        let area = ScreenGeometry.usableAXRect(of: screen)
        let origin = CGPoint(x: area.midX - size.width / 2, y: max(area.minY, area.midY - size.height / 2))
        window.setFrame(CGRect(origin: origin, size: size).integral)
        window.raise()
    }

    private func bundleID(of window: AXWindow) -> String? {
        NSRunningApplication(processIdentifier: window.pid)?.bundleIdentifier
    }

    private func afterApply() {
        publish()
        grips.update(tiles: gripTiles())
    }

    /// 自己引起的移动直接忽略；否则交给拖动吸附。
    private func userMayHaveMoved(_ id: WindowID) {
        guard let window = windows[id], let current = window.frame else { return }
        if let want = expected[id], current.isClose(to: want) { return }
        drag.windowMoved(id)
    }

    // MARK: - 给拖动吸附、把手、面板和快捷键用的操作

    func window(_ id: WindowID) -> AXWindow? { windows[id] }

    /// 拖动结束：落在某个格子上就叠到那一格最上面，只动被拖的这一个窗口；否则吸回原位。
    func finishDrag(_ id: WindowID, dropAt point: CGPoint) {
        guard let (fromKey, fromTile) = locate(id) else { return }
        log.info("drag \(id) from tile \(fromTile) drop \(point.x),\(point.y)")
        if let toKey = screenKey(atAX: point) {
            let frames = tileFrames(for: toKey)
            if let toTile = LayoutEngine.tileIndex(at: point, in: frames) {
                if toKey == fromKey {
                    // 原格子空出来时，从叠里找一个放得下的窗口顶上，格子数不变。
                    let fromSize = tileFrames(for: fromKey)[fromTile].size
                    screens[fromKey]!.moveOnto(id, tile: toTile, makeFront: true) { other in
                        guard let window = self.windows[other] else { return false }
                        return self.minimumSizes.fits(self.bundleID(of: window), in: fromSize)
                    }
                } else {
                    // 跨屏：从原屏移走（原屏照常补位），叠到目标屏落点那一格最上面。
                    screens[fromKey]!.remove(id)
                    var target = screens[toKey] ?? newModel(for: toKey)
                    if target.tiles.isEmpty {
                        target.insert(id, focusedTile: nil)
                    } else {
                        target.moveOnto(id, tile: toTile, makeFront: true)
                    }
                    screens[toKey] = target
                }
                applyAll()
                windows[id]?.raise()
                return
            } else if toKey != fromKey, screens[toKey]?.tiles.isEmpty ?? true {
                // 拖到另一块空屏上。
                screens[fromKey]!.remove(id)
                var target = screens[toKey] ?? newModel(for: toKey)
                target.insert(id, focusedTile: nil)
                screens[toKey] = target
            }
        }
        applyAll()
    }

    func bringToFront(_ id: WindowID) {
        guard let (key, _) = locate(id), let window = windows[id] else { return }
        screens[key]!.bringToFront(id)
        window.focus()
        lastFocused = id
        afterApply()
    }

    func setLayout(_ layout: LayoutKind, screen key: String) {
        var model = screens[key] ?? newModel(for: key)
        model.layout = layout
        let wanted = settings.config(forScreen: key).capacity
        model.setCapacity(min(wanted, maxCapacity(for: key, layout: layout)))
        screens[key] = model
        settings.setConfig(ScreenConfig(layout: layout, capacity: wanted), forScreen: key)
        readoptAutoFloated()
    }

    func setCapacity(_ capacity: Int, screen key: String) {
        var model = screens[key] ?? newModel(for: key)
        let clamped = min(max(capacity, 1), maxCapacity(for: key, layout: model.layout))
        model.setCapacity(clamped)
        screens[key] = model
        settings.setConfig(ScreenConfig(layout: model.layout, capacity: clamped), forScreen: key)
        readoptAutoFloated()
    }

    /// 格子变大了，之前放不下的窗口也许放得下了：放回布局再排（仍放不下会再浮动，且不会先被拉扯）。
    private func readoptAutoFloated() {
        let ids = autoFloated
        autoFloated.removeAll()
        guard !ids.isEmpty else { applyAll(); return }
        for app in NSWorkspace.shared.runningApplications where WindowObserver.isCandidate(app) {
            for window in observer.windows(of: app.processIdentifier) where ids.contains(window.id) && shouldTile(window) {
                insert(window, focusedTile: nil)
            }
        }
        applyAll()
    }

    /// 快捷键作用的目标：当前聚焦窗口；不在平铺里时用鼠标所在屏。
    private var activeWindow: WindowID? {
        if let app = NSWorkspace.shared.frontmostApplication,
           let focused = observer.focusedWindow(of: app.processIdentifier) {
            lastFocused = focused.id
            return focused.id
        }
        return lastFocused
    }

    private var activeScreenKey: String {
        if let id = activeWindow, let (key, _) = locate(id) { return key }
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { $0.frame.contains(mouse) }.map(ScreenGeometry.key(for:))
            ?? screenKey(containing: nil)
    }

    func perform(_ action: HotkeyAction) {
        log.info("perform \(action.rawValue, privacy: .public) active=\(self.isActive) window=\(String(describing: self.activeWindow), privacy: .public)")
        switch action {
        case .toggleTiling:
            settings.tilingEnabled.toggle()
            return
        case .retile:
            retileAll()
            return
        default:
            break
        }
        guard isActive else { return }
        switch action {
        case .layoutGrid: setLayout(.grid, screen: activeScreenKey)
        case .layoutColumns: setLayout(.columns, screen: activeScreenKey)
        case .layoutRows: setLayout(.rows, screen: activeScreenKey)
        case .layoutSide: setLayout(.side, screen: activeScreenKey)
        case .promote:
            guard let id = activeWindow, let (key, _) = locate(id) else { return }
            screens[key]!.promote(id)
            applyAll()
        case .nextInTile, .prevInTile:
            guard let id = activeWindow, let (key, t) = locate(id) else { return }
            screens[key]!.cycle(tile: t, by: action == .nextInTile ? 1 : -1)
            bringToFront(screens[key]!.tiles[t].front)
        case .swapLeft, .swapRight, .swapUp, .swapDown:
            guard let id = activeWindow, let (key, t) = locate(id) else { return }
            let direction: LayoutEngine.Direction = [.swapLeft: .left, .swapRight: .right, .swapUp: .up][action] ?? .down
            guard let other = LayoutEngine.neighbor(of: t, direction, in: tileFrames(for: key)) else { return }
            screens[key]!.swapTiles(t, other)
            applyAll()
        case .toggleFloat:
            toggleFloat()
        case .toggleTiling, .retile:
            break
        }
    }

    private func toggleFloat() {
        guard let app = NSWorkspace.shared.frontmostApplication,
              let window = observer.focusedWindow(of: app.processIdentifier) else { return }
        if floating.remove(window.id) != nil {
            adopt(window, retries: 0)
        } else {
            remove(window.id)
            floating.insert(window.id)
            // 浮动窗口缩到屏幕中间 60%，放在最前。
            if let screen = screen(for: screenKey(containing: window.frame)) {
                let area = ScreenGeometry.usableAXRect(of: screen)
                window.setFrame(area.insetBy(dx: area.width * 0.2, dy: area.height * 0.2).integral)
            }
            window.focus()
        }
    }

    // MARK: - 发布给 UI

    private func gripTiles() -> [StackGripController.TileInfo] {
        guard isActive else { return [] }
        var result: [StackGripController.TileInfo] = []
        for (key, model) in screens {
            let frames = tileFrames(for: key)
            for (index, (tile, frame)) in zip(model.tiles, frames).enumerated() where tile.windows.count > 1 {
                result.append(.init(screenKey: key, tileIndex: index, axFrame: frame,
                                    gap: CGFloat(settings.gap),
                                    windows: tile.windows.map { info(for: $0, front: tile.front) }))
            }
        }
        return result
    }

    private func info(for id: WindowID, front: WindowID) -> WindowInfo {
        let pid = windows[id]?.pid ?? 0
        let name = NSRunningApplication(processIdentifier: pid)?.localizedName ?? "?"
        return WindowInfo(id: id, pid: pid, appName: name, isFront: id == front)
    }

    func publish() {
        snapshots = NSScreen.screens.map { screen in
            let key = ScreenGeometry.key(for: screen)
            let config = settings.config(forScreen: key)
            let model = screens[key]
            return ScreenSnapshot(
                id: key, name: screen.localizedName,
                layout: model?.layout ?? config.layout,
                capacity: model?.capacity ?? config.capacity,
                maxCapacity: maxCapacity(for: key, layout: model?.layout ?? config.layout),
                tiles: (isActive ? model?.tiles ?? [] : []).map { tile in
                    tile.windows.map { info(for: $0, front: tile.front) }
                })
        }
    }
}

extension CGRect {
    func isClose(to other: CGRect, tolerance: CGFloat = 2) -> Bool {
        abs(minX - other.minX) <= tolerance && abs(minY - other.minY) <= tolerance
            && abs(width - other.width) <= tolerance && abs(height - other.height) <= tolerance
    }
}
