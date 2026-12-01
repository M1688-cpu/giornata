import AppKit
import SwiftUI

// MARK: - 浮层窗口基类

/// 不抢焦点、不进窗口循环的透明浮层。
class OverlayPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// 浮层位置都是算好的，可能伸进菜单栏那一条（把手的阴影留边就会）。
    /// 默认实现会把窗口整个推到菜单栏下面，内容和悬停区就对不上了。
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    init(clickThrough: Bool) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: true)
        level = .floating
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        ignoresMouseEvents = clickThrough
        collectionBehavior = [.ignoresCycle, .fullScreenNone]
    }
}


// MARK: - 拖动吸附

/// 用户拖动或缩放了一个已平铺的窗口：拖动期间高亮落点格子，松手后交换或吸回。
final class DragSnapController {
    weak var controller: TilingController?

    private var dragging: WindowID?
    private var startFrame: CGRect?
    private var sawMouseDown = false
    private var lastMove = Date.distantPast
    private var timer: Timer?
    private let highlight = OverlayPanel(clickThrough: true)

    init() {
        let view = NSHostingView(rootView: DropHighlightView())
        view.sizingOptions = []
        highlight.contentView = view
    }

    func windowMoved(_ id: WindowID) {
        lastMove = Date()
        guard dragging == nil else { return }
        dragging = id
        startFrame = controller?.window(id)?.frame
        sawMouseDown = Self.mouseIsDown
        let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func cancel() {
        timer?.invalidate()
        timer = nil
        dragging = nil
        highlight.orderOut(nil)
    }

    private static var mouseIsDown: Bool { NSEvent.pressedMouseButtons & 1 != 0 }

    private static var mouseAX: CGPoint { ScreenGeometry.axPoint(fromAppKit: NSEvent.mouseLocation) }

    private var isResize: Bool {
        guard let id = dragging, let start = startFrame, let now = controller?.window(id)?.frame else { return false }
        return abs(start.width - now.width) > 2 || abs(start.height - now.height) > 2
    }

    private func tick() {
        guard let id = dragging, let controller else { cancel(); return }
        // 只有移动开始那一刻鼠标就按着才算用户拖动。App 自己改尺寸期间用户恰好点了一下
        // 别处，不能当成拖放去交换格子。
        if sawMouseDown && Self.mouseIsDown {
            showHighlight(for: id, controller: controller)
            return
        }
        // 松手（或根本不是鼠标拖动，比如 App 自己改了大小）且安静了一小会儿。
        guard Date().timeIntervalSince(lastMove) > 0.12 else { return }
        let dropPoint = Self.mouseAX
        let swap = sawMouseDown && !isResize
        cancel()
        if swap {
            controller.finishDrag(id, dropAt: dropPoint)
        } else {
            controller.applyAll()
        }
    }

    private func showHighlight(for id: WindowID, controller: TilingController) {
        guard !isResize, let (fromKey, fromTile) = controller.locate(id) else {
            highlight.orderOut(nil)
            return
        }
        let point = Self.mouseAX
        guard let key = controller.screenKey(atAX: point) else { highlight.orderOut(nil); return }
        let frames = controller.tileFrames(for: key)
        guard let tile = LayoutEngine.tileIndex(at: point, in: frames),
              !(key == fromKey && tile == fromTile) else {
            highlight.orderOut(nil)
            return
        }
        highlight.setFrame(ScreenGeometry.appKitRect(fromAX: frames[tile]), display: true)
        highlight.orderFront(nil)
    }
}

private struct DropHighlightView: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(BrandColor.accent.opacity(0.18))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(BrandColor.accent.opacity(0.85), lineWidth: 3)
            }
            .padding(2)
    }
}

// MARK: - 叠放把手

/// 叠放把手的几何（AX 坐标，y 向下）。
/// 收起时是一排椭圆小泡，浮在格子顶边和上方菜单栏/窗口之间那条空隙的中线上；
/// 展开时前台小泡向下长成图标条：顶边与收起热区对齐，并完整包住收起热区，
/// 展开瞬间鼠标仍在命中区内，不会来回抖。
enum GripLayout {
    static let frontBubble = CGSize(width: 18, height: 7)
    static let backBubble = CGSize(width: 11, height: 5)
    static let bubbleSpacing: CGFloat = 4
    /// 小泡两侧额外的悬停命中余量。
    static let hoverMargin: CGFloat = 8
    static let collapsedHeight: CGFloat = 14
    /// 间距太小时按这个值放小泡，免得整排压进标题栏。
    static let minimumGap: CGFloat = 8
    static let backIconSize: CGFloat = 18
    static let frontIconSize: CGFloat = 26
    static let iconSpacing: CGFloat = 8
    static let barPadding: CGFloat = 12
    static let expandedHeight: CGFloat = 36
    /// 面板在图标条四周多留的透明边，给玻璃边缘和阴影留地方，不被窗口边界切掉。
    static let shadowMargin: CGFloat = 14

    static func bubbleSize(isFront: Bool) -> CGSize { isFront ? frontBubble : backBubble }

    static func iconSize(isFront: Bool) -> CGFloat { isFront ? frontIconSize : backIconSize }

    static func centerY(tile: CGRect, gap: CGFloat) -> CGFloat { tile.minY - max(gap, minimumGap) / 2 }

    /// 一个前台大图标加其余小图标。
    static func iconBarWidth(count: Int) -> CGFloat {
        let others = CGFloat(max(count - 1, 0))
        return frontIconSize + others * (backIconSize + iconSpacing) + barPadding * 2
    }

    static func collapsedRect(tile: CGRect, count: Int, gap: CGFloat) -> CGRect {
        let bubbles = frontBubble.width + CGFloat(max(count - 1, 0)) * (backBubble.width + bubbleSpacing)
        let width = bubbles + hoverMargin * 2
        return CGRect(x: tile.midX - width / 2, y: centerY(tile: tile, gap: gap) - collapsedHeight / 2,
                      width: width, height: collapsedHeight)
    }

    static func expandedRect(tile: CGRect, count: Int, gap: CGFloat) -> CGRect {
        let collapsed = collapsedRect(tile: tile, count: count, gap: gap)
        let width = max(iconBarWidth(count: count), collapsed.width)
        return CGRect(x: tile.midX - width / 2, y: collapsed.minY, width: width, height: expandedHeight)
    }

    /// 固定尺寸的浮层面板，以及面板内（左上原点，y 向下）收起/展开两种状态下各部件的位置。
    struct Geometry: Equatable {
        /// AX 全局坐标。
        let panel: CGRect
        let collapsedHover: CGRect
        let bar: CGRect
        let bubbles: [CGRect]
        let iconCenters: [CGPoint]

        init(tile: CGRect, gap: CGFloat, fronts: [Bool]) {
            let collapsed = GripLayout.collapsedRect(tile: tile, count: fronts.count, gap: gap)
            let expanded = GripLayout.expandedRect(tile: tile, count: fronts.count, gap: gap)
            let panel = collapsed.union(expanded)
                .insetBy(dx: -GripLayout.shadowMargin, dy: -GripLayout.shadowMargin).integral
            let toLocal = { (r: CGRect) in r.offsetBy(dx: -panel.minX, dy: -panel.minY) }
            self.panel = panel
            collapsedHover = toLocal(collapsed)
            bar = toLocal(expanded)

            let sizes = fronts.map(GripLayout.bubbleSize(isFront:))
            let rowWidth = sizes.reduce(0) { $0 + $1.width } + CGFloat(max(sizes.count - 1, 0)) * GripLayout.bubbleSpacing
            var x = collapsedHover.midX - rowWidth / 2
            var bubbles: [CGRect] = []
            for size in sizes {
                bubbles.append(CGRect(x: x, y: collapsedHover.midY - size.height / 2, width: size.width, height: size.height))
                x += size.width + GripLayout.bubbleSpacing
            }
            self.bubbles = bubbles

            let iconSizes = fronts.map(GripLayout.iconSize(isFront:))
            let iconsWidth = iconSizes.reduce(0, +) + CGFloat(max(iconSizes.count - 1, 0)) * GripLayout.iconSpacing
            var iconX = bar.midX - iconsWidth / 2
            var centers: [CGPoint] = []
            for size in iconSizes {
                centers.append(CGPoint(x: iconX + size / 2, y: bar.midY))
                iconX += size + GripLayout.iconSpacing
            }
            iconCenters = centers
        }
    }
}

final class GripModel: ObservableObject {
    @Published var windows: [WindowInfo] = []
    @Published var geometry: GripLayout.Geometry?
    @Published var expanded = false
}

/// 点一下就生效（不需要先激活窗口），并用自己的 activeAlways 跟踪区报告悬停，
/// 不依赖浮层成为 key window。面板比可见内容大（给阴影留边），所以跟踪区只覆盖 `hoverRect`。
final class GripHostingView<Content: View>: NSHostingView<Content> {
    var onHover: ((Bool) -> Void)?
    /// 悬停命中区，AppKit 全局坐标。
    var hoverRect: CGRect = .zero {
        didSet { if hoverRect != oldValue { updateTrackingAreas() } }
    }
    private var hoverArea: NSTrackingArea?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverArea { removeTrackingArea(hoverArea) }
        hoverArea = nil
        guard let window, !hoverRect.isEmpty else { return }
        let local = convert(window.convertFromScreen(hoverRect), from: nil)
        let area = NSTrackingArea(rect: local, options: [.mouseEnteredAndExited, .activeAlways],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        hoverArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        if event.trackingArea === hoverArea { onHover?(true) }
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        if event.trackingArea === hoverArea { onHover?(false) }
    }
}

/// 叠放了多个窗口的格子上方浮一排小泡（每个窗口一个，前台的大一些）；
/// 鼠标移上去展开成 App 图标条，点图标切到那个窗口，移开后收回。
final class StackGripController {
    struct TileInfo: Equatable {
        let screenKey: String
        let tileIndex: Int
        let axFrame: CGRect
        let gap: CGFloat
        let windows: [WindowInfo]
        var key: String { "\(screenKey)#\(tileIndex)" }
    }

    private final class Grip {
        let panel = OverlayPanel(clickThrough: false)
        let model = GripModel()
        var view: GripHostingView<GripView>?
        var info: TileInfo?
        var pendingCollapse: DispatchWorkItem?

        /// 面板尺寸只跟格子走，展开/收起不改 frame，动画全在 SwiftUI 里。
        func applyFrame() {
            guard let info else { return }
            let geometry = GripLayout.Geometry(tile: info.axFrame, gap: info.gap,
                                               fronts: info.windows.map(\.isFront))
            model.geometry = geometry
            panel.setFrame(ScreenGeometry.appKitRect(fromAX: geometry.panel), display: true)
            updateHoverRect()
        }

        /// 当前悬停命中区（AppKit 全局坐标）：收起时是那排小泡，展开时是图标条。
        var hoverRect: CGRect {
            guard let geometry = model.geometry else { return .zero }
            let local = model.expanded ? geometry.bar : geometry.collapsedHover
            return ScreenGeometry.appKitRect(fromAX: local.offsetBy(dx: geometry.panel.minX, dy: geometry.panel.minY))
        }

        func updateHoverRect() { view?.hoverRect = hoverRect }
    }

    weak var controller: TilingController?
    private var grips: [String: Grip] = [:]

    func update(tiles: [TileInfo]) {
        let wanted = Dictionary(uniqueKeysWithValues: tiles.map { ($0.key, $0) })
        for (key, grip) in grips where wanted[key] == nil {
            grip.pendingCollapse?.cancel()
            grip.panel.orderOut(nil)
            grips[key] = nil
        }
        for (key, info) in wanted {
            let grip = grips[key] ?? makeGrip(key: key)
            if grip.info == info { continue }
            grip.info = info
            grip.model.windows = info.windows
            grip.applyFrame()
            // 把手跟着格子挪走了，鼠标已不在上面时不会再收到移出事件，直接收起。
            if grip.model.expanded && !grip.hoverRect.contains(NSEvent.mouseLocation) {
                setExpanded(false, grip: grip)
            }
            grip.panel.orderFront(nil)
        }
    }

    private func makeGrip(key: String) -> Grip {
        let grip = Grip()
        let view = GripHostingView(rootView: GripView(
            model: grip.model,
            select: { [weak self] id in self?.controller?.bringToFront(id) }))
        view.sizingOptions = []
        view.onHover = { [weak self, weak grip] inside in
            guard let self, let grip else { return }
            self.hover(inside, grip: grip)
        }
        grip.panel.contentView = view
        grip.view = view
        grips[key] = grip
        return grip
    }

    private func hover(_ inside: Bool, grip: Grip) {
        grip.pendingCollapse?.cancel()
        grip.pendingCollapse = nil
        if inside {
            setExpanded(true, grip: grip)
        } else {
            let work = DispatchWorkItem { [weak self, weak grip] in
                guard let self, let grip else { return }
                self.setExpanded(false, grip: grip)
            }
            grip.pendingCollapse = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
        }
    }

    private func setExpanded(_ expanded: Bool, grip: Grip) {
        guard grip.model.expanded != expanded else { return }
        grip.model.expanded = expanded
        grip.updateHoverRect()
    }
}

/// 收起态是一排椭圆液态玻璃小泡（顺序同格内窗口，前台的泡更大）；展开时前台那颗泡
/// 向下、向两侧长成胶囊图标条，其余小泡挪到各自图标的位置被吞进去，随后图标淡入。
/// 面板尺寸固定，所有位置都取自 `GripLayout.Geometry`，只按 `expanded` 插值。
/// macOS 26+ 用系统玻璃（同一容器里的泡会互相融合），14/15 回退系统材质加细描边。
private struct GripView: View {
    @ObservedObject var model: GripModel
    let select: (WindowID) -> Void
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let geometry = model.geometry, geometry.bubbles.count == model.windows.count {
                glassLayer(geometry)
                    .animation(morph, value: model.expanded)
                    .animation(morph, value: model.windows)
                iconLayer(geometry)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var morph: Animation {
        reduceMotion ? .easeInOut(duration: 0.15) : .spring(response: 0.32, dampingFraction: 0.82)
    }

    /// 前台窗口（没有就取第一个）的小泡长成图标条。
    private var anchorIndex: Int { model.windows.firstIndex(where: \.isFront) ?? 0 }

    // MARK: 玻璃

    @ViewBuilder
    private func glassLayer(_ geometry: GripLayout.Geometry) -> some View {
        if #available(macOS 26.0, *), !reduceTransparency {
            GlassEffectContainer(spacing: GripLayout.bubbleSpacing) {
                shapes(geometry) { isAnchor in
                    Capsule().fill(Color.white.opacity(model.expanded && isAnchor ? 0 : 0.25))
                        .glassEffect(.regular, in: Capsule())
                }
            }
        } else {
            shapes(geometry) { _ in
                Capsule().fill(reduceTransparency ? AnyShapeStyle(Color(nsColor: .windowBackgroundColor))
                                                  : AnyShapeStyle(.regularMaterial))
                    .overlay(Capsule().strokeBorder(Color.primary.opacity(0.25), lineWidth: 0.5))
            }
        }
    }

    private func shapes<Shape: View>(_ geometry: GripLayout.Geometry,
                                     @ViewBuilder _ shape: @escaping (Bool) -> Shape) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(model.windows.enumerated()), id: \.element.id) { index, window in
                let isAnchor = index == anchorIndex
                let rect = shapeRect(index: index, isAnchor: isAnchor, geometry: geometry)
                shape(isAnchor)
                    .frame(width: rect.width, height: rect.height)
                    .opacity(model.expanded && !isAnchor ? 0 : 1)
                    .position(x: rect.midX, y: rect.midY)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func shapeRect(index: Int, isAnchor: Bool, geometry: GripLayout.Geometry) -> CGRect {
        let bubble = geometry.bubbles[index]
        guard model.expanded else { return bubble }
        if isAnchor { return geometry.bar }
        let center = geometry.iconCenters[index]
        return CGRect(x: center.x - bubble.width / 2, y: center.y - bubble.height / 2,
                      width: bubble.width, height: bubble.height)
    }

    // MARK: 图标

    private func iconLayer(_ geometry: GripLayout.Geometry) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(model.windows.enumerated()), id: \.element.id) { index, window in
                let size = GripLayout.iconSize(isFront: window.isFront)
                let center = geometry.iconCenters[index]
                Button { select(window.id) } label: {
                    Image(nsImage: Self.icon(for: window.pid))
                        .resizable()
                        .interpolation(.high)
                        .frame(width: size, height: size)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(window.appName)
                .accessibilityLabel(window.appName)
                .scaleEffect(model.expanded ? 1 : 0.7)
                .position(x: center.x, y: center.y)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .opacity(model.expanded ? 1 : 0)
        .allowsHitTesting(model.expanded)
        .animation(model.expanded ? .easeOut(duration: 0.2).delay(0.1) : .easeIn(duration: 0.08),
                   value: model.expanded)
        .animation(morph, value: model.windows)
    }

    static func icon(for pid: pid_t) -> NSImage {
        NSRunningApplication(processIdentifier: pid)?.icon
            ?? NSImage(systemSymbolName: "macwindow", accessibilityDescription: nil) ?? NSImage()
    }
}
