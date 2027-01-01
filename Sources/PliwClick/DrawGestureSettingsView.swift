import AppKit
import SwiftUI
import UniformTypeIdentifiers
import PliwClickCore

struct DrawGestureSettingsTab: View {
    @ObservedObject var config: PliwClickConfig
    @State private var showRecorderSheet = false
    @State private var editingBinding: DrawGestureBinding? = nil
    @State private var fingerFilter: Int = 0 // 0 = All, 1/2/3 = specific finger count

    private var lang: AppLanguage { config.language }

    private var filteredBindings: [DrawGestureBinding] {
        if fingerFilter == 0 {
            return config.drawBindings
        }
        return config.drawBindings.filter { $0.fingerCount == fingerFilter }
    }

    var body: some View {
        Form {
            Section {
                Toggle(
                    L10n.t("เปิดใช้งานวาดรูปทรงสั่งงาน (Draw Gestures)", "Enable Trackpad Draw Gestures", lang: lang),
                    isOn: $config.drawGesturesEnabled
                )

                Text(L10n.t(
                    "กดปุ่มที่เลือกค้างไว้ แล้วลาก 1–3 นิ้ววาดรูปทรงบนแทร็กแพดเพื่อเปิดแอปหรือรันคีย์ลัด (ใช้รูปทรงเดิมแยกตามจำนวนนิ้วได้) กด Esc เพื่อยกเลิก",
                    "Hold the trigger modifier and slide 1–3 fingers on the trackpad to open apps or trigger shortcuts (same shape can map to different actions per finger count). Press Esc to cancel.",
                    lang: lang
                ))
                .font(.caption)
                .foregroundColor(.secondary)
            }

            Section(L10n.t("การควบคุม", "Trigger & Accuracy", lang: lang)) {
                Picker(
                    L10n.t("ปุ่มกดค้างก่อนวาด (Preset)", "Hold Modifier Preset", lang: lang),
                    selection: $config.drawTriggerModifier
                ) {
                    ForEach(DrawTriggerModifier.allCases) { mod in
                        Text(mod.displayName(lang: lang)).tag(mod)
                    }
                }
                .disabled(config.drawTriggerCustomShortcut != nil)

                TriggerShortcutRecorderRow(
                    customShortcut: $config.drawTriggerCustomShortcut,
                    lang: lang
                )

                Text(L10n.t(
                    "กด \"บันทึกคีย์ลัดอิสระ\" แล้วกดปุ่ม Modifier ค้าง (เช่น ⌃⇧, Fn) หรือกด Modifier + คีย์ใดๆ (เช่น ⌃Space, F13) แล้วปล่อย",
                    "Click \"Record Custom\" and press any modifier combo (e.g. ⌃⇧, Fn) or modifier + key (e.g. ⌃Space, F13).",
                    lang: lang
                ))
                .font(.caption2)
                .foregroundColor(.secondary)

                HStack {
                    Text(L10n.t("ความแม่นยำขั้นต่ำ", "Minimum Match Score", lang: lang))
                    Slider(value: $config.drawMinScore, in: 0.55...0.90, step: 0.01)
                    Text("\(Int((config.drawMinScore * 100).rounded()))%")
                        .monospacedDigit()
                        .foregroundColor(.secondary)
                        .frame(width: 42, alignment: .trailing)
                }
            }
            .disabled(!config.drawGesturesEnabled)

            Section {
                Picker(L10n.t("กรองตามจำนวนนิ้ว", "Filter by Fingers", lang: lang), selection: $fingerFilter) {
                    Text(L10n.t("ทั้งหมด", "All", lang: lang)).tag(0)
                    Text(L10n.t("1 นิ้ว", "1 Finger", lang: lang)).tag(1)
                    Text(L10n.t("2 นิ้ว", "2 Fingers", lang: lang)).tag(2)
                    Text(L10n.t("3 นิ้ว", "3 Fingers", lang: lang)).tag(3)
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                if filteredBindings.isEmpty {
                    Text(L10n.t("ยังไม่มีรูปทรงที่ตั้งค่าไว้ในหมวดนี้", "No gestures configured for this finger count yet.", lang: lang))
                        .font(.caption)
                        .foregroundColor(.secondary)
                } else {
                    ForEach(filteredBindings) { binding in
                        DrawGestureRow(
                            binding: binding,
                            lang: lang,
                            onToggle: { enabled in
                                if let idx = config.drawBindings.firstIndex(where: { $0.id == binding.id }) {
                                    config.drawBindings[idx].isEnabled = enabled
                                }
                            },
                            onEdit: {
                                editingBinding = binding
                            },
                            onDelete: {
                                config.drawBindings.removeAll { $0.id == binding.id }
                            }
                        )
                    }
                }
            } header: {
                HStack {
                    Text(L10n.t("รายการรูปทรง (\(filteredBindings.count)/\(config.drawBindings.count))", "Configured Gestures (\(filteredBindings.count)/\(config.drawBindings.count))", lang: lang))
                    Spacer()
                    Button {
                        showRecorderSheet = true
                    } label: {
                        Label(
                            L10n.t("วาดรูปทรงใหม่", "New Gesture", lang: lang),
                            systemImage: "plus.circle.fill"
                        )
                        .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.borderless)
                    .disabled(!config.drawGesturesEnabled)
                }
            }
            .disabled(!config.drawGesturesEnabled)
        }
        .formStyle(.grouped)
        .sheet(isPresented: $showRecorderSheet) {
            DrawGestureEditorSheet(
                existing: nil,
                defaultFingerCount: fingerFilter == 0 ? 1 : fingerFilter,
                lang: lang,
                onSave: { newBinding in
                    config.drawBindings.append(newBinding)
                }
            )
        }
        .sheet(item: $editingBinding) { item in
            DrawGestureEditorSheet(
                existing: item,
                defaultFingerCount: item.fingerCount,
                lang: lang,
                onSave: { updated in
                    if let idx = config.drawBindings.firstIndex(where: { $0.id == updated.id }) {
                        config.drawBindings[idx] = updated
                    }
                }
            )
        }
    }
}

private struct TriggerShortcutRecorderRow: View {
    @Binding var customShortcut: DrawTriggerShortcut?
    let lang: AppLanguage

    @State private var isRecording = false
    @State private var pendingModifierFlags: UInt64 = 0
    @State private var eventMonitor: Any?

    var body: some View {
        HStack(spacing: 8) {
            Text(L10n.t("คีย์ลัดอิสระ", "Custom Trigger", lang: lang))
                .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                if isRecording {
                    stopRecording()
                } else {
                    startRecording()
                }
            } label: {
                Text(buttonLabel)
                    .font(.system(.callout, design: .rounded).weight(.medium))
                    .frame(minWidth: 132)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
            }
            .buttonStyle(.bordered)
            .tint(isRecording ? .accentColor : nil)

            if customShortcut != nil && !isRecording {
                Button {
                    customShortcut = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .help(L10n.t("กลับไปใช้ Preset", "Clear and use Preset", lang: lang))
            }
        }
        .onDisappear {
            stopRecording()
        }
    }

    private var buttonLabel: String {
        if isRecording {
            if pendingModifierFlags != 0 {
                return Self.modifierLabel(from: pendingModifierFlags)
            }
            return L10n.t("กดปุ่มที่ต้องการ...", "Press keys...", lang: lang)
        }
        if let customShortcut {
            return customShortcut.displayLabel
        }
        return L10n.t("บันทึกคีย์ลัดอิสระ", "Record Custom", lang: lang)
    }

    private func startRecording() {
        stopRecording()
        isRecording = true
        pendingModifierFlags = 0

        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { event in
            if event.type == .flagsChanged {
                let raw = Self.rawModifierFlags(from: event.modifierFlags)
                if raw != 0 {
                    // Track the richest modifier combo pressed while holding
                    pendingModifierFlags |= raw
                } else if pendingModifierFlags != 0 {
                    // User released modifier(s) without pressing another key -> save modifier-only trigger
                    let label = Self.modifierLabel(from: pendingModifierFlags)
                    customShortcut = DrawTriggerShortcut(
                        modifiers: pendingModifierFlags,
                        keyCode: nil,
                        displayLabel: label
                    )
                    stopRecording()
                }
                return nil
            }

            // keyDown
            let rawMods = Self.rawModifierFlags(from: event.modifierFlags)
            if event.keyCode == 53 && rawMods == 0 {
                stopRecording()
                return nil
            }

            let keyLabel = Self.keyName(keyCode: event.keyCode, charactersIgnoringModifiers: event.charactersIgnoringModifiers)
            let label = Self.modifierLabel(from: rawMods) + keyLabel
            customShortcut = DrawTriggerShortcut(
                modifiers: rawMods,
                keyCode: event.keyCode,
                displayLabel: label
            )
            stopRecording()
            return nil
        }
    }

    private func stopRecording() {
        isRecording = false
        pendingModifierFlags = 0
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
            eventMonitor = nil
        }
    }

    private static func rawModifierFlags(from flags: NSEvent.ModifierFlags) -> UInt64 {
        var result: UInt64 = 0
        if flags.contains(.control) { result |= DrawTriggerModifier.maskControl }
        if flags.contains(.option) { result |= DrawTriggerModifier.maskAlternate }
        if flags.contains(.shift) { result |= DrawTriggerModifier.maskShift }
        if flags.contains(.command) { result |= DrawTriggerModifier.maskCommand }
        if flags.contains(.function) { result |= DrawTriggerModifier.maskSecondaryFn }
        return result
    }

    private static func modifierLabel(from raw: UInt64) -> String {
        var parts = ""
        if (raw & DrawTriggerModifier.maskControl) != 0 { parts += "⌃" }
        if (raw & DrawTriggerModifier.maskAlternate) != 0 { parts += "⌥" }
        if (raw & DrawTriggerModifier.maskShift) != 0 { parts += "⇧" }
        if (raw & DrawTriggerModifier.maskCommand) != 0 { parts += "⌘" }
        if (raw & DrawTriggerModifier.maskSecondaryFn) != 0 { parts += "Fn" }
        return parts
    }

    private static func keyName(keyCode: UInt16, charactersIgnoringModifiers: String?) -> String {
        switch keyCode {
        case 36: return "↩"
        case 48: return "⇥"
        case 49: return "Space"
        case 51: return "⌫"
        case 53: return "⎋"
        case 123: return "←"
        case 124: return "→"
        case 125: return "↓"
        case 126: return "↑"
        case 122: return "F1"
        case 120: return "F2"
        case 99: return "F3"
        case 118: return "F4"
        case 96: return "F5"
        case 97: return "F6"
        case 98: return "F7"
        case 100: return "F8"
        case 101: return "F9"
        case 109: return "F10"
        case 103: return "F11"
        case 111: return "F12"
        case 105: return "F13"
        case 107: return "F14"
        case 113: return "F15"
        default:
            if let chars = charactersIgnoringModifiers?.trimmingCharacters(in: .whitespacesAndNewlines),
               !chars.isEmpty {
                return chars.uppercased()
            }
            return "#\(keyCode)"
        }
    }
}

private struct DrawGestureRow: View {
    let binding: DrawGestureBinding
    let lang: AppLanguage
    let onToggle: (Bool) -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            GestureStrokeThumbnail(points: binding.templatePoints, isEnabled: binding.isEnabled)
                .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(binding.name)
                        .font(.system(.body, design: .rounded).weight(.semibold))
                    Text("\(binding.fingerCount)F")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundColor(fingerBadgeColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(fingerBadgeColor.opacity(0.15)))
                    if !binding.isEnabled {
                        Text(L10n.t("ปิด", "Off", lang: lang))
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Color.secondary.opacity(0.15)))
                    }
                }

                HStack(spacing: 5) {
                    actionIcon
                    Text(binding.action.summary(lang: lang))
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            Button(action: onEdit) {
                Image(systemName: "pencil")
                    .font(.caption)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help(L10n.t("แก้ไข", "Edit", lang: lang))

            Toggle("", isOn: Binding(get: { binding.isEnabled }, set: onToggle))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)

            Button(role: .destructive, action: onDelete) {
                Image(systemName: "trash")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.borderless)
            .help(L10n.t("ลบรูปทรง", "Delete Gesture", lang: lang))
        }
        .padding(.vertical, 2)
    }

    private var fingerBadgeColor: Color {
        switch binding.fingerCount {
        case 2: return .teal
        case 3: return .purple
        default: return .accentColor
        }
    }

    @ViewBuilder
    private var actionIcon: some View {
        if case .openApp(let bundleID, let path, _) = binding.action,
           let icon = Self.resolveAppIcon(bundleID: bundleID, path: path) {
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .frame(width: 14, height: 14)
        } else {
            Image(systemName: binding.action.systemImage)
                .font(.caption2)
                .foregroundColor(.secondary)
        }
    }

    private static func resolveAppIcon(bundleID: String, path: String?) -> NSImage? {
        if let path, FileManager.default.fileExists(atPath: path) {
            return NSWorkspace.shared.icon(forFile: path)
        }
        if !bundleID.isEmpty,
           let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            return NSWorkspace.shared.icon(forFile: url.path)
        }
        return nil
    }
}

struct GestureStrokeThumbnail: View {
    let points: [GesturePoint]
    var isEnabled: Bool = true

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(Color.secondary.opacity(0.24), lineWidth: 1)
                )

            Canvas { context, size in
                let normalized = DrawGestureRecognizer.normalize(points)
                guard normalized.count >= 2 else { return }
                let scale = min(size.width, size.height) * 0.64
                let cx = size.width / 2
                let cy = size.height / 2

                let mapped = normalized.map { p in
                    CGPoint(x: cx + CGFloat(p.x) * scale, y: cy - CGFloat(p.y) * scale)
                }

                var path = Path()
                path.move(to: mapped[0])
                for pt in mapped.dropFirst() {
                    path.addLine(to: pt)
                }

                let color: Color = isEnabled ? .accentColor : .secondary.opacity(0.55)
                context.stroke(
                    path,
                    with: .color(color),
                    style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round)
                )

                let start = mapped[0]
                context.fill(
                    Path(ellipseIn: CGRect(x: start.x - 2.3, y: start.y - 2.3, width: 4.6, height: 4.6)),
                    with: .color(color)
                )
            }
        }
    }
}

private struct DrawGestureEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    let existing: DrawGestureBinding?
    var defaultFingerCount: Int = 1
    let lang: AppLanguage
    let onSave: (DrawGestureBinding) -> Void

    @State private var name: String = ""
    @State private var fingerCount: Int = 1
    @State private var recordedPoints: [GesturePoint] = []
    @State private var actionKind: Int = 0
    @State private var appBundleID: String = "com.apple.Safari"
    @State private var appPath: String? = "/Applications/Safari.app"
    @State private var appName: String = "Safari"
    @State private var quickAction: DrawQuickAction = .paste
    @State private var customShortcut: ShortcutBinding? = nil
    @State private var textSnippet: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(
                existing == nil
                    ? L10n.t("เพิ่มรูปทรงใหม่", "New Draw Gesture", lang: lang)
                    : L10n.t("แก้ไขรูปทรง", "Edit Draw Gesture", lang: lang)
            )
            .font(.headline)

            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L10n.t("ลากวาดรูปทรงในกรอบด้านล่าง", "Draw your shape below", lang: lang))
                        .font(.caption)
                        .foregroundColor(.secondary)

                    GestureRecorderCanvas(points: $recordedPoints, lang: lang)
                        .frame(width: 190, height: 150)

                    HStack {
                        Button(L10n.t("ล้างเส้น", "Clear", lang: lang)) {
                            recordedPoints = []
                        }
                        .controlSize(.small)
                        .disabled(recordedPoints.isEmpty)

                        Spacer()

                        if recordedPoints.count >= 4 {
                            Label(
                                L10n.t("พร้อมบันทึก", "Ready", lang: lang),
                                systemImage: "checkmark.circle.fill"
                            )
                            .font(.caption2)
                            .foregroundColor(.green)
                        }
                    }
                    .frame(width: 190)
                }

                VStack(alignment: .leading, spacing: 10) {
                    TextField(
                        L10n.t("ชื่อรูปทรง (เช่น C, M, ✓)", "Gesture Name (e.g. C, M, ✓)", lang: lang),
                        text: $name
                    )
                    .textFieldStyle(.roundedBorder)

                    Picker(L10n.t("จำนวนนิ้วที่ใช้ลากวาด", "Fingers", lang: lang), selection: $fingerCount) {
                        Text(L10n.t("1 นิ้ว", "1 Finger", lang: lang)).tag(1)
                        Text(L10n.t("2 นิ้ว", "2 Fingers", lang: lang)).tag(2)
                        Text(L10n.t("3 นิ้ว", "3 Fingers", lang: lang)).tag(3)
                    }
                    .pickerStyle(.segmented)

                    Picker(L10n.t("ประเภทคำสั่ง", "Action Type", lang: lang), selection: $actionKind) {
                        Text(L10n.t("เปิดแอป", "App", lang: lang)).tag(0)
                        Text(L10n.t("คำสั่งด่วน", "Quick", lang: lang)).tag(1)
                        Text(L10n.t("คีย์ลัด", "Shortcut", lang: lang)).tag(2)
                        Text(L10n.t("ข้อความ", "Text", lang: lang)).tag(3)
                    }
                    .pickerStyle(.segmented)

                    Group {
                        if actionKind == 0 {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(spacing: 8) {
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
                                }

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
                        } else if actionKind == 2 {
                            ShortcutRecorderButton(
                                title: L10n.t("คีย์ลัดที่จะทำงาน", "Shortcut", lang: lang),
                                binding: customShortcut,
                                lang: lang
                            ) { recorded in
                                customShortcut = recorded
                            }
                        } else {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(L10n.t("ข้อความที่จะพิมพ์/วางอัตโนมัติ", "Text to insert", lang: lang))
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                TextEditor(text: $textSnippet)
                                    .font(.system(.callout))
                                    .frame(height: 82)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .stroke(Color.secondary.opacity(0.28), lineWidth: 1)
                                    )
                            }
                        }
                    }
                    .padding(.top, 4)

                    Spacer()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Divider()

            HStack {
                Spacer()
                Button(L10n.t("ยกเลิก", "Cancel", lang: lang)) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button(L10n.t("บันทึก", "Save", lang: lang)) {
                    save()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(!canSave)
            }
        }
        .padding(18)
        .frame(width: 520, height: 320)
        .onAppear {
            if let existing {
                name = existing.name
                fingerCount = existing.fingerCount
                recordedPoints = existing.templatePoints
                actionKind = existing.action.kindIndex
                switch existing.action {
                case .openApp(let bundleID, let path, let app):
                    appBundleID = bundleID
                    appPath = path
                    appName = app
                case .quickAction(let quick):
                    quickAction = quick
                case .customShortcut(let shortcut):
                    customShortcut = shortcut
                case .insertText(let text):
                    textSnippet = text
                }
            } else {
                fingerCount = defaultFingerCount
            }
        }
    }

    private var canSave: Bool {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty, recordedPoints.count >= 4 else { return false }
        if actionKind == 2 && customShortcut == nil { return false }
        if actionKind == 3 && textSnippet.isEmpty { return false }
        if actionKind == 0 && appName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return false }
        return true
    }

    private func save() {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let action: DrawGestureAction
        switch actionKind {
        case 0:
            action = .openApp(bundleIdentifier: appBundleID, appPath: appPath, appName: appName)
        case 1:
            action = .quickAction(quickAction)
        case 2:
            guard let customShortcut else { return }
            action = .customShortcut(customShortcut)
        default:
            action = .insertText(textSnippet)
        }

        let binding = DrawGestureBinding(
            id: existing?.id ?? UUID(),
            name: trimmedName,
            isEnabled: existing?.isEnabled ?? true,
            fingerCount: fingerCount,
            templatePoints: recordedPoints,
            action: action
        )
        onSave(binding)
        dismiss()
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
        if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            name = String(appName.prefix(1)).uppercased()
        }
    }
}

private struct GestureRecorderCanvas: View {
    @Binding var points: [GesturePoint]
    let lang: AppLanguage

    var body: some View {
        GeometryReader { geo in
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(nsColor: .textBackgroundColor))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Color.accentColor.opacity(0.35), lineWidth: 1)
                    )

                if points.isEmpty {
                    VStack(spacing: 4) {
                        Image(systemName: "scribble.variable")
                            .font(.title3)
                            .foregroundColor(.secondary.opacity(0.6))
                        Text(L10n.t("คลิกลากเพื่อวาด", "Drag to draw", lang: lang))
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                } else {
                    Canvas { context, size in
                        guard points.count >= 2 else { return }
                        let mapped = points.map { p in
                            CGPoint(x: CGFloat(p.x) * size.width, y: CGFloat(1.0 - p.y) * size.height)
                        }
                        var path = Path()
                        path.move(to: mapped[0])
                        for pt in mapped.dropFirst() {
                            path.addLine(to: pt)
                        }
                        context.stroke(
                            path,
                            with: .color(.accentColor),
                            style: StrokeStyle(lineWidth: 3.0, lineCap: .round, lineJoin: .round)
                        )
                        let start = mapped[0]
                        context.fill(
                            Path(ellipseIn: CGRect(x: start.x - 4, y: start.y - 4, width: 8, height: 8)),
                            with: .color(.accentColor)
                        )
                    }
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { value in
                        let nx = Float(max(0, min(1, value.location.x / max(1, geo.size.width))))
                        let ny = Float(max(0, min(1, 1.0 - (value.location.y / max(1, geo.size.height)))))
                        let pt = GesturePoint(x: nx, y: ny)
                        if value.translation == .zero || points.isEmpty {
                            points = [pt]
                        } else if let last = points.last, last.distance(to: pt) >= 0.015 {
                            points.append(pt)
                        }
                    }
            )
        }
    }
}
