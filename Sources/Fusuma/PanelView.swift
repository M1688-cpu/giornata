import SwiftUI
import AppKit

private struct PanelContentHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

private struct PanelScrollHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// 菜单栏面板：MoniSwitch 的玻璃瓷砖外壳，内容是平铺开关、每块屏幕的布局与窗口数、底栏。
/// 固定窗口尺寸的约束见 PanelController：这里只在内部滚动，内容高度只用于点击命中。
struct PanelView: View {
    var windowHeight: CGFloat = 0
    @EnvironmentObject private var l10n: L10n
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var tiling: TilingController
    @ObservedObject private var presentation = PanelController.shared
    @State private var scrollContentHeight: CGFloat = 1
    @State private var granted = AccessibilityPermission.isGranted

    private static let tileSpacing: CGFloat = 10

    private var availableHeight: CGFloat {
        let hostHeight = windowHeight > 0 ? windowHeight : 600
        return min(hostHeight, presentation.availablePanelHeight) - 112
    }

    private var viewportHeight: CGFloat { max(1, min(scrollContentHeight, availableHeight)) }

    var body: some View {
        PanelGlassGroup {
            VStack(spacing: Self.tileSpacing) {
                // 放得下时不套 ScrollView：NSScrollView 会把瓷砖的玻璃阴影裁成直边
                //（scrollClipDisabled 在 macOS 上裁不干净，2026-11-30 实测）。只有要滚动时才裁剪。
                Group {
                    if scrollContentHeight <= availableHeight {
                        measuredContent
                    } else {
                        ScrollView(.vertical) { measuredContent }
                            .frame(height: viewportHeight)
                    }
                }
                .onPreferenceChange(PanelScrollHeightKey.self) { height in
                    if abs(scrollContentHeight - height) > 0.5 { scrollContentHeight = height }
                }
                bottomToolbar.padding(.horizontal, BubbleMetrics.shadowBreathingSide)
            }
            .font(.system(size: BubbleMetrics.fontBody))
            .frame(width: BubbleMetrics.hostContentWidth)
        }
        .padding(.top, BubbleMetrics.panelTopPadding)
        .padding(.bottom, BubbleMetrics.shadowBreathingBottom)
        .background {
            GeometryReader { geo in
                Color.clear.preference(key: PanelContentHeightKey.self, value: geo.size.height)
            }
        }
        .onPreferenceChange(PanelContentHeightKey.self) { PanelController.shared.updateContentHeight($0) }
        .frame(width: windowHeight > 0 ? BubbleMetrics.hostContentWidth : nil,
               height: windowHeight > 0 ? windowHeight : nil, alignment: .top)
        .onReceive(tiling.$snapshots) { _ in granted = AccessibilityPermission.isGranted }
    }

    private var measuredContent: some View {
        content
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, BubbleMetrics.shadowBreathingSide)
            .padding(.vertical, 4)
            .background {
                GeometryReader { geo in
                    Color.clear.preference(key: PanelScrollHeightKey.self, value: geo.size.height)
                }
            }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: Self.tileSpacing) {
            if !granted { permissionTile }
            headerTile
            if tiling.isActive {
                ForEach(tiling.snapshots) { ScreenTile(snapshot: $0) }
            }
        }
    }

    private var permissionTile: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(l10n.t(.needsAccessibility), systemImage: "hand.raised")
                .font(.system(size: BubbleMetrics.fontBody, weight: .medium))
            Button(l10n.t(.grantAccess)) {
                PanelController.shared.close()
                AccessibilityPermission.request()
                AccessibilityPermission.openSettings()
            }
            .controlSize(.regular)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(PanelGlassSurface())
    }

    private var headerTile: some View {
        HStack(spacing: 12) {
            Image(systemName: "rectangle.split.2x2.fill")
                .font(.system(size: 18))
                .foregroundStyle(settings.tilingEnabled ? BrandColor.accent : Color.secondary)
                .frame(width: 36, height: 36)
                .background(Circle().fill(Color.primary.opacity(0.08)))
            VStack(alignment: .leading, spacing: 2) {
                Text(l10n.t(.tilingOn)).font(.system(size: BubbleMetrics.fontBody, weight: .semibold))
                Text(statusLine).font(.system(size: BubbleMetrics.fontCaption)).foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("", isOn: $settings.tilingEnabled)
                .toggleStyle(.switch)
                .labelsHidden()
                .disabled(!granted)
        }
        .padding(12)
        .modifier(PanelGlassSurface())
    }

    private var statusLine: String {
        if !settings.tilingEnabled { return l10n.t(.tilingOff) }
        if tiling.isStageManagerOn { return l10n.t(.stageManagerOn) }
        if !tiling.isRunning { return l10n.t(.tilingPaused) }
        let count = tiling.snapshots.reduce(0) { $0 + $1.windowCount }
        return count == 1 ? l10n.t(.tilingCountOne) : l10n.t(.tilingCount, count)
    }

    private var bottomToolbar: some View {
        HStack(spacing: Self.tileSpacing) {
            PanelIconButton(symbol: "gearshape", title: l10n.t(.settings)) {
                PanelController.shared.close()
                DockPolicyManager.shared.openSettings()
            }
            PanelIconButton(symbol: "arrow.triangle.2.circlepath", title: l10n.t(.retile)) {
                tiling.retileAll()
            }
            .disabled(!tiling.isActive)
            PanelIconButton(symbol: "power", title: l10n.t(.quit)) { NSApplication.shared.terminate(nil) }
        }
    }
}

/// 一块屏幕：名字、四个布局键、窗口数加减、窗口列表。
private struct ScreenTile: View {
    let snapshot: ScreenSnapshot
    @EnvironmentObject private var l10n: L10n
    @EnvironmentObject private var tiling: TilingController

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(snapshot.name, systemImage: "display")
                    .font(.system(size: BubbleMetrics.fontBody, weight: .semibold))
                    .lineLimit(1)
                Spacer()
                Text(snapshot.windowCount == 1 ? l10n.t(.screenWindowsOne) : l10n.t(.screenWindows, snapshot.windowCount))
                    .font(.system(size: BubbleMetrics.fontCaption))
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 8) {
                ForEach(LayoutKind.allCases) { kind in
                    LayoutButton(kind: kind, count: max(3, min(snapshot.capacity, 5)),
                                 isSelected: snapshot.layout == kind) {
                        tiling.setLayout(kind, screen: snapshot.id)
                    }
                }
            }

            HStack {
                Text(l10n.t(.windowCount)).foregroundStyle(.secondary)
                Spacer()
                CountStepper(value: snapshot.capacity, range: 1...snapshot.maxCapacity) {
                    tiling.setCapacity($0, screen: snapshot.id)
                }
            }
            .font(.system(size: BubbleMetrics.fontControl))

            if snapshot.tiles.isEmpty {
                Text(l10n.t(.noWindows))
                    .font(.system(size: BubbleMetrics.fontCaption))
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 2) {
                    ForEach(Array(snapshot.tiles.enumerated()), id: \.offset) { index, tile in
                        WindowRow(index: index, tile: tile)
                    }
                }
            }
        }
        .padding(14)
        .modifier(PanelGlassSurface())
    }
}

private struct WindowRow: View {
    let index: Int
    let tile: [WindowInfo]
    @EnvironmentObject private var l10n: L10n
    @EnvironmentObject private var tiling: TilingController

    private var front: WindowInfo? { tile.first(where: \.isFront) ?? tile.first }

    var body: some View {
        Button {
            if let front { tiling.bringToFront(front.id) }
        } label: {
            HStack(spacing: 8) {
                Text("\(index + 1)")
                    .font(.system(size: BubbleMetrics.fontMini, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 14)
                if let front {
                    Image(nsImage: NSRunningApplication(processIdentifier: front.pid)?.icon ?? NSImage())
                        .resizable().frame(width: 18, height: 18)
                    Text(front.appName).lineLimit(1)
                }
                Spacer()
                if tile.count > 1 {
                    Text(l10n.t(.stacked, tile.count))
                        .font(.system(size: BubbleMetrics.fontMini, weight: .medium))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Capsule().fill(BrandColor.accent.opacity(0.18)))
                }
            }
            .font(.system(size: BubbleMetrics.fontControl))
            .padding(.horizontal, 6)
            .frame(height: 26)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// 布局键：用布局引擎本身画缩略图，保证图示和实际排列一致。
private struct LayoutButton: View {
    let kind: LayoutKind
    let count: Int
    let isSelected: Bool
    let action: () -> Void
    @EnvironmentObject private var l10n: L10n

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                LayoutGlyph(kind: kind, count: count, isSelected: isSelected)
                    .frame(width: 44, height: 28)
                Text(l10n.t(kind.titleKey))
                    .font(.system(size: BubbleMetrics.fontCaption))
                    .foregroundStyle(isSelected ? Color.primary : Color.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isSelected ? BrandColor.accent.opacity(0.14) : Color.primary.opacity(0.05))
            }
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(BrandColor.accent, lineWidth: 1.5)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(l10n.t(kind.helpKey))
        .accessibilityLabel(l10n.t(kind.titleKey))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct LayoutGlyph: View {
    let kind: LayoutKind
    let count: Int
    let isSelected: Bool

    var body: some View {
        Canvas { context, size in
            let rects = LayoutEngine.frames(kind: kind, count: count,
                                            in: CGRect(origin: .zero, size: CGSize(width: size.width * 10, height: size.height * 10)),
                                            mainRatio: 0.5, gap: 20)
            for (i, r) in rects.enumerated() {
                let rect = CGRect(x: r.minX / 10, y: r.minY / 10, width: r.width / 10, height: r.height / 10)
                let shape = Path(roundedRect: rect, cornerRadius: 2)
                let color: Color = isSelected ? BrandColor.accent : .secondary
                context.fill(shape, with: .color(color.opacity(i == 0 ? 0.9 : 0.45)))
            }
        }
    }
}

private struct CountStepper: View {
    let value: Int
    let range: ClosedRange<Int>
    let onChange: (Int) -> Void

    var body: some View {
        HStack(spacing: 0) {
            stepButton("minus", enabled: value > range.lowerBound) { onChange(value - 1) }
            Text("\(value)")
                .font(.system(size: BubbleMetrics.fontBody, weight: .semibold).monospacedDigit())
                .frame(width: 28)
            stepButton("plus", enabled: value < range.upperBound) { onChange(value + 1) }
        }
        .background(Capsule().fill(Color.primary.opacity(0.07)))
    }

    private func stepButton(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 28, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
    }
}
