import Foundation

public enum TrackpadEdge: String, CaseIterable, Codable, Sendable, Identifiable, Hashable {
    case left
    case right
    case top
    case bottom

    public var id: String { rawValue }

    public var isVertical: Bool {
        self == .left || self == .right
    }

    public func displayName(lang: AppLanguage) -> String {
        switch self {
        case .left: return L10n.t("ขอบซ้าย", "Left Edge", lang: lang)
        case .right: return L10n.t("ขอบขวา", "Right Edge", lang: lang)
        case .top: return L10n.t("ขอบบน", "Top Edge", lang: lang)
        case .bottom: return L10n.t("ขอบล่าง", "Bottom Edge", lang: lang)
        }
    }

    public func positiveDirectionLabel(lang: AppLanguage) -> String {
        if isVertical {
            return L10n.t("เลื่อนขึ้น (+)", "Slide Up (+)", lang: lang)
        } else {
            return L10n.t("เลื่อนขวา (+)", "Slide Right (+)", lang: lang)
        }
    }

    public func negativeDirectionLabel(lang: AppLanguage) -> String {
        if isVertical {
            return L10n.t("เลื่อนลง (-)", "Slide Down (-)", lang: lang)
        } else {
            return L10n.t("เลื่อนซ้าย (-)", "Slide Left (-)", lang: lang)
        }
    }
}

public enum EdgeActionPreset: String, CaseIterable, Codable, Sendable, Identifiable {
    case volume
    case displayBrightness
    case keyboardBrightness
    case mediaTrack
    case zoom
    case switchTab
    case navigateForwardBack
    case customShortcut

    public var id: String { rawValue }

    /// Discrete actions require a slightly larger step distance so a single slide
    /// doesn't skip multiple tracks or tabs unintentionally.
    public var isDiscrete: Bool {
        switch self {
        case .volume, .displayBrightness, .keyboardBrightness:
            return false
        case .mediaTrack, .zoom, .switchTab, .navigateForwardBack, .customShortcut:
            return true
        }
    }

    public var systemImage: String {
        switch self {
        case .volume: return "speaker.wave.2"
        case .displayBrightness: return "sun.max"
        case .keyboardBrightness: return "light.max"
        case .mediaTrack: return "forward.end"
        case .zoom: return "magnifyingglass"
        case .switchTab: return "rectangle.stack"
        case .navigateForwardBack: return "arrow.left.arrow.right"
        case .customShortcut: return "keyboard"
        }
    }

    public func displayName(lang: AppLanguage) -> String {
        switch self {
        case .volume:
            return L10n.t("ปรับระดับเสียง", "Volume", lang: lang)
        case .displayBrightness:
            return L10n.t("ปรับความสว่างหน้าจอ", "Screen Brightness", lang: lang)
        case .keyboardBrightness:
            return L10n.t("ปรับไฟคีย์บอร์ด", "Keyboard Backlight", lang: lang)
        case .mediaTrack:
            return L10n.t("เปลี่ยนเพลง (ถัดไป / ก่อนหน้า)", "Media Track (Next / Prev)", lang: lang)
        case .zoom:
            return L10n.t("ซูมเข้า / ออก (⌘+ / ⌘-)", "Zoom In / Out (⌘+ / ⌘-)", lang: lang)
        case .switchTab:
            return L10n.t("สลับแท็บ (⌃⇥ / ⌃⇧⇥)", "Switch Tab (⌃⇥ / ⌃⇧⇥)", lang: lang)
        case .navigateForwardBack:
            return L10n.t("ไปข้างหน้า / ย้อนกลับ (ปุ่มข้างเมาส์)", "Forward / Back (Mouse Side Buttons)", lang: lang)
        case .customShortcut:
            return L10n.t("คีย์ลัดอิสระ (Custom Shortcut)", "Custom Shortcut", lang: lang)
        }
    }

    public func shortName(lang: AppLanguage) -> String {
        switch self {
        case .volume: return L10n.t("เสียง", "Volume", lang: lang)
        case .displayBrightness: return L10n.t("แสงจอ", "Brightness", lang: lang)
        case .keyboardBrightness: return L10n.t("ไฟคีย์บอร์ด", "Backlight", lang: lang)
        case .mediaTrack: return L10n.t("เพลง", "Media", lang: lang)
        case .zoom: return L10n.t("ซูม", "Zoom", lang: lang)
        case .switchTab: return L10n.t("แท็บ", "Tabs", lang: lang)
        case .navigateForwardBack: return L10n.t("หน้า/หลัง", "Back/Fwd", lang: lang)
        case .customShortcut: return L10n.t("คีย์ลัด", "Shortcut", lang: lang)
        }
    }
}

public struct ShortcutBinding: Codable, Sendable, Equatable {
    public var keyCode: UInt16
    public var modifiers: UInt64
    public var displayLabel: String

    public init(keyCode: UInt16, modifiers: UInt64, displayLabel: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.displayLabel = displayLabel
    }
}

/// Action configuration for a single finger-count slot (1-finger or 2-finger) on an edge.
public struct EdgeSlotConfig: Codable, Sendable, Equatable {
    public var isEnabled: Bool
    public var preset: EdgeActionPreset
    public var invertDirection: Bool
    public var customPositiveShortcut: ShortcutBinding?
    public var customNegativeShortcut: ShortcutBinding?

    public init(
        isEnabled: Bool,
        preset: EdgeActionPreset,
        invertDirection: Bool = false,
        customPositiveShortcut: ShortcutBinding? = nil,
        customNegativeShortcut: ShortcutBinding? = nil
    ) {
        self.isEnabled = isEnabled
        self.preset = preset
        self.invertDirection = invertDirection
        self.customPositiveShortcut = customPositiveShortcut
        self.customNegativeShortcut = customNegativeShortcut
    }
}

/// Independent 1-finger and 2-finger slider configurations for a single trackpad edge.
public struct EdgeBindingConfig: Codable, Sendable, Equatable {
    public var oneFinger: EdgeSlotConfig
    public var twoFinger: EdgeSlotConfig

    public init(oneFinger: EdgeSlotConfig, twoFinger: EdgeSlotConfig) {
        self.oneFinger = oneFinger
        self.twoFinger = twoFinger
    }

    public var hasAnyEnabled: Bool {
        oneFinger.isEnabled || twoFinger.isEnabled
    }

    public func slot(forFingers count: Int) -> EdgeSlotConfig? {
        switch count {
        case 1: return oneFinger
        case 2: return twoFinger
        default: return nil
        }
    }

    public mutating func updateSlot(forFingers count: Int, _ mutate: (inout EdgeSlotConfig) -> Void) {
        switch count {
        case 1: mutate(&oneFinger)
        case 2: mutate(&twoFinger)
        default: break
        }
    }

    public static func defaultBinding(for edge: TrackpadEdge) -> EdgeBindingConfig {
        switch edge {
        case .right:
            return EdgeBindingConfig(
                oneFinger: EdgeSlotConfig(isEnabled: true, preset: .volume),
                twoFinger: EdgeSlotConfig(isEnabled: false, preset: .mediaTrack)
            )
        case .left:
            return EdgeBindingConfig(
                oneFinger: EdgeSlotConfig(isEnabled: true, preset: .displayBrightness),
                twoFinger: EdgeSlotConfig(isEnabled: false, preset: .zoom)
            )
        case .top:
            return EdgeBindingConfig(
                oneFinger: EdgeSlotConfig(isEnabled: true, preset: .keyboardBrightness),
                twoFinger: EdgeSlotConfig(isEnabled: false, preset: .switchTab)
            )
        case .bottom:
            return EdgeBindingConfig(
                oneFinger: EdgeSlotConfig(isEnabled: false, preset: .switchTab),
                twoFinger: EdgeSlotConfig(isEnabled: false, preset: .mediaTrack)
            )
        }
    }

    public static var defaults: [TrackpadEdge: EdgeBindingConfig] {
        var map: [TrackpadEdge: EdgeBindingConfig] = [:]
        for edge in TrackpadEdge.allCases {
            map[edge] = defaultBinding(for: edge)
        }
        return map
    }
}

/// Sensitivity preset for distinguishing finger touches from accidental palm / thenar contacts
/// on trackpad edges using MultitouchSupport contact ellipse geometry (majorAxis / minorAxis in mm)
/// and total contact size.
public enum EdgePalmRejectionLevel: String, CaseIterable, Codable, Sendable, Identifiable {
    case low
    case balanced
    case strict

    public var id: String { rawValue }

    public var maxMajorAxis: Float {
        switch self {
        case .low: return 20.0
        case .balanced: return 16.5
        case .strict: return 14.0
        }
    }

    public var maxMinorAxis: Float {
        switch self {
        case .low: return 15.0
        case .balanced: return 12.5
        case .strict: return 10.5
        }
    }

    public var maxTotalSize: Float {
        switch self {
        case .low: return 3.2
        case .balanced: return 2.4
        case .strict: return 1.8
        }
    }

    public func isLikelyPalm(_ touch: NormalizedTouchPoint) -> Bool {
        touch.majorAxis > maxMajorAxis
            || touch.minorAxis > maxMinorAxis
            || touch.totalSize > maxTotalSize
    }

    public func displayName(lang: AppLanguage) -> String {
        switch self {
        case .low: return L10n.t("ผ่อนปรน", "Low", lang: lang)
        case .balanced: return L10n.t("สมดุล", "Balanced", lang: lang)
        case .strict: return L10n.t("เข้มงวด", "Strict", lang: lang)
        }
    }
}
