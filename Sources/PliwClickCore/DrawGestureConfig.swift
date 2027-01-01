import Foundation

/// Normalized 2D point in trackpad space (`x`: 0 left → 1 right, `y`: 0 bottom → 1 top).
public struct GesturePoint: Codable, Sendable, Equatable {
    public var x: Float
    public var y: Float

    public init(x: Float, y: Float) {
        self.x = x
        self.y = y
    }

    public func distance(to other: GesturePoint) -> Float {
        let dx = other.x - x
        let dy = other.y - y
        return (dx * dx + dy * dy).squareRoot()
    }
}

/// Modifier key combination that must be held down to draw a trackpad gesture.
public enum DrawTriggerModifier: String, CaseIterable, Codable, Sendable, Identifiable {
    case control
    case option
    case command
    case shift
    case fn
    case controlOption
    case controlCommand
    case controlShift
    case optionCommand
    case optionShift
    case shiftCommand

    public var id: String { rawValue }

    // CGEventFlags raw bit masks (defined directly so PliwClickCore stays free of AppKit)
    public static let maskShift: UInt64 = 1 << 17
    public static let maskControl: UInt64 = 1 << 18
    public static let maskAlternate: UInt64 = 1 << 19
    public static let maskCommand: UInt64 = 1 << 20
    public static let maskSecondaryFn: UInt64 = 1 << 23
    public static let relevantModifierMask: UInt64 =
        maskShift | maskControl | maskAlternate | maskCommand | maskSecondaryFn

    public var requiredFlagsRaw: UInt64 {
        switch self {
        case .control: return Self.maskControl
        case .option: return Self.maskAlternate
        case .command: return Self.maskCommand
        case .shift: return Self.maskShift
        case .fn: return Self.maskSecondaryFn
        case .controlOption: return Self.maskControl | Self.maskAlternate
        case .controlCommand: return Self.maskControl | Self.maskCommand
        case .controlShift: return Self.maskControl | Self.maskShift
        case .optionCommand: return Self.maskAlternate | Self.maskCommand
        case .optionShift: return Self.maskAlternate | Self.maskShift
        case .shiftCommand: return Self.maskShift | Self.maskCommand
        }
    }

    /// Returns true when the held modifier flags match this trigger exactly.
    public func matches(cgFlagsRaw: UInt64) -> Bool {
        (cgFlagsRaw & Self.relevantModifierMask) == requiredFlagsRaw
    }

    public var symbolLabel: String {
        switch self {
        case .control: return "⌃"
        case .option: return "⌥"
        case .command: return "⌘"
        case .shift: return "⇧"
        case .fn: return "Fn"
        case .controlOption: return "⌃⌥"
        case .controlCommand: return "⌃⌘"
        case .controlShift: return "⌃⇧"
        case .optionCommand: return "⌥⌘"
        case .optionShift: return "⌥⇧"
        case .shiftCommand: return "⇧⌘"
        }
    }

    public func displayName(lang: AppLanguage) -> String {
        switch self {
        case .control: return L10n.t("⌃ Control", "⌃ Control", lang: lang)
        case .option: return L10n.t("⌥ Option", "⌥ Option", lang: lang)
        case .command: return L10n.t("⌘ Command", "⌘ Command", lang: lang)
        case .shift: return L10n.t("⇧ Shift", "⇧ Shift", lang: lang)
        case .fn: return L10n.t("Fn (Globe)", "Fn (Globe)", lang: lang)
        case .controlOption: return L10n.t("⌃⌥ Control + Option", "⌃⌥ Control + Option", lang: lang)
        case .controlCommand: return L10n.t("⌃⌘ Control + Command", "⌃⌘ Control + Command", lang: lang)
        case .controlShift: return L10n.t("⌃⇧ Control + Shift", "⌃⇧ Control + Shift", lang: lang)
        case .optionCommand: return L10n.t("⌥⌘ Option + Command", "⌥⌘ Option + Command", lang: lang)
        case .optionShift: return L10n.t("⌥⇧ Option + Shift", "⌥⇧ Option + Shift", lang: lang)
        case .shiftCommand: return L10n.t("⇧⌘ Shift + Command", "⇧⌘ Shift + Command", lang: lang)
        }
    }
}

/// Arbitrary custom trigger shortcut supporting modifier-only holds (e.g. `⌃⇧`, `Fn`)
/// or single-key / modifier+key holds (e.g. `Space`, `F13`, `⌃Space`, `⌥D`).
public struct DrawTriggerShortcut: Codable, Sendable, Equatable {
    public var modifiers: UInt64
    public var keyCode: UInt16?
    public var displayLabel: String

    public init(modifiers: UInt64, keyCode: UInt16? = nil, displayLabel: String) {
        self.modifiers = modifiers & DrawTriggerModifier.relevantModifierMask
        self.keyCode = keyCode
        self.displayLabel = displayLabel
    }

    public func matches(cgFlagsRaw: UInt64, pressedKeyCodes: Set<UInt16> = []) -> Bool {
        let heldMods = cgFlagsRaw & DrawTriggerModifier.relevantModifierMask
        if let keyCode {
            return heldMods == modifiers && pressedKeyCodes.contains(keyCode)
        }
        guard modifiers != 0 else { return false }
        return heldMods == modifiers
    }
}

/// Built-in common macOS actions that can be bound to any drawn gesture.
public enum DrawQuickAction: String, CaseIterable, Codable, Sendable, Identifiable {
    case copy
    case paste
    case cut
    case undo
    case redo
    case newTab
    case closeWindow
    case screenshot
    case screenshotCopy
    case screenshotFullCopy
    case togglePliwShelf

    public var id: String { rawValue }

    private static let maskShift: UInt64 = 1 << 17
    private static let maskControl: UInt64 = 1 << 18
    private static let maskCommand: UInt64 = 1 << 20

    public var keyCode: UInt16 {
        switch self {
        case .copy: return 8         // C
        case .paste: return 9        // V
        case .cut: return 7          // X
        case .undo: return 6         // Z
        case .redo: return 6         // Z (with Shift)
        case .newTab: return 17      // T
        case .closeWindow: return 13 // W
        case .screenshot: return 21  // 4
        case .screenshotCopy: return 21     // 4
        case .screenshotFullCopy: return 20 // 3
        case .togglePliwShelf: return 0
        }
    }

    public var modifiers: UInt64 {
        switch self {
        case .copy, .paste, .cut, .undo, .newTab, .closeWindow:
            return Self.maskCommand
        case .redo, .screenshot:
            return Self.maskCommand | Self.maskShift
        case .screenshotCopy, .screenshotFullCopy:
            return Self.maskControl | Self.maskCommand | Self.maskShift
        case .togglePliwShelf:
            return 0
        }
    }

    public var systemImage: String {
        switch self {
        case .copy: return "doc.on.doc"
        case .paste: return "doc.on.clipboard"
        case .cut: return "scissors"
        case .undo: return "arrow.uturn.backward"
        case .redo: return "arrow.uturn.forward"
        case .newTab: return "plus.square.on.square"
        case .closeWindow: return "xmark.rectangle"
        case .screenshot: return "camera.viewfinder"
        case .screenshotCopy: return "rectangle.dashed.and.paperclip"
        case .screenshotFullCopy: return "doc.on.clipboard.fill"
        case .togglePliwShelf: return "tray.and.arrow.down.fill"
        }
    }

    public func displayName(lang: AppLanguage) -> String {
        switch self {
        case .copy: return L10n.t("คัดลอก (⌘C)", "Copy (⌘C)", lang: lang)
        case .paste: return L10n.t("วาง (⌘V)", "Paste (⌘V)", lang: lang)
        case .cut: return L10n.t("ตัด (⌘X)", "Cut (⌘X)", lang: lang)
        case .undo: return L10n.t("เลิกทำ (⌘Z)", "Undo (⌘Z)", lang: lang)
        case .redo: return L10n.t("ทำซ้ำ (⌘⇧Z)", "Redo (⌘⇧Z)", lang: lang)
        case .newTab: return L10n.t("แท็บใหม่ (⌘T)", "New Tab (⌘T)", lang: lang)
        case .closeWindow: return L10n.t("ปิดแท็บ / หน้าต่าง (⌘W)", "Close Tab / Window (⌘W)", lang: lang)
        case .screenshot: return L10n.t("จับภาพหน้าจอ (⌘⇧4)", "Screenshot (⌘⇧4)", lang: lang)
        case .screenshotCopy: return L10n.t("แคปบางส่วน → Copy (⌃⌘⇧4)", "Screenshot Area → Copy (⌃⌘⇧4)", lang: lang)
        case .screenshotFullCopy: return L10n.t("แคปทั้งจอ → Copy (⌃⌘⇧3)", "Screenshot Full → Copy (⌃⌘⇧3)", lang: lang)
        case .togglePliwShelf: return L10n.t("เปิด/ปิด Pliw Shelf", "Toggle Pliw Shelf", lang: lang)
        }
    }

    public func shortName(lang: AppLanguage) -> String {
        switch self {
        case .copy: return L10n.t("คัดลอก", "Copy", lang: lang)
        case .paste: return L10n.t("วาง", "Paste", lang: lang)
        case .cut: return L10n.t("ตัด", "Cut", lang: lang)
        case .undo: return L10n.t("เลิกทำ", "Undo", lang: lang)
        case .redo: return L10n.t("ทำซ้ำ", "Redo", lang: lang)
        case .newTab: return L10n.t("แท็บใหม่", "New Tab", lang: lang)
        case .closeWindow: return L10n.t("ปิดหน้าต่าง", "Close", lang: lang)
        case .screenshot: return L10n.t("แคปจอ", "Screenshot", lang: lang)
        case .screenshotCopy: return L10n.t("แคป → Copy", "Area Copy", lang: lang)
        case .screenshotFullCopy: return L10n.t("แคปทั้งจอ → Copy", "Full Copy", lang: lang)
        case .togglePliwShelf: return "Pliw Shelf"
        }
    }
}

/// Action executed when a drawn trackpad gesture matches a binding.
public enum DrawGestureAction: Codable, Sendable, Equatable {
    case openApp(bundleIdentifier: String, appPath: String?, appName: String)
    case quickAction(DrawQuickAction)
    case customShortcut(ShortcutBinding)
    case insertText(String)

    public var systemImage: String {
        switch self {
        case .openApp:
            return "app.badge"
        case .quickAction(let quick):
            return quick.systemImage
        case .customShortcut:
            return "keyboard"
        case .insertText:
            return "text.cursor"
        }
    }

    public func summary(lang: AppLanguage) -> String {
        switch self {
        case .openApp(_, _, let appName):
            return L10n.t("เปิด \(appName)", "Open \(appName)", lang: lang)
        case .quickAction(let quick):
            return quick.displayName(lang: lang)
        case .customShortcut(let shortcut):
            return shortcut.displayLabel
        case .insertText(let text):
            let singleLine = text
                .replacingOccurrences(of: "\n", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let preview = singleLine.count > 22 ? String(singleLine.prefix(22)) + "…" : singleLine
            return L10n.t("ข้อความ: \(preview)", "Text: \(preview)", lang: lang)
        }
    }

    public var kindIndex: Int {
        switch self {
        case .openApp: return 0
        case .quickAction: return 1
        case .customShortcut: return 2
        case .insertText: return 3
        }
    }
}

/// A single user-configurable draw gesture mapping a template stroke to an action.
public struct DrawGestureBinding: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var name: String
    public var isEnabled: Bool
    public var fingerCount: Int
    public var templatePoints: [GesturePoint]
    public var action: DrawGestureAction

    public init(
        id: UUID = UUID(),
        name: String,
        isEnabled: Bool = true,
        fingerCount: Int = 1,
        templatePoints: [GesturePoint],
        action: DrawGestureAction
    ) {
        self.id = id
        self.name = name
        self.isEnabled = isEnabled
        self.fingerCount = min(max(fingerCount, 1), 3)
        self.templatePoints = templatePoints
        self.action = action
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, isEnabled, fingerCount, templatePoints, action
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.name = try container.decode(String.self, forKey: .name)
        self.isEnabled = try container.decode(Bool.self, forKey: .isEnabled)
        let rawFingers = try container.decodeIfPresent(Int.self, forKey: .fingerCount) ?? 1
        self.fingerCount = min(max(rawFingers, 1), 3)
        self.templatePoints = try container.decode([GesturePoint].self, forKey: .templatePoints)
        self.action = try container.decode(DrawGestureAction.self, forKey: .action)
    }

    public static let defaults: [DrawGestureBinding] = [
        DrawGestureBinding(
            id: UUID(uuidString: "A1B2C3D4-1001-4000-8000-000000000001")!,
            name: "C",
            isEnabled: true,
            templatePoints: DrawGestureTemplates.letterC,
            action: .openApp(
                bundleIdentifier: "com.apple.Safari",
                appPath: "/Applications/Safari.app",
                appName: "Safari"
            )
        ),
        DrawGestureBinding(
            id: UUID(uuidString: "A1B2C3D4-1002-4000-8000-000000000002")!,
            name: "L",
            isEnabled: true,
            templatePoints: DrawGestureTemplates.letterL,
            action: .openApp(
                bundleIdentifier: "com.apple.Terminal",
                appPath: "/System/Applications/Utilities/Terminal.app",
                appName: "Terminal"
            )
        ),
        DrawGestureBinding(
            id: UUID(uuidString: "A1B2C3D4-1003-4000-8000-000000000003")!,
            name: "O",
            isEnabled: true,
            templatePoints: DrawGestureTemplates.letterO,
            action: .openApp(
                bundleIdentifier: "com.apple.finder",
                appPath: "/System/Library/CoreServices/Finder.app",
                appName: "Finder"
            )
        ),
        DrawGestureBinding(
            id: UUID(uuidString: "A1B2C3D4-1004-4000-8000-000000000004")!,
            name: "V",
            isEnabled: true,
            templatePoints: DrawGestureTemplates.letterV,
            action: .quickAction(.paste)
        ),
        DrawGestureBinding(
            id: UUID(uuidString: "A1B2C3D4-1005-4000-8000-000000000005")!,
            name: "Z",
            isEnabled: true,
            templatePoints: DrawGestureTemplates.letterZ,
            action: .quickAction(.undo)
        )
    ]
}

/// Deterministic unistroke templates in trackpad coordinates (`y` increases upward).
public enum DrawGestureTemplates {
    /// Arc drawn counter-clockwise from top-right to bottom-right ("C").
    public static let letterC: [GesturePoint] = {
        let count = 32
        let startAngle: Float = 0.22 * .pi
        let endAngle: Float = 1.78 * .pi
        return (0..<count).map { i in
            let t = Float(i) / Float(count - 1)
            let angle = startAngle + t * (endAngle - startAngle)
            return GesturePoint(x: 0.5 + 0.35 * cos(angle), y: 0.5 + 0.35 * sin(angle))
        }
    }()

    /// Vertical stroke down then horizontal stroke right ("L").
    public static let letterL: [GesturePoint] = {
        var pts: [GesturePoint] = []
        for i in 0...12 {
            let t = Float(i) / 12.0
            pts.append(GesturePoint(x: 0.25, y: 0.85 - t * 0.70))
        }
        for i in 1...12 {
            let t = Float(i) / 12.0
            pts.append(GesturePoint(x: 0.25 + t * 0.55, y: 0.15))
        }
        return pts
    }()

    /// Closed circle drawn counter-clockwise starting from top ("O").
    public static let letterO: [GesturePoint] = {
        let count = 40
        return (0..<count).map { i in
            let t = Float(i) / Float(count - 1)
            let angle = Float.pi / 2.0 + t * (2.0 * .pi)
            return GesturePoint(x: 0.5 + 0.35 * cos(angle), y: 0.5 + 0.35 * sin(angle))
        }
    }()

    /// Down-right then up-right chevron ("V").
    public static let letterV: [GesturePoint] = {
        var pts: [GesturePoint] = []
        for i in 0...12 {
            let t = Float(i) / 12.0
            pts.append(GesturePoint(x: 0.20 + t * 0.30, y: 0.82 - t * 0.64))
        }
        for i in 1...12 {
            let t = Float(i) / 12.0
            pts.append(GesturePoint(x: 0.50 + t * 0.30, y: 0.18 + t * 0.64))
        }
        return pts
    }()

    /// Top horizontal, diagonal down-left, bottom horizontal ("Z").
    public static let letterZ: [GesturePoint] = {
        var pts: [GesturePoint] = []
        for i in 0...8 {
            let t = Float(i) / 8.0
            pts.append(GesturePoint(x: 0.20 + t * 0.60, y: 0.82))
        }
        for i in 1...10 {
            let t = Float(i) / 10.0
            pts.append(GesturePoint(x: 0.80 - t * 0.60, y: 0.82 - t * 0.64))
        }
        for i in 1...8 {
            let t = Float(i) / 8.0
            pts.append(GesturePoint(x: 0.20 + t * 0.60, y: 0.18))
        }
        return pts
    }()
}
