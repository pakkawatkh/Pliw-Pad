import AppKit
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers
import PliwClickCore

struct SettingsView: View {
    @ObservedObject var config: PliwClickConfig
    @ObservedObject var accessibilityMonitor: AccessibilityMonitor
    @ObservedObject var updater: UpdateChecker

    private var lang: AppLanguage { config.language }

    var body: some View {
        TabView {
            GeneralSettingsTab(config: config, accessibilityMonitor: accessibilityMonitor)
                .tabItem {
                    Label(L10n.t("ทั่วไป", "General", lang: lang), systemImage: "slider.horizontal.3")
                }

            TrackpadSettingsTab(config: config)
                .tabItem {
                    Label(L10n.t("แทร็กแพด", "Trackpad", lang: lang), systemImage: "hand.tap")
                }

            EdgeSettingsTab(config: config)
                .tabItem {
                    Label(L10n.t("ขอบแทร็กแพด", "Edge Sliders", lang: lang), systemImage: "slider.vertical.3")
                }

            DrawGestureSettingsTab(config: config)
                .tabItem {
                    Label(L10n.t("วาดคำสั่ง", "Draw Gestures", lang: lang), systemImage: "scribble.variable")
                }

            AppsSettingsTab(config: config)
                .tabItem {
                    Label(L10n.t("แอป", "Apps", lang: lang), systemImage: "macwindow")
                }

            AboutSettingsTab(updater: updater, config: config)
                .tabItem {
                    Label(L10n.t("เกี่ยวกับ", "About", lang: lang), systemImage: "info.circle")
                }
        }
        .frame(width: 560, height: 500)
    }
}

private struct GeneralSettingsTab: View {
    @ObservedObject var config: PliwClickConfig
    @ObservedObject var accessibilityMonitor: AccessibilityMonitor
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    private var lang: AppLanguage { config.language }

    var body: some View {
        Form {
            if !accessibilityMonitor.isTrusted {
                Section {
                    HStack(spacing: 12) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(.orange)
                            .font(.title3)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L10n.t("ต้องการสิทธิ์การช่วยการเข้าถึง", "Accessibility Required", lang: lang))
                                .font(.headline)
                            Text(L10n.t(
                                "อนุญาตใน การตั้งค่าระบบ เพื่อเปิดใช้งานคลิกกลางและ Autoscroll",
                                "Allow Pliw Pad in System Settings to enable trackpad edge sliders, middle-click, and Autoscroll.",
                                lang: lang
                            ))
                            .font(.caption)
                            .foregroundColor(.secondary)
                        }
                        Spacer()
                        Button(L10n.t("เปิดตั้งค่า", "Open", lang: lang)) {
                            SystemPermissions.openAccessibilitySettings()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                    .padding(.vertical, 2)
                }
            }

            Section(L10n.t("ทั่วไป", "General", lang: lang)) {
                Toggle(L10n.t("เปิดใช้งาน Pliw Pad", "Enable Pliw Pad", lang: lang), isOn: $config.isEnabled)

                Toggle(L10n.t("เปิดอัตโนมัติเมื่อเข้าสู่ระบบ", "Launch at Login", lang: lang), isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { enabled in
                        do {
                            if enabled {
                                try SMAppService.mainApp.register()
                            } else {
                                try SMAppService.mainApp.unregister()
                            }
                        } catch {
                            logger.error("Failed to toggle Launch at Login: \(error.localizedDescription)")
                            launchAtLogin = SMAppService.mainApp.status == .enabled
                        }
                    }

                Picker(L10n.t("ภาษา", "Language", lang: lang), selection: $config.language) {
                    Text("ไทย").tag(AppLanguage.th)
                    Text("English").tag(AppLanguage.en)
                }
                .pickerStyle(.segmented)
            }

            Section(L10n.t("เลื่อนอัตโนมัติในเบราว์เซอร์ (Autoscroll)", "Browser Autoscroll", lang: lang)) {
                Toggle(L10n.t("เปิดใช้งาน Autoscroll", "Enable Autoscroll", lang: lang), isOn: $config.autoscrollEnabled)

                Toggle(L10n.t("รองรับปุ่มกลางของเมาส์ภายนอก", "Physical Mouse Middle Button", lang: lang), isOn: $config.autoscrollForPhysicalMouse)

                HStack {
                    Text(L10n.t("ความเร็ว", "Speed", lang: lang))
                    Slider(value: $config.autoscrollSpeed, in: 0.3...3.0, step: 0.1)
                    Text(String(format: "%.1fx", config.autoscrollSpeed))
                        .monospacedDigit()
                        .foregroundColor(.secondary)
                        .frame(width: 36, alignment: .trailing)
                }

                HStack {
                    Text(L10n.t("ระยะหยุดตรงกลาง", "Deadzone", lang: lang))
                    Slider(value: $config.autoscrollDeadzone, in: 4...36, step: 1)
                    Text("\(Int(config.autoscrollDeadzone)) px")
                        .monospacedDigit()
                        .foregroundColor(.secondary)
                        .frame(width: 42, alignment: .trailing)
                }

                Toggle(L10n.t("เลื่อนแนวนอน", "Horizontal Scroll", lang: lang), isOn: $config.autoscrollHorizontalEnabled)
                Toggle(L10n.t("กลับทิศทางการเลื่อน", "Invert Direction", lang: lang), isOn: $config.autoscrollInvertDirection)
            }
        }
        .formStyle(.grouped)
    }
}

private struct TrackpadSettingsTab: View {
    @ObservedObject var config: PliwClickConfig

    private var lang: AppLanguage { config.language }

    var body: some View {
        Form {
            Section(L10n.t("แทร็กแพด และ Magic Mouse", "Trackpad & Magic Mouse", lang: lang)) {
                Stepper(value: $config.minimumFingers, in: 2...10) {
                    HStack {
                        Text(L10n.t("จำนวนนิ้ว", "Fingers", lang: lang))
                        Spacer()
                        Text(L10n.t("\(config.minimumFingers) นิ้ว", "\(config.minimumFingers)", lang: lang))
                            .fontWeight(.medium)
                            .foregroundColor(.accentColor)
                    }
                }

                HStack(spacing: 6) {
                    Text(L10n.t("เลือกด่วน", "Quick Pick", lang: lang))
                        .foregroundColor(.secondary)
                    Spacer()
                    ForEach([2, 3, 4, 5], id: \.self) { count in
                        Button("\(count)") {
                            config.minimumFingers = count
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .tint(config.minimumFingers == count ? .accentColor : .secondary)
                    }
                }

                Toggle(
                    L10n.t("รองรับ \(config.minimumFingers) นิ้วขึ้นไป", "Allow \(config.minimumFingers)+ Fingers", lang: lang),
                    isOn: $config.allowMoreFingers
                )
                Toggle(L10n.t("แตะเพื่อคลิกกลาง", "Tap to Click", lang: lang), isOn: $config.tapToClick)
            }

            Section(L10n.t("ดับเบิลคลิก \(config.minimumFingers) นิ้ว", "\(config.minimumFingers)-Finger Double-Click", lang: lang)) {
                Toggle(
                    L10n.t(
                        "ดับเบิลคลิก \(config.minimumFingers) นิ้วสั่งงาน",
                        "\(config.minimumFingers)-Finger Double-Click Action",
                        lang: lang
                    ),
                    isOn: $config.doubleClickShortcutEnabled
                )

                if config.doubleClickShortcutEnabled {
                    DoubleClickActionEditor(config: config, lang: lang)

                    HStack {
                        Text(L10n.t("ช่วงเวลาดับเบิลคลิก", "Double-Click Window", lang: lang))
                        Slider(value: $config.doubleClickIntervalMs, in: 200...500, step: 25)
                        Text("\(Int(config.doubleClickIntervalMs)) ms")
                            .monospacedDigit()
                            .foregroundColor(.secondary)
                            .frame(width: 52, alignment: .trailing)
                    }

                    Text(L10n.t(
                        "แตะหรือคลิก \(config.minimumFingers) นิ้วติดกัน 2 ครั้งเพื่อรันคำสั่ง (คลิกครั้งเดียวจะหน่วงรอเล็กน้อย)",
                        "Tap or click \(config.minimumFingers) fingers twice to run the action (single-click waits briefly).",
                        lang: lang
                    ))
                    .font(.caption)
                    .foregroundColor(.secondary)
                }
            }

            Section(L10n.t("ความแม่นยำ", "Precision", lang: lang)) {
                HStack {
                    Text(L10n.t("เวลาแตะสูงสุด", "Tap Duration", lang: lang))
                    Slider(value: $config.maxTapDurationMs, in: 100...600, step: 25)
                    Text("\(Int(config.maxTapDurationMs)) ms")
                        .monospacedDigit()
                        .foregroundColor(.secondary)
                        .frame(width: 52, alignment: .trailing)
                }

                HStack {
                    Text(L10n.t("ระยะขยับตอนแตะ", "Tap Movement", lang: lang))
                    Slider(value: $config.maxTapDistance, in: 0.01...0.15, step: 0.01)
                    Text(String(format: "%.2f", config.maxTapDistance))
                        .monospacedDigit()
                        .foregroundColor(.secondary)
                        .frame(width: 40, alignment: .trailing)
                }

                HStack {
                    Text(L10n.t("กันอุ้งมือขอบแทร็กแพด", "Edge Palm Rejection", lang: lang))
                    Slider(value: $config.palmRejectionMargin, in: 0.0...0.15, step: 0.01)
                    Text("\(Int((config.palmRejectionMargin * 100).rounded()))%")
                        .monospacedDigit()
                        .foregroundColor(.secondary)
                        .frame(width: 40, alignment: .trailing)
                }
            }

            if config.minimumFingers == 3 && (SystemPermissions.isThreeFingerDragEnabled() || SystemPermissions.isThreeFingerTapEnabled()) {
                Section(L10n.t("แจ้งเตือน", "Notice", lang: lang)) {
                    if SystemPermissions.isThreeFingerDragEnabled() {
                        Label(
                            L10n.t(
                                "macOS เปิด Three Finger Drag อยู่ แนะนำให้ใช้ 4 นิ้ว",
                                "macOS Three Finger Drag is active. Consider using 4 fingers.",
                                lang: lang
                            ),
                            systemImage: "exclamationmark.triangle"
                        )
                        .foregroundColor(.orange)
                        .font(.caption)
                    }
                    if SystemPermissions.isThreeFingerTapEnabled() && config.tapToClick {
                        Label(
                            L10n.t(
                                "macOS เปิดแตะ 3 นิ้วเพื่อค้นหาอยู่ อาจทำงานพร้อมกัน",
                                "macOS Three-Finger Tap (Look up) is enabled and may conflict.",
                                lang: lang
                            ),
                            systemImage: "exclamationmark.triangle"
                        )
                        .foregroundColor(.orange)
                        .font(.caption)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

private struct DoubleClickActionEditor: View {
    @ObservedObject var config: PliwClickConfig
    let lang: AppLanguage

    @State private var actionKind: Int = 2
    @State private var appBundleID: String = "com.apple.Safari"
    @State private var appPath: String? = "/Applications/Safari.app"
    @State private var appName: String = "Safari"
    @State private var quickAction: DrawQuickAction = .screenshotCopy
    @State private var customShortcut: ShortcutBinding? = nil
    @State private var textSnippet: String = ""
    @State private var didLoadInitialState = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker(L10n.t("ประเภทคำสั่ง", "Action Type", lang: lang), selection: $actionKind) {
                Text(L10n.t("เปิดแอป", "App", lang: lang)).tag(0)
                Text(L10n.t("คำสั่งด่วน", "Quick", lang: lang)).tag(1)
                Text(L10n.t("คีย์ลัด", "Shortcut", lang: lang)).tag(2)
                Text(L10n.t("ข้อความ", "Text", lang: lang)).tag(3)
            }
            .pickerStyle(.segmented)
            .onChange(of: actionKind) { _ in
                guard didLoadInitialState else { return }
                syncActionToConfig()
            }

            if actionKind == 0 {
                HStack(spacing: 10) {
                    if let path = appPath, FileManager.default.fileExists(atPath: path) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                            .resizable()
                            .interpolation(.high)
                            .frame(width: 24, height: 24)
                    } else {
                        Image(systemName: "app.badge")
                            .font(.title3)
                            .foregroundColor(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 1) {
                        Text(appName)
                            .font(.subheadline.weight(.medium))
                        Text(appBundleID)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }

                    Spacer()

                    Button(L10n.t("เลือกแอป...", "Choose App...", lang: lang)) {
                        chooseApplication()
                    }
                    .controlSize(.small)
                }
            } else if actionKind == 1 {
                Picker(L10n.t("เลือกคำสั่ง", "Select Action", lang: lang), selection: $quickAction) {
                    ForEach(DrawQuickAction.allCases) { item in
                        Label(item.displayName(lang: lang), systemImage: item.systemImage)
                            .tag(item)
                    }
                }
                .onChange(of: quickAction) { _ in
                    guard didLoadInitialState else { return }
                    syncActionToConfig()
                }
            } else if actionKind == 2 {
                ShortcutRecorderButton(
                    title: L10n.t("คีย์ลัดที่จะทำงาน", "Shortcut", lang: lang),
                    binding: customShortcut,
                    lang: lang
                ) { recorded in
                    customShortcut = recorded
                    syncActionToConfig()
                }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.t("ข้อความที่จะพิมพ์/วางอัตโนมัติ", "Text to insert", lang: lang))
                        .font(.caption)
                        .foregroundColor(.secondary)
                    TextEditor(text: $textSnippet)
                        .font(.system(.callout))
                        .frame(height: 68)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(Color.secondary.opacity(0.28), lineWidth: 1)
                        )
                        .onChange(of: textSnippet) { _ in
                            guard didLoadInitialState else { return }
                            syncActionToConfig()
                        }
                }
            }
        }
        .onAppear {
            loadFromConfig()
        }
    }

    private func loadFromConfig() {
        let current = config.doubleClickAction ?? config.doubleClickShortcut.map { .customShortcut($0) }
        if let current {
            actionKind = current.kindIndex
            switch current {
            case .openApp(let bundleID, let path, let name):
                appBundleID = bundleID
                appPath = path
                appName = name
            case .quickAction(let quick):
                quickAction = quick
            case .customShortcut(let shortcut):
                customShortcut = shortcut
            case .insertText(let text):
                textSnippet = text
            }
        } else {
            actionKind = 2
            customShortcut = nil
        }
        didLoadInitialState = true
    }

    private func syncActionToConfig() {
        switch actionKind {
        case 0:
            config.doubleClickAction = .openApp(bundleIdentifier: appBundleID, appPath: appPath, appName: appName)
            config.doubleClickShortcut = nil
        case 1:
            config.doubleClickAction = .quickAction(quickAction)
            config.doubleClickShortcut = nil
        case 2:
            if let customShortcut {
                config.doubleClickAction = .customShortcut(customShortcut)
                config.doubleClickShortcut = customShortcut
            } else {
                config.doubleClickAction = nil
                config.doubleClickShortcut = nil
            }
        default:
            config.doubleClickAction = .insertText(textSnippet)
            config.doubleClickShortcut = nil
        }
    }

    private func chooseApplication() {
        let panel = NSOpenPanel()
        panel.title = L10n.t("เลือกแอปที่ต้องการเปิด", "Choose Application", lang: lang)
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true

        guard panel.runModal() == .OK, let url = panel.url else { return }
        let bundle = Bundle(url: url)
        appPath = url.path
        appBundleID = bundle?.bundleIdentifier ?? ""
        appName = url.deletingPathExtension().lastPathComponent
        syncActionToConfig()
    }
}

private struct AppsSettingsTab: View {
    @ObservedObject var config: PliwClickConfig
    @State private var newBundleID = ""

    private var lang: AppLanguage { config.language }

    var body: some View {
        Form {
            Section(L10n.t("ปิดเฉพาะ Autoscroll", "Pause Autoscroll", lang: lang)) {
                if config.autoscrollIgnoredBundles.isEmpty {
                    Text(L10n.t("ยังไม่มีรายการ", "None", lang: lang))
                        .font(.caption)
                        .foregroundColor(.secondary)
                } else {
                    ForEach(Array(config.autoscrollIgnoredBundles).sorted(), id: \.self) { bundleID in
                        HStack {
                            Text(bundleID)
                                .font(.system(.callout, design: .monospaced))
                            Spacer()
                            Button(role: .destructive) {
                                config.autoscrollIgnoredBundles.remove(bundleID)
                            } label: {
                                Image(systemName: "minus.circle.fill")
                                    .foregroundColor(.secondary)
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }

                HStack {
                    TextField("com.google.Chrome", text: $newBundleID)
                    Button(L10n.t("เพิ่ม", "Add", lang: lang)) {
                        let trimmed = newBundleID.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return }
                        config.autoscrollIgnoredBundles.insert(trimmed)
                        newBundleID = ""
                    }
                    .controlSize(.small)
                    .disabled(newBundleID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }

            Section(L10n.t("ยกเว้นแอปทั้งหมด", "Ignored Apps", lang: lang)) {
                if config.ignoredAppBundles.isEmpty {
                    Text(L10n.t("ยังไม่มีรายการ", "None", lang: lang))
                        .font(.caption)
                        .foregroundColor(.secondary)
                } else {
                    ForEach(Array(config.ignoredAppBundles).sorted(), id: \.self) { bundleID in
                        HStack {
                            Text(bundleID)
                                .font(.system(.callout, design: .monospaced))
                            Spacer()
                            Button(role: .destructive) {
                                config.ignoredAppBundles.remove(bundleID)
                            } label: {
                                Image(systemName: "minus.circle.fill")
                                    .foregroundColor(.secondary)
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

private struct AboutSettingsTab: View {
    @ObservedObject var updater: UpdateChecker
    @ObservedObject var config: PliwClickConfig

    private var lang: AppLanguage { config.language }

    var body: some View {
        VStack(spacing: 14) {
            Spacer()

            let resolvedIcon: NSImage? = {
                if let url = Bundle(for: PliwPadRuntime.self).url(forResource: "AppIcon", withExtension: "icns"),
                   let img = NSImage(contentsOf: url) {
                    return img
                }
                if let url = Bundle.main.url(forResource: "PliwPad", withExtension: "icns", subdirectory: "ModuleIcons"),
                   let img = NSImage(contentsOf: url) {
                    return img
                }
                return NSApp.applicationIconImage
            }()
            if let icon = resolvedIcon {
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 76, height: 76)
            }

            VStack(spacing: 4) {
                Text("Pliw Pad")
                    .font(.title2.weight(.semibold))
                Text(L10n.t("เวอร์ชัน \(updater.currentVersion)", "Version \(updater.currentVersion)", lang: lang))
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                Text(L10n.t(
                    "คลิกกลาง Middle-Drag และ Autoscroll สำหรับ macOS",
                    "Middle-Click, Middle-Drag & Autoscroll for macOS",
                    lang: lang
                ))
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.top, 2)
            }

            HStack(spacing: 10) {
                Button(L10n.t("ตรวจหาอัปเดต", "Check for Updates", lang: lang)) {
                    updater.checkForUpdates(silent: false)
                }
                .disabled(updater.isChecking)

                Button(L10n.t("รีเซ็ตค่าเริ่มต้น", "Reset Defaults", lang: lang)) {
                    config.resetDefaults()
                }
            }
            .padding(.top, 4)

            if !updater.statusMessage.isEmpty {
                Text(updater.statusMessage)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Spacer()

            Text("© 2026 Pakkawat.k • Open Source (MIT)")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .padding(.bottom, 8)
        }
        .padding()
    }
}
