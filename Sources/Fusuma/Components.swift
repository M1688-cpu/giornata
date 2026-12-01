import SwiftUI
import AppKit

// 设置窗口共用的卡片与行控件，沿用 MoniSwitch 的 Components.swift。刻度常量见 BubbleMetrics。

/// 设置分组卡片：小字 semibold 标签在卡上方，卡体纯色、圆角 10、无阴影无描边。
/// 浅色模式内容区是纯白，卡体用 windowBackgroundColor 浅灰（「白底灰卡」）；深色用 controlBackgroundColor。
struct SettingsCard<Content: View>: View {
    let title: String
    var footer: String? = nil
    @ViewBuilder let content: Content

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: BubbleMetrics.fontBody, weight: .semibold))
                .foregroundStyle(.primary)
                .padding(.leading, 8)
                .lineLimit(1)
            VStack(alignment: .leading, spacing: BubbleMetrics.rowSpacing) {
                content
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                colorScheme == .light
                    ? Color(nsColor: .windowBackgroundColor)
                    : Color(nsColor: .controlBackgroundColor),
                in: RoundedRectangle(cornerRadius: BubbleMetrics.settingsCardCornerRadius)
            )
            if let footer {
                Text(footer)
                    .font(.system(size: BubbleMetrics.fontCaption))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// 设置行：左侧标题（可带小字说明），右侧控件。
struct SettingRow<Control: View>: View {
    let title: String
    var footnote: String? = nil
    @ViewBuilder let control: Control

    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: BubbleMetrics.fontBody))
                if let footnote {
                    Text(footnote)
                        .font(.system(size: BubbleMetrics.fontCaption))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            control
        }
        .padding(.vertical, 4)
    }
}

/// 同色系渐变圆角图标方块，跟随系统强调色。关于页没有 icns 时用它。
struct GradientIconSquare: View {
    let systemImage: String
    var size: CGFloat = 22
    var cornerRadius: CGFloat = BubbleMetrics.iconBadgeCornerRadius

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius)
            .fill(LinearGradient(colors: [BrandColor.accent.opacity(0.85), BrandColor.accent],
                                 startPoint: .top, endPoint: .bottom))
            .frame(width: size, height: size)
            .overlay(
                Image(systemName: systemImage)
                    .font(.system(size: size * 0.55, weight: .semibold))
                    .foregroundStyle(.white)
            )
    }
}

/// 无背景纯图标，用于内容区标题。
struct PlainIcon: View {
    let systemImage: String
    var size: CGFloat = 18

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(.secondary)
            .frame(width: size, height: size)
    }
}

/// 设置页的下拉选择胶囊（自绘外壳 + 原生菜单）。
/// 不用原生 `Picker(.menu)`：macOS 27 上它在活动窗口里反而更淡（MoniSwitch 2026-10-17 实测）。
struct SettingsMenuPicker<Value: Hashable>: View {
    let options: [Value]
    let title: (Value) -> String
    @Binding var selection: Value

    @State private var windowIsKey = true

    var body: some View {
        Menu {
            ForEach(options, id: \.self) { option in
                Toggle(isOn: Binding(
                    get: { selection == option },
                    set: { isOn in
                        guard isOn else { return }
                        selection = option
                    }
                )) {
                    Text(title(option))
                }
            }
        } label: {
            HStack(spacing: 8) {
                Text(title(selection))
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Color.primary.opacity(windowIsKey ? 0.7 : 0.4))
            }
            .font(.system(size: BubbleMetrics.fontBody))
            .foregroundStyle(windowIsKey ? Color.primary : Color.primary.opacity(0.55))
            .padding(.horizontal, 10)
            .frame(height: 24)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(windowIsKey ? 0.08 : 0.028))
            )
            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .background(WindowKeyStateReader(isKey: $windowIsKey))
    }
}

/// 把所在窗口的 key 状态回写成 Binding。
private struct WindowKeyStateReader: NSViewRepresentable {
    @Binding var isKey: Bool

    func makeNSView(context: Context) -> WindowKeyProbe {
        let view = WindowKeyProbe()
        view.onChange = { isKey = $0 }
        return view
    }

    func updateNSView(_ nsView: WindowKeyProbe, context: Context) {
        nsView.onChange = { isKey = $0 }
    }
}

private final class WindowKeyProbe: NSView {
    var onChange: ((Bool) -> Void)?
    private var observers: [NSObjectProtocol] = []

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
        guard let window else { return }
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: NSWindow.didBecomeKeyNotification, object: window, queue: .main) { [weak self] _ in
            self?.onChange?(true)
        })
        observers.append(center.addObserver(forName: NSWindow.didResignKeyNotification, object: window, queue: .main) { [weak self] _ in
            self?.onChange?(false)
        })
        // 延后一拍上报，避免在 SwiftUI 更新事务里写 @State。
        let current = window.isKeyWindow
        DispatchQueue.main.async { [weak self] in
            self?.onChange?(current)
        }
    }

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
    }
}
