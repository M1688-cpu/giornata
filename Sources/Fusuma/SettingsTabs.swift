import SwiftUI
import AppKit
import Combine

// 设置窗口右侧各页。窗口骨架在 SettingsView.swift，卡片和行控件在 Components.swift。

/// 每页共用的外壳：滚动内容 + 20pt 内边距 + 滚动偏移探针。
private struct SettingsPage<Content: View>: View {
    @Binding var scrollOffset: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                content
                Spacer(minLength: 0)
            }
            .padding(20)
            .background(ScrollOffsetReader(offset: $scrollOffset))
        }
    }
}

// MARK: - 通用

struct GeneralTab: View {
    @EnvironmentObject private var l10n: L10n
    @EnvironmentObject private var settings: AppSettings
    @Binding var scrollOffset: CGFloat
    @State private var granted = AccessibilityPermission.isGranted
    private let timer = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    var body: some View {
        SettingsPage(scrollOffset: $scrollOffset) {
            SettingsCard(title: l10n.t(.groupGeneral)) {
                SettingRow(title: l10n.t(.language)) {
                    SettingsMenuPicker(options: Language.allCases, title: { $0.displayName },
                                       selection: $l10n.lang)
                        .frame(width: 150, alignment: .trailing)
                }
                Divider().padding(.vertical, 6)
                SettingRow(title: l10n.t(.launchAtLogin), footnote: l10n.t(.launchAtLoginFootnote)) {
                    Toggle("", isOn: $settings.launchAtLogin).labelsHidden().toggleStyle(.switch)
                }
                Divider().padding(.vertical, 6)
                SettingRow(title: l10n.t(.tilingOn), footnote: l10n.t(.tilingFootnote)) {
                    Toggle("", isOn: $settings.tilingEnabled).labelsHidden().toggleStyle(.switch)
                }
            }

            SettingsCard(title: l10n.t(.groupPermission)) {
                HStack(spacing: 8) {
                    Image(systemName: granted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(granted ? Color.green : Color.orange)
                    Text(l10n.t(granted ? .permissionGranted : .permissionMissing))
                        .font(.system(size: BubbleMetrics.fontBody))
                    Spacer()
                    if !granted {
                        Button(l10n.t(.openSystemSettings)) {
                            AccessibilityPermission.request()
                            AccessibilityPermission.openSettings()
                        }
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .onReceive(timer) { _ in refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refresh()
        }
    }

    private func refresh() {
        let now = AccessibilityPermission.isGranted
        if now != granted { granted = now }
    }
}

// MARK: - 布局

struct LayoutTab: View {
    @EnvironmentObject private var l10n: L10n
    @EnvironmentObject private var settings: AppSettings
    @Binding var scrollOffset: CGFloat

    var body: some View {
        SettingsPage(scrollOffset: $scrollOffset) {
            SettingsCard(title: l10n.t(.groupArrange)) {
                SettingRow(title: l10n.t(.gap)) {
                    HStack {
                        Slider(value: $settings.gap, in: 0...24, step: 2).frame(width: 160)
                        Text("\(Int(settings.gap)) pt")
                            .font(.system(size: BubbleMetrics.fontControl).monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 40, alignment: .trailing)
                    }
                }
                Divider().padding(.vertical, 6)
                SettingRow(title: l10n.t(.mainSize)) {
                    SettingsMenuPicker(options: AppSettings.mainRatioOptions,
                                       title: { "\(Int($0 * 100))%" },
                                       selection: $settings.mainRatio)
                }
            }

            SettingsCard(title: l10n.t(.groupDefaults), footer: l10n.t(.defaultHelp)) {
                SettingRow(title: l10n.t(.defaultLayout)) {
                    SettingsMenuPicker(options: LayoutKind.allCases, title: { l10n.t($0.titleKey) },
                                       selection: $settings.defaultLayout)
                }
                Divider().padding(.vertical, 6)
                SettingRow(title: l10n.t(.defaultCount)) {
                    HStack(spacing: 8) {
                        Text("\(settings.defaultCapacity)")
                            .font(.system(size: BubbleMetrics.fontBody).monospacedDigit())
                        Stepper("", value: $settings.defaultCapacity, in: AppSettings.capacityRange)
                            .labelsHidden()
                    }
                }
            }
        }
    }
}

// MARK: - 快捷键

struct KeyboardTab: View {
    @EnvironmentObject private var l10n: L10n
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var hotkeys: HotkeyManager
    @Binding var scrollOffset: CGFloat

    var body: some View {
        SettingsPage(scrollOffset: $scrollOffset) {
            SettingsCard(title: l10n.t(.groupShortcuts), footer: l10n.t(.shortcutsHelp)) {
                ForEach(Array(HotkeyAction.allCases.enumerated()), id: \.element) { index, action in
                    if index > 0 { Divider().padding(.vertical, 2) }
                    SettingRow(title: l10n.t(action.titleKey)) { keycap(for: action) }
                }
            }
        }
    }

    private func keycap(for action: HotkeyAction) -> some View {
        let recording = hotkeys.recordingAction == action
        let combo = settings.hotkeys[action] ?? nil
        let text = recording ? l10n.t(.recordPrompt)
            : combo.map(HotkeyManager.displayString) ?? l10n.t(.shortcutOff)
        return Button {
            if recording { hotkeys.cancelRecording() } else { hotkeys.startRecording(action) }
        } label: {
            Text(text)
                .font(.system(size: BubbleMetrics.fontControl, design: .monospaced))
                .foregroundStyle(recording ? AnyShapeStyle(Color.orange)
                                 : combo == nil ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.primary))
                .padding(.horizontal, 8)
                .frame(minWidth: 72, minHeight: 22)
                .background(Color.secondary.opacity(0.12),
                            in: RoundedRectangle(cornerRadius: BubbleMetrics.keycapCornerRadius))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 浮动 App

struct FloatTab: View {
    @EnvironmentObject private var l10n: L10n
    @EnvironmentObject private var settings: AppSettings
    @Binding var scrollOffset: CGFloat

    var body: some View {
        SettingsPage(scrollOffset: $scrollOffset) {
            SettingsCard(title: l10n.t(.groupFloating), footer: l10n.t(.floatHelp)) {
                if settings.floatingBundleIDs.isEmpty {
                    Text(l10n.t(.floatEmpty))
                        .font(.system(size: BubbleMetrics.fontControl))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 10)
                    Divider().padding(.vertical, 2)
                }
                ForEach(settings.floatingBundleIDs, id: \.self) { bundleID in
                    HStack(spacing: 10) {
                        Image(nsImage: Self.icon(for: bundleID)).resizable().frame(width: 20, height: 20)
                        Text(Self.name(for: bundleID)).font(.system(size: BubbleMetrics.fontBody))
                        Spacer()
                        Button(l10n.t(.floatRemove), role: .destructive) {
                            settings.floatingBundleIDs.removeAll { $0 == bundleID }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                    .padding(.vertical, 4)
                    Divider().padding(.vertical, 2)
                }
                Button(l10n.t(.floatAdd), action: addApp)
                    .buttonStyle(.borderless)
                    .padding(.vertical, 4)
            }
        }
    }

    private func addApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            if let id = Bundle(url: url)?.bundleIdentifier, !settings.floatingBundleIDs.contains(id) {
                settings.floatingBundleIDs.append(id)
            }
        }
    }

    private static func url(for bundleID: String) -> URL? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
    }

    static func name(for bundleID: String) -> String {
        url(for: bundleID).map { FileManager.default.displayName(atPath: $0.path) } ?? bundleID
    }

    static func icon(for bundleID: String) -> NSImage {
        url(for: bundleID).map { NSWorkspace.shared.icon(forFile: $0.path) } ?? NSImage()
    }
}

// MARK: - 关于

struct AboutTab: View {
    @EnvironmentObject private var l10n: L10n
    @Binding var scrollOffset: CGFloat

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 96, height: 96)
                    .padding(.top, 16)
                Text("Giornata").font(.system(size: 22, weight: .bold))
                Text(l10n.t(.aboutText))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
                Text("\(l10n.t(.versionLabel)) \(version)")
                    .font(.system(size: BubbleMetrics.fontControl))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .background(ScrollOffsetReader(offset: $scrollOffset))
        }
    }
}
