import SwiftUI
import AppKit

final class SettingsNavigation: ObservableObject {
    static let shared = SettingsNavigation()
    @Published var selectedTab: SettingsView.Tab = .general
}

/// 设置窗口：沿用 MoniSwitch 的手拼「边栏 + 竖线 + 内容区」布局。
///
/// 不用 NavigationSplitView：它在 macOS 上强制给边栏加圆角剪裁和悬浮面板感，调不掉。
/// - 边栏：240pt，NSVisualEffectView sidebar 毛玻璃顶到窗口顶，红绿灯浮在上面。
/// - 分割线：separatorColor，单独顶到窗口顶。
/// - 内容区：浅色纯白、深色 windowBackgroundColor；标题经 safeAreaInset 悬浮在滚动内容上，
///   滚动时 HeaderFadeBackdrop 渐入毛玻璃。各页内容见 SettingsTabs.swift。
struct SettingsView: View {
    enum Tab: String, CaseIterable, Identifiable {
        case general, layout, keyboard, float, about
        var id: String { rawValue }
        var symbol: String {
            switch self {
            case .general: "gearshape"
            case .layout: "rectangle.split.2x2"
            case .keyboard: "keyboard"
            case .float: "macwindow.on.rectangle"
            case .about: "info.circle"
            }
        }
        var titleKey: TextKey {
            switch self {
            case .general: .tabGeneral
            case .layout: .tabLayout
            case .keyboard: .tabKeyboard
            case .float: .tabFloat
            case .about: .tabAbout
            }
        }
    }

    @EnvironmentObject private var l10n: L10n
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject private var navigation = SettingsNavigation.shared
    /// 内容区已向上滚出的距离，驱动顶部毛玻璃渐入。
    @State private var contentScrollOffset: CGFloat = 0

    var body: some View {
        HStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(Tab.allCases) { tab in
                        SidebarRow(title: l10n.t(tab.titleKey), systemImage: tab.symbol,
                                   isSelected: navigation.selectedTab == tab)
                            .onTapGesture { navigation.selectedTab = tab }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
            }
            .frame(width: 240)
            .background {
                SidebarVibrancy().ignoresSafeArea(.container, edges: .top)
            }

            Rectangle()
                .fill(Color(nsColor: .separatorColor))
                .frame(width: 1)
                .ignoresSafeArea(.container, edges: .top)

            Group {
                switch navigation.selectedTab {
                case .general: GeneralTab(scrollOffset: $contentScrollOffset)
                case .layout: LayoutTab(scrollOffset: $contentScrollOffset)
                case .keyboard: KeyboardTab(scrollOffset: $contentScrollOffset)
                case .float: FloatTab(scrollOffset: $contentScrollOffset)
                case .about: AboutTab(scrollOffset: $contentScrollOffset)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .safeAreaInset(edge: .top, spacing: 0) {
                DetailHeader(tab: navigation.selectedTab)
                    .background {
                        HeaderFadeBackdrop(scrollOffset: contentScrollOffset)
                            .padding(.bottom, -BubbleMetrics.headerBlurFadeTail)
                            .ignoresSafeArea(.container, edges: .top)
                    }
            }
            .background(colorScheme == .light ? Color.white : Color(nsColor: .windowBackgroundColor))
        }
    }
}

// MARK: - 标题与毛玻璃

private struct DetailHeader: View {
    @EnvironmentObject private var l10n: L10n
    let tab: SettingsView.Tab

    var body: some View {
        HStack(spacing: 10) {
            PlainIcon(systemImage: tab.symbol, size: 22)
            Text(l10n.t(tab.titleKey))
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(.primary)
            Spacer()
        }
        .padding(.top, 8)
        .padding(.horizontal, 20)
        .padding(.bottom, 4)
    }
}

/// 顶部渐变毛玻璃：静止全透明，滚动时渐入 thinMaterial，底边在尾巴长度内渐隐。
private struct HeaderFadeBackdrop: View {
    let scrollOffset: CGFloat

    var body: some View {
        GeometryReader { geo in
            let fadeStart = max(0, 1 - BubbleMetrics.headerBlurFadeTail / max(geo.size.height, 1))
            Rectangle()
                .fill(.thinMaterial)
                .opacity(min(1, scrollOffset / BubbleMetrics.headerBlurRamp))
                .mask(
                    LinearGradient(stops: [
                        .init(color: .black, location: 0),
                        .init(color: .black, location: fadeStart),
                        .init(color: .clear, location: 1)
                    ], startPoint: .top, endPoint: .bottom)
                )
        }
        .allowsHitTesting(false)
    }
}

// MARK: - 滚动偏移读取

/// 挂在滚动内容的 background 上：沿 superview 链找到 NSClipView，把已向上滚出的距离回写 Binding。
/// 必须挂在滚动内容上，ScrollView 外壳的 background 不是 NSClipView 的子孙。
struct ScrollOffsetReader: NSViewRepresentable {
    @Binding var offset: CGFloat

    func makeNSView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.onScroll = { value in offset = value }
        return view
    }

    func updateNSView(_ view: ProbeView, context: Context) {
        view.onScroll = { value in offset = value }
    }

    final class ProbeView: NSView {
        var onScroll: ((CGFloat) -> Void)?
        private var observedClip: NSClipView?
        private var installAttempts = 0

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window != nil {
                installAttempts = 0
                // 挂载当帧 superview 链可能还没接到 NSScrollView，退一个 runloop 再找。
                DispatchQueue.main.async { self.install() }
            } else {
                uninstall()
            }
        }

        deinit { NotificationCenter.default.removeObserver(self) }

        private func install() {
            guard observedClip == nil else { report(); return }
            guard let clip = sequence(first: self, next: { $0.superview })
                .compactMap({ $0 as? NSClipView }).first else {
                installAttempts += 1
                if installAttempts < 60 { DispatchQueue.main.async { self.install() } }
                return
            }
            observedClip = clip
            clip.postsBoundsChangedNotifications = true
            NotificationCenter.default.addObserver(self, selector: #selector(clipBoundsDidChange(_:)),
                                                   name: NSView.boundsDidChangeNotification, object: clip)
            report()
        }

        private func uninstall() {
            NotificationCenter.default.removeObserver(self, name: NSView.boundsDidChangeNotification, object: observedClip)
            observedClip = nil
        }

        @objc private func clipBoundsDidChange(_ notification: Notification) { report() }

        private func report() {
            guard let clip = observedClip else { return }
            onScroll?(max(0, clip.bounds.origin.y))
        }
    }
}

// MARK: - 边栏

private struct SidebarVibrancy: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .sidebar
        view.blendingMode = .behindWindow
        view.state = .followsWindowActiveState
        return view
    }
    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

/// 边栏行：纯 SF Symbol + 标题；选中时图标用强调色，叠半透明深灰圆角底。
private struct SidebarRow: View {
    let title: String
    let systemImage: String
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(isSelected ? BrandColor.accent : Color.primary.opacity(0.78))
                .frame(width: 24, height: 24)
            Text(title)
                .font(.system(size: BubbleMetrics.fontBody, weight: isSelected ? .semibold : .regular))
                .foregroundStyle(.primary)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
        .background {
            if isSelected {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.primary.opacity(BubbleMetrics.sidebarSelectionOpacity))
            }
        }
        .contentShape(Rectangle())
    }
}

extension LayoutKind {
    var titleKey: TextKey {
        switch self {
        case .grid: .layoutGrid
        case .columns: .layoutColumns
        case .rows: .layoutRows
        case .side: .layoutSide
        }
    }
    var helpKey: TextKey {
        switch self {
        case .grid: .layoutGridHelp
        case .columns: .layoutColumnsHelp
        case .rows: .layoutRowsHelp
        case .side: .layoutSideHelp
        }
    }
}
