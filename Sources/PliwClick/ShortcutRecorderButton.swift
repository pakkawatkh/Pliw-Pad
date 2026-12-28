import AppKit
import CoreGraphics
import SwiftUI
import PliwClickCore

/// Compact macOS shortcut capture button using a local NSEvent keyDown monitor.
struct ShortcutRecorderButton: View {
    let title: String
    let binding: ShortcutBinding?
    let lang: AppLanguage
    let onChange: (ShortcutBinding?) -> Void

    @State private var isRecording = false
    @State private var eventMonitor: Any?
    @State private var usingGlobalTap = false

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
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
                    .frame(minWidth: 112)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
            }
            .buttonStyle(.bordered)
            .tint(isRecording ? .accentColor : nil)

            if binding != nil && !isRecording {
                Button {
                    onChange(nil)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .help(L10n.t("ล้างคีย์ลัด", "Clear shortcut", lang: lang))
            }
        }
        .onDisappear {
            stopRecording()
        }
    }

    private var buttonLabel: String {
        if isRecording {
            return L10n.t("กดปุ่มที่ต้องการ...", "Press keys...", lang: lang)
        }
        if let binding {
            return binding.displayLabel
        }
        return L10n.t("บันทึกคีย์ลัด", "Record", lang: lang)
    }

    private func startRecording() {
        stopRecording()
        isRecording = true

        // Prefer HID-level CGEventTap interception so macOS system hotkeys (e.g. ⌘⌃⇧4 Screenshot)
        // are captured and swallowed before macOS executes them.
        if InputController.shared.beginShortcutRecording({ keyCode, cgFlags, chars in
            if keyCode == 53 && cgFlags.isEmpty {
                stopRecording()
                return
            }

            let nsFlags = Self.nsModifierFlags(from: cgFlags)
            let label = Self.formatShortcut(
                keyCode: keyCode,
                flags: nsFlags,
                charactersIgnoringModifiers: chars
            )
            let recorded = ShortcutBinding(
                keyCode: keyCode,
                modifiers: cgFlags.rawValue,
                displayLabel: label
            )
            onChange(recorded)
            stopRecording()
        }) {
            usingGlobalTap = true
            return
        }

        // Fallback when Accessibility permission is not yet granted
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // Escape cancels recording
            if event.keyCode == 53 && event.modifierFlags.intersection(.deviceIndependentFlagsMask).isEmpty {
                stopRecording()
                return nil
            }

            let cgFlags = Self.cgEventFlags(from: event.modifierFlags)
            let label = Self.formatShortcut(keyCode: event.keyCode, flags: event.modifierFlags, charactersIgnoringModifiers: event.charactersIgnoringModifiers)
            let recorded = ShortcutBinding(
                keyCode: event.keyCode,
                modifiers: cgFlags.rawValue,
                displayLabel: label
            )
            onChange(recorded)
            stopRecording()
            return nil
        }
    }

    private func stopRecording() {
        isRecording = false
        if usingGlobalTap {
            InputController.shared.endShortcutRecording()
            usingGlobalTap = false
        }
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
            eventMonitor = nil
        }
    }

    private static func nsModifierFlags(from flags: CGEventFlags) -> NSEvent.ModifierFlags {
        var result: NSEvent.ModifierFlags = []
        if flags.contains(.maskControl) { result.insert(.control) }
        if flags.contains(.maskAlternate) { result.insert(.option) }
        if flags.contains(.maskShift) { result.insert(.shift) }
        if flags.contains(.maskCommand) { result.insert(.command) }
        return result
    }

    private static func cgEventFlags(from flags: NSEvent.ModifierFlags) -> CGEventFlags {
        var result: CGEventFlags = []
        if flags.contains(.control) { result.insert(.maskControl) }
        if flags.contains(.option) { result.insert(.maskAlternate) }
        if flags.contains(.shift) { result.insert(.maskShift) }
        if flags.contains(.command) { result.insert(.maskCommand) }
        return result
    }

    private static func formatShortcut(
        keyCode: UInt16,
        flags: NSEvent.ModifierFlags,
        charactersIgnoringModifiers: String?
    ) -> String {
        var parts = ""
        if flags.contains(.control) { parts += "⌃" }
        if flags.contains(.option) { parts += "⌥" }
        if flags.contains(.shift) { parts += "⇧" }
        if flags.contains(.command) { parts += "⌘" }

        let keyName: String
        switch keyCode {
        case 36: keyName = "↩"
        case 48: keyName = "⇥"
        case 49: keyName = "Space"
        case 51: keyName = "⌫"
        case 53: keyName = "⎋"
        case 123: keyName = "←"
        case 124: keyName = "→"
        case 125: keyName = "↓"
        case 126: keyName = "↑"
        case 122: keyName = "F1"
        case 120: keyName = "F2"
        case 99: keyName = "F3"
        case 118: keyName = "F4"
        case 96: keyName = "F5"
        case 97: keyName = "F6"
        case 98: keyName = "F7"
        case 100: keyName = "F8"
        case 101: keyName = "F9"
        case 109: keyName = "F10"
        case 103: keyName = "F11"
        case 111: keyName = "F12"
        default:
            if let chars = charactersIgnoringModifiers?.trimmingCharacters(in: .whitespacesAndNewlines),
               !chars.isEmpty {
                keyName = chars.uppercased()
            } else {
                keyName = "#\(keyCode)"
            }
        }

        return parts + keyName
    }
}
