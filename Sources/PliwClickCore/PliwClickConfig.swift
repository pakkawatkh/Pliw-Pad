import Foundation
import CoreFoundation

public enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case th
    case en

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .th: return "ไทย (Thai)"
        case .en: return "English"
        }
    }

    public static var systemDefault: AppLanguage {
        let preferred = Locale.preferredLanguages.first?.lowercased() ?? "en"
        return preferred.hasPrefix("th") ? .th : .en
    }
}

public enum BrowserRegistry {
    private static let exactBundleIDs: Set<String> = [
        "com.google.chrome",
        "com.google.chrome.canary",
        "com.google.chrome.beta",
        "com.google.chrome.dev",
        "com.apple.safari",
        "com.apple.safaritechnologypreview",
        "company.thebrowser.browser",
        "company.thebrowser.dia",
        "com.brave.browser",
        "com.brave.browser.beta",
        "com.brave.browser.nightly",
        "com.microsoft.edgemac",
        "com.microsoft.edgemac.beta",
        "com.microsoft.edgemac.dev",
        "com.microsoft.edgemac.canary",
        "org.mozilla.firefox",
        "org.mozilla.firefoxdeveloperedition",
        "org.mozilla.nightly",
        "app.zen-browser.zen",
        "com.operasoftware.opera",
        "com.operasoftware.operagx",
        "com.vivaldi.vivaldi",
        "com.kagi.kagimacos",
        "org.chromium.chromium",
        "com.sigmaos.sigmaos.macos"
    ]

    public static func isBrowser(bundleID: String?) -> Bool {
        guard let id = bundleID?.lowercased(), !id.isEmpty else { return false }
        return exactBundleIDs.contains(id)
    }
}

/// Immutable thread-safe snapshot read from high-frequency CGEventTap & Multitouch callbacks.
public struct ConfigSnapshot: Sendable, Equatable {
    public var isEnabled: Bool
    public var minimumFingers: Int
    public var allowMoreFingers: Bool
    public var tapToClick: Bool
    public var maxTapDurationSec: TimeInterval
    public var maxTapDistance: Float
    public var palmRejectionMargin: Float
    public var autoscrollEnabled: Bool
    public var autoscrollBrowsersOnly: Bool
    public var autoscrollForPhysicalMouse: Bool
    public var autoscrollSpeed: Double
    public var autoscrollDeadzone: Double
    public var autoscrollDragThreshold: Double
    public var autoscrollHorizontalEnabled: Bool
    public var autoscrollInvertDirection: Bool
    public var ignoredAppBundles: Set<String>
    public var autoscrollIgnoredBundles: Set<String>
    public var edgeSlidersEnabled: Bool
    public var edgeZoneWidth: Float
    public var edgeStepDistance: Float
    public var edgeBindings: [TrackpadEdge: EdgeBindingConfig]
    public var edgePalmRejectionEnabled: Bool
    public var edgePalmRejectionLevel: EdgePalmRejectionLevel
    public var edgeDisableWhileTyping: Bool
    public var edgeTypingCooldownSec: TimeInterval
    public var drawGesturesEnabled: Bool
    public var drawTriggerModifier: DrawTriggerModifier
    public var drawTriggerCustomShortcut: DrawTriggerShortcut?
    public var drawMinScore: Float
    public var drawBindings: [DrawGestureBinding]
    public var doubleClickShortcutEnabled: Bool
    public var doubleClickShortcut: ShortcutBinding?
    public var doubleClickAction: DrawGestureAction?
    public var doubleClickIntervalSec: TimeInterval

    public var effectiveDoubleClickAction: DrawGestureAction? {
        if let doubleClickAction {
            if case .insertText(let text) = doubleClickAction, text.isEmpty {
                return nil
            }
            return doubleClickAction
        }
        if let doubleClickShortcut {
            return .customShortcut(doubleClickShortcut)
        }
        return nil
    }

    public func isDrawTriggerHeld(cgFlagsRaw: UInt64, pressedKeyCodes: Set<UInt16> = []) -> Bool {
        if let custom = drawTriggerCustomShortcut {
            return custom.matches(cgFlagsRaw: cgFlagsRaw, pressedKeyCodes: pressedKeyCodes)
        }
        return drawTriggerModifier.matches(cgFlagsRaw: cgFlagsRaw)
    }

    public init(
        isEnabled: Bool = true,
        minimumFingers: Int = 3,
        allowMoreFingers: Bool = false,
        tapToClick: Bool = true,
        maxTapDurationSec: TimeInterval = 0.30,
        maxTapDistance: Float = 0.05,
        palmRejectionMargin: Float = 0.04,
        autoscrollEnabled: Bool = true,
        autoscrollBrowsersOnly: Bool = true,
        autoscrollForPhysicalMouse: Bool = true,
        autoscrollSpeed: Double = 1.0,
        autoscrollDeadzone: Double = 14.0,
        autoscrollDragThreshold: Double = 8.0,
        autoscrollHorizontalEnabled: Bool = true,
        autoscrollInvertDirection: Bool = false,
        ignoredAppBundles: Set<String> = [],
        autoscrollIgnoredBundles: Set<String> = [],
        edgeSlidersEnabled: Bool = true,
        edgeZoneWidth: Float = 0.05,
        edgeStepDistance: Float = 0.055,
        edgeBindings: [TrackpadEdge: EdgeBindingConfig] = EdgeBindingConfig.defaults,
        edgePalmRejectionEnabled: Bool = true,
        edgePalmRejectionLevel: EdgePalmRejectionLevel = .balanced,
        edgeDisableWhileTyping: Bool = true,
        edgeTypingCooldownSec: TimeInterval = 0.40,
        drawGesturesEnabled: Bool = true,
        drawTriggerModifier: DrawTriggerModifier = .control,
        drawTriggerCustomShortcut: DrawTriggerShortcut? = nil,
        drawMinScore: Float = 0.62,
        drawBindings: [DrawGestureBinding] = DrawGestureBinding.defaults,
        doubleClickShortcutEnabled: Bool = false,
        doubleClickShortcut: ShortcutBinding? = nil,
        doubleClickAction: DrawGestureAction? = nil,
        doubleClickIntervalSec: TimeInterval = 0.35
    ) {
        self.isEnabled = isEnabled
        self.minimumFingers = minimumFingers
        self.allowMoreFingers = allowMoreFingers
        self.tapToClick = tapToClick
        self.maxTapDurationSec = maxTapDurationSec
        self.maxTapDistance = maxTapDistance
        self.palmRejectionMargin = palmRejectionMargin
        self.autoscrollEnabled = autoscrollEnabled
        self.autoscrollBrowsersOnly = autoscrollBrowsersOnly
        self.autoscrollForPhysicalMouse = autoscrollForPhysicalMouse
        self.autoscrollSpeed = autoscrollSpeed
        self.autoscrollDeadzone = autoscrollDeadzone
        self.autoscrollDragThreshold = autoscrollDragThreshold
        self.autoscrollHorizontalEnabled = autoscrollHorizontalEnabled
        self.autoscrollInvertDirection = autoscrollInvertDirection
        self.ignoredAppBundles = ignoredAppBundles
        self.autoscrollIgnoredBundles = autoscrollIgnoredBundles
        self.edgeSlidersEnabled = edgeSlidersEnabled
        self.edgeZoneWidth = edgeZoneWidth
        self.edgeStepDistance = edgeStepDistance
        self.edgeBindings = edgeBindings
        self.edgePalmRejectionEnabled = edgePalmRejectionEnabled
        self.edgePalmRejectionLevel = edgePalmRejectionLevel
        self.edgeDisableWhileTyping = edgeDisableWhileTyping
        self.edgeTypingCooldownSec = edgeTypingCooldownSec
        self.drawGesturesEnabled = drawGesturesEnabled
        self.drawTriggerModifier = drawTriggerModifier
        self.drawTriggerCustomShortcut = drawTriggerCustomShortcut
        self.drawMinScore = drawMinScore
        self.drawBindings = drawBindings
        self.doubleClickShortcutEnabled = doubleClickShortcutEnabled
        self.doubleClickShortcut = doubleClickShortcut
        self.doubleClickAction = doubleClickAction
        self.doubleClickIntervalSec = doubleClickIntervalSec
    }
}

public final class PliwClickConfig: ObservableObject {
    public static let shared = PliwClickConfig()

    private let defaults: UserDefaults
    private let lock = NSLock()
    private var _snapshot: ConfigSnapshot

    private enum Keys {
        static let language = "appLanguage"
        static let isEnabled = "isEnabled"
        static let minimumFingers = "minimumFingers"
        static let allowMoreFingers = "allowMoreFingers"
        static let tapToClick = "tapToClick"
        static let maxTapDurationMs = "maxTapDurationMs"
        static let maxTapDistance = "maxTapDistance"
        static let palmRejectionMargin = "palmRejectionMargin"
        static let autoscrollEnabled = "autoscrollEnabled"
        static let legacyAutoscrollMode = "autoscrollMode"
        static let autoscrollBrowsersOnly = "autoscrollBrowsersOnly"
        static let autoscrollForPhysicalMouse = "autoscrollForPhysicalMouse"
        static let autoscrollSpeed = "autoscrollSpeed"
        static let autoscrollDeadzone = "autoscrollDeadzone"
        static let autoscrollDragThreshold = "autoscrollDragThreshold"
        static let autoscrollHorizontalEnabled = "autoscrollHorizontalEnabled"
        static let autoscrollInvertDirection = "autoscrollInvertDirection"
        static let ignoredAppBundles = "ignoredAppBundles"
        static let autoscrollIgnoredBundles = "autoscrollIgnoredBundles"
        static let edgeSlidersEnabled = "edgeSlidersEnabled"
        static let edgeZoneWidth = "edgeZoneWidth"
        static let edgeStepDistance = "edgeStepDistance"
        static let edgeBindings = "edgeBindings"
        static let edgePalmRejectionEnabled = "edgePalmRejectionEnabled"
        static let edgePalmRejectionLevel = "edgePalmRejectionLevel"
        static let edgeDisableWhileTyping = "edgeDisableWhileTyping"
        static let drawGesturesEnabled = "drawGesturesEnabled"
        static let drawTriggerModifier = "drawTriggerModifier"
        static let drawTriggerCustomShortcut = "drawTriggerCustomShortcut"
        static let drawMinScore = "drawMinScore"
        static let drawBindings = "drawBindings"
        static let doubleClickShortcutEnabled = "doubleClickShortcutEnabled"
        static let doubleClickShortcut = "doubleClickShortcut"
        static let doubleClickAction = "doubleClickAction"
        static let doubleClickIntervalMs = "doubleClickIntervalMs"
    }

    @Published public var language: AppLanguage { didSet { saveAndSync() } }
    @Published public var isEnabled: Bool { didSet { saveAndSync() } }
    @Published public var minimumFingers: Int { didSet { saveAndSync() } }
    @Published public var allowMoreFingers: Bool { didSet { saveAndSync() } }
    @Published public var tapToClick: Bool { didSet { saveAndSync() } }
    @Published public var maxTapDurationMs: Double { didSet { saveAndSync() } }
    @Published public var maxTapDistance: Float { didSet { saveAndSync() } }
    @Published public var palmRejectionMargin: Float { didSet { saveAndSync() } }
    @Published public var autoscrollEnabled: Bool { didSet { saveAndSync() } }
    @Published public var autoscrollBrowsersOnly: Bool { didSet { saveAndSync() } }
    @Published public var autoscrollForPhysicalMouse: Bool { didSet { saveAndSync() } }
    @Published public var autoscrollSpeed: Double { didSet { saveAndSync() } }
    @Published public var autoscrollDeadzone: Double { didSet { saveAndSync() } }
    @Published public var autoscrollDragThreshold: Double { didSet { saveAndSync() } }
    @Published public var autoscrollHorizontalEnabled: Bool { didSet { saveAndSync() } }
    @Published public var autoscrollInvertDirection: Bool { didSet { saveAndSync() } }
    @Published public var ignoredAppBundles: Set<String> { didSet { saveAndSync() } }
    @Published public var autoscrollIgnoredBundles: Set<String> { didSet { saveAndSync() } }
    @Published public var edgeSlidersEnabled: Bool { didSet { saveAndSync() } }
    @Published public var edgeZoneWidth: Float { didSet { saveAndSync() } }
    @Published public var edgeStepDistance: Float { didSet { saveAndSync() } }
    @Published public var edgeBindings: [TrackpadEdge: EdgeBindingConfig] { didSet { saveAndSync() } }
    @Published public var edgePalmRejectionEnabled: Bool { didSet { saveAndSync() } }
    @Published public var edgePalmRejectionLevel: EdgePalmRejectionLevel { didSet { saveAndSync() } }
    @Published public var edgeDisableWhileTyping: Bool { didSet { saveAndSync() } }
    @Published public var drawGesturesEnabled: Bool { didSet { saveAndSync() } }
    @Published public var drawTriggerModifier: DrawTriggerModifier { didSet { saveAndSync() } }
    @Published public var drawTriggerCustomShortcut: DrawTriggerShortcut? { didSet { saveAndSync() } }
    @Published public var drawMinScore: Float { didSet { saveAndSync() } }
    @Published public var drawBindings: [DrawGestureBinding] { didSet { saveAndSync() } }
    @Published public var doubleClickShortcutEnabled: Bool { didSet { saveAndSync() } }
    @Published public var doubleClickShortcut: ShortcutBinding? { didSet { saveAndSync() } }
    @Published public var doubleClickAction: DrawGestureAction? { didSet { saveAndSync() } }
    @Published public var doubleClickIntervalMs: Double { didSet { saveAndSync() } }

    public var onChange: ((ConfigSnapshot) -> Void)?

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        let systemTap = CFPreferencesGetAppBooleanValue(
            "Clicking" as CFString,
            "com.apple.driver.AppleBluetoothMultitouch.trackpad" as CFString,
            nil
        )

        let langRaw = defaults.string(forKey: Keys.language)
        let lang = langRaw.flatMap(AppLanguage.init(rawValue:)) ?? AppLanguage.systemDefault
        let enabled = defaults.object(forKey: Keys.isEnabled) as? Bool ?? true
        let fingers = defaults.object(forKey: Keys.minimumFingers) as? Int ?? 3
        let moreFingers = defaults.object(forKey: Keys.allowMoreFingers) as? Bool ?? false
        let tap = defaults.object(forKey: Keys.tapToClick) as? Bool ?? systemTap
        let tapDur = defaults.object(forKey: Keys.maxTapDurationMs) as? Double ?? 300.0
        let tapDist = defaults.object(forKey: Keys.maxTapDistance) as? Float ?? 0.05
        let palm = defaults.object(forKey: Keys.palmRejectionMargin) as? Float ?? 0.04
        let autoEnabled: Bool
        if let saved = defaults.object(forKey: Keys.autoscrollEnabled) as? Bool {
            autoEnabled = saved
        } else if let legacy = defaults.string(forKey: Keys.legacyAutoscrollMode) {
            autoEnabled = legacy != "off"
        } else {
            autoEnabled = true
        }
        let browsersOnly = defaults.object(forKey: Keys.autoscrollBrowsersOnly) as? Bool ?? true
        let physMouse = defaults.object(forKey: Keys.autoscrollForPhysicalMouse) as? Bool ?? true
        let speed = defaults.object(forKey: Keys.autoscrollSpeed) as? Double ?? 1.0
        let deadzone = defaults.object(forKey: Keys.autoscrollDeadzone) as? Double ?? 14.0
        let dragThresh = defaults.object(forKey: Keys.autoscrollDragThreshold) as? Double ?? 8.0
        let horiz = defaults.object(forKey: Keys.autoscrollHorizontalEnabled) as? Bool ?? true
        let invert = defaults.object(forKey: Keys.autoscrollInvertDirection) as? Bool ?? false
        let ignored = Set(defaults.stringArray(forKey: Keys.ignoredAppBundles) ?? [])
        let autoIgnored = Set(defaults.stringArray(forKey: Keys.autoscrollIgnoredBundles) ?? [])
        let edgeEnabled = defaults.object(forKey: Keys.edgeSlidersEnabled) as? Bool ?? true
        let edgeWidth = defaults.object(forKey: Keys.edgeZoneWidth) as? Float ?? 0.05
        let edgeStep = defaults.object(forKey: Keys.edgeStepDistance) as? Float ?? 0.055
        var loadedEdgeBindings = EdgeBindingConfig.defaults
        if let rawData = defaults.data(forKey: Keys.edgeBindings),
           let decoded = try? JSONDecoder().decode([TrackpadEdge: EdgeBindingConfig].self, from: rawData) {
            for (edge, cfg) in decoded {
                loadedEdgeBindings[edge] = cfg
            }
        }
        let edgePalmEnabled = defaults.object(forKey: Keys.edgePalmRejectionEnabled) as? Bool ?? true
        let edgePalmLevelRaw = defaults.string(forKey: Keys.edgePalmRejectionLevel)
        let edgePalmLevel = edgePalmLevelRaw.flatMap(EdgePalmRejectionLevel.init(rawValue:)) ?? .balanced
        let edgeDisableTyping = defaults.object(forKey: Keys.edgeDisableWhileTyping) as? Bool ?? true
        let drawEnabled = defaults.object(forKey: Keys.drawGesturesEnabled) as? Bool ?? true
        let drawModRaw = defaults.string(forKey: Keys.drawTriggerModifier)
        let drawMod = drawModRaw.flatMap(DrawTriggerModifier.init(rawValue:)) ?? .control
        let loadedDrawCustomTrigger: DrawTriggerShortcut?
        if let rawTriggerData = defaults.data(forKey: Keys.drawTriggerCustomShortcut),
           let decoded = try? JSONDecoder().decode(DrawTriggerShortcut.self, from: rawTriggerData) {
            loadedDrawCustomTrigger = decoded
        } else {
            loadedDrawCustomTrigger = nil
        }
        let drawScore = defaults.object(forKey: Keys.drawMinScore) as? Float ?? 0.62
        let loadedDrawBindings: [DrawGestureBinding]
        if let rawDrawData = defaults.data(forKey: Keys.drawBindings),
           let decoded = try? JSONDecoder().decode([DrawGestureBinding].self, from: rawDrawData) {
            loadedDrawBindings = decoded
        } else {
            loadedDrawBindings = DrawGestureBinding.defaults
        }
        let dblClickEnabled = defaults.object(forKey: Keys.doubleClickShortcutEnabled) as? Bool ?? false
        let loadedDblClickShortcut: ShortcutBinding?
        if let rawShortcutData = defaults.data(forKey: Keys.doubleClickShortcut),
           let decoded = try? JSONDecoder().decode(ShortcutBinding.self, from: rawShortcutData) {
            loadedDblClickShortcut = decoded
        } else {
            loadedDblClickShortcut = nil
        }
        let loadedDblClickAction: DrawGestureAction?
        if let rawActionData = defaults.data(forKey: Keys.doubleClickAction),
           let decoded = try? JSONDecoder().decode(DrawGestureAction.self, from: rawActionData) {
            loadedDblClickAction = decoded
        } else if let legacyShortcut = loadedDblClickShortcut {
            loadedDblClickAction = .customShortcut(legacyShortcut)
        } else {
            loadedDblClickAction = nil
        }
        let dblClickInterval = max(150.0, min(600.0, defaults.object(forKey: Keys.doubleClickIntervalMs) as? Double ?? 350.0))

        self.language = lang
        self.isEnabled = enabled
        self.minimumFingers = max(2, min(10, fingers))
        self.allowMoreFingers = moreFingers
        self.tapToClick = tap
        self.maxTapDurationMs = tapDur
        self.maxTapDistance = tapDist
        self.palmRejectionMargin = palm
        self.autoscrollEnabled = autoEnabled
        self.autoscrollBrowsersOnly = browsersOnly
        self.autoscrollForPhysicalMouse = physMouse
        self.autoscrollSpeed = speed
        self.autoscrollDeadzone = deadzone
        self.autoscrollDragThreshold = dragThresh
        self.autoscrollHorizontalEnabled = horiz
        self.autoscrollInvertDirection = invert
        self.ignoredAppBundles = ignored
        self.autoscrollIgnoredBundles = autoIgnored
        self.edgeSlidersEnabled = edgeEnabled
        self.edgeZoneWidth = edgeWidth
        self.edgeStepDistance = edgeStep
        self.edgeBindings = loadedEdgeBindings
        self.edgePalmRejectionEnabled = edgePalmEnabled
        self.edgePalmRejectionLevel = edgePalmLevel
        self.edgeDisableWhileTyping = edgeDisableTyping
        self.drawGesturesEnabled = drawEnabled
        self.drawTriggerModifier = drawMod
        self.drawTriggerCustomShortcut = loadedDrawCustomTrigger
        self.drawMinScore = drawScore
        self.drawBindings = loadedDrawBindings
        self.doubleClickShortcutEnabled = dblClickEnabled
        self.doubleClickShortcut = loadedDblClickShortcut
        self.doubleClickAction = loadedDblClickAction
        self.doubleClickIntervalMs = dblClickInterval

        self._snapshot = ConfigSnapshot(
            isEnabled: enabled,
            minimumFingers: max(2, min(10, fingers)),
            allowMoreFingers: moreFingers,
            tapToClick: tap,
            maxTapDurationSec: tapDur / 1000.0,
            maxTapDistance: tapDist,
            palmRejectionMargin: palm,
            autoscrollEnabled: autoEnabled,
            autoscrollBrowsersOnly: browsersOnly,
            autoscrollForPhysicalMouse: physMouse,
            autoscrollSpeed: speed,
            autoscrollDeadzone: deadzone,
            autoscrollDragThreshold: dragThresh,
            autoscrollHorizontalEnabled: horiz,
            autoscrollInvertDirection: invert,
            ignoredAppBundles: ignored,
            autoscrollIgnoredBundles: autoIgnored,
            edgeSlidersEnabled: edgeEnabled,
            edgeZoneWidth: edgeWidth,
            edgeStepDistance: edgeStep,
            edgeBindings: loadedEdgeBindings,
            edgePalmRejectionEnabled: edgePalmEnabled,
            edgePalmRejectionLevel: edgePalmLevel,
            edgeDisableWhileTyping: edgeDisableTyping,
            drawGesturesEnabled: drawEnabled,
            drawTriggerModifier: drawMod,
            drawTriggerCustomShortcut: loadedDrawCustomTrigger,
            drawMinScore: drawScore,
            drawBindings: loadedDrawBindings,
            doubleClickShortcutEnabled: dblClickEnabled,
            doubleClickShortcut: loadedDblClickShortcut,
            doubleClickAction: loadedDblClickAction,
            doubleClickIntervalSec: dblClickInterval / 1000.0
        )
    }

    public var snapshot: ConfigSnapshot {
        lock.lock()
        defer { lock.unlock() }
        return _snapshot
    }

    public func toggleIgnoredApp(_ bundleID: String) {
        if ignoredAppBundles.contains(bundleID) {
            ignoredAppBundles.remove(bundleID)
        } else {
            ignoredAppBundles.insert(bundleID)
        }
    }

    public func toggleAutoscrollIgnoredApp(_ bundleID: String) {
        if autoscrollIgnoredBundles.contains(bundleID) {
            autoscrollIgnoredBundles.remove(bundleID)
        } else {
            autoscrollIgnoredBundles.insert(bundleID)
        }
    }

    public func resetDefaults() {
        isEnabled = true
        minimumFingers = 3
        allowMoreFingers = false
        tapToClick = CFPreferencesGetAppBooleanValue(
            "Clicking" as CFString,
            "com.apple.driver.AppleBluetoothMultitouch.trackpad" as CFString,
            nil
        )
        maxTapDurationMs = 300.0
        maxTapDistance = 0.05
        palmRejectionMargin = 0.04
        autoscrollEnabled = true
        autoscrollBrowsersOnly = true
        autoscrollForPhysicalMouse = true
        autoscrollSpeed = 1.0
        autoscrollDeadzone = 14.0
        autoscrollDragThreshold = 8.0
        autoscrollHorizontalEnabled = true
        autoscrollInvertDirection = false
        edgeSlidersEnabled = true
        edgeZoneWidth = 0.05
        edgeStepDistance = 0.055
        edgeBindings = EdgeBindingConfig.defaults
        edgePalmRejectionEnabled = true
        edgePalmRejectionLevel = .balanced
        edgeDisableWhileTyping = true
        drawGesturesEnabled = true
        drawTriggerModifier = .control
        drawTriggerCustomShortcut = nil
        drawMinScore = 0.62
        drawBindings = DrawGestureBinding.defaults
        doubleClickShortcutEnabled = false
        doubleClickShortcut = nil
        doubleClickAction = nil
        doubleClickIntervalMs = 350.0
    }

    public func binding(for edge: TrackpadEdge) -> EdgeBindingConfig {
        edgeBindings[edge] ?? EdgeBindingConfig.defaultBinding(for: edge)
    }

    public func updateBinding(for edge: TrackpadEdge, _ mutate: (inout EdgeBindingConfig) -> Void) {
        var current = binding(for: edge)
        mutate(&current)
        edgeBindings[edge] = current
    }

    private func saveAndSync() {
        defaults.set(language.rawValue, forKey: Keys.language)
        defaults.set(isEnabled, forKey: Keys.isEnabled)
        defaults.set(minimumFingers, forKey: Keys.minimumFingers)
        defaults.set(allowMoreFingers, forKey: Keys.allowMoreFingers)
        defaults.set(tapToClick, forKey: Keys.tapToClick)
        defaults.set(maxTapDurationMs, forKey: Keys.maxTapDurationMs)
        defaults.set(maxTapDistance, forKey: Keys.maxTapDistance)
        defaults.set(palmRejectionMargin, forKey: Keys.palmRejectionMargin)
        defaults.set(autoscrollEnabled, forKey: Keys.autoscrollEnabled)
        defaults.set(autoscrollBrowsersOnly, forKey: Keys.autoscrollBrowsersOnly)
        defaults.set(autoscrollForPhysicalMouse, forKey: Keys.autoscrollForPhysicalMouse)
        defaults.set(autoscrollSpeed, forKey: Keys.autoscrollSpeed)
        defaults.set(autoscrollDeadzone, forKey: Keys.autoscrollDeadzone)
        defaults.set(autoscrollDragThreshold, forKey: Keys.autoscrollDragThreshold)
        defaults.set(autoscrollHorizontalEnabled, forKey: Keys.autoscrollHorizontalEnabled)
        defaults.set(autoscrollInvertDirection, forKey: Keys.autoscrollInvertDirection)
        defaults.set(Array(ignoredAppBundles).sorted(), forKey: Keys.ignoredAppBundles)
        defaults.set(Array(autoscrollIgnoredBundles).sorted(), forKey: Keys.autoscrollIgnoredBundles)
        defaults.set(edgeSlidersEnabled, forKey: Keys.edgeSlidersEnabled)
        defaults.set(edgeZoneWidth, forKey: Keys.edgeZoneWidth)
        defaults.set(edgeStepDistance, forKey: Keys.edgeStepDistance)
        if let encoded = try? JSONEncoder().encode(edgeBindings) {
            defaults.set(encoded, forKey: Keys.edgeBindings)
        }
        defaults.set(edgePalmRejectionEnabled, forKey: Keys.edgePalmRejectionEnabled)
        defaults.set(edgePalmRejectionLevel.rawValue, forKey: Keys.edgePalmRejectionLevel)
        defaults.set(edgeDisableWhileTyping, forKey: Keys.edgeDisableWhileTyping)
        defaults.set(drawGesturesEnabled, forKey: Keys.drawGesturesEnabled)
        defaults.set(drawTriggerModifier.rawValue, forKey: Keys.drawTriggerModifier)
        if let customTrigger = drawTriggerCustomShortcut,
           let encodedTrigger = try? JSONEncoder().encode(customTrigger) {
            defaults.set(encodedTrigger, forKey: Keys.drawTriggerCustomShortcut)
        } else {
            defaults.removeObject(forKey: Keys.drawTriggerCustomShortcut)
        }
        defaults.set(drawMinScore, forKey: Keys.drawMinScore)
        if let encodedDraw = try? JSONEncoder().encode(drawBindings) {
            defaults.set(encodedDraw, forKey: Keys.drawBindings)
        }
        defaults.set(doubleClickShortcutEnabled, forKey: Keys.doubleClickShortcutEnabled)
        if let shortcut = doubleClickShortcut,
           let encodedShortcut = try? JSONEncoder().encode(shortcut) {
            defaults.set(encodedShortcut, forKey: Keys.doubleClickShortcut)
        } else {
            defaults.removeObject(forKey: Keys.doubleClickShortcut)
        }
        if let action = doubleClickAction,
           let encodedAction = try? JSONEncoder().encode(action) {
            defaults.set(encodedAction, forKey: Keys.doubleClickAction)
        } else {
            defaults.removeObject(forKey: Keys.doubleClickAction)
        }
        defaults.set(doubleClickIntervalMs, forKey: Keys.doubleClickIntervalMs)

        let snap = ConfigSnapshot(
            isEnabled: isEnabled,
            minimumFingers: minimumFingers,
            allowMoreFingers: allowMoreFingers,
            tapToClick: tapToClick,
            maxTapDurationSec: maxTapDurationMs / 1000.0,
            maxTapDistance: maxTapDistance,
            palmRejectionMargin: palmRejectionMargin,
            autoscrollEnabled: autoscrollEnabled,
            autoscrollBrowsersOnly: autoscrollBrowsersOnly,
            autoscrollForPhysicalMouse: autoscrollForPhysicalMouse,
            autoscrollSpeed: autoscrollSpeed,
            autoscrollDeadzone: autoscrollDeadzone,
            autoscrollDragThreshold: autoscrollDragThreshold,
            autoscrollHorizontalEnabled: autoscrollHorizontalEnabled,
            autoscrollInvertDirection: autoscrollInvertDirection,
            ignoredAppBundles: ignoredAppBundles,
            autoscrollIgnoredBundles: autoscrollIgnoredBundles,
            edgeSlidersEnabled: edgeSlidersEnabled,
            edgeZoneWidth: edgeZoneWidth,
            edgeStepDistance: edgeStepDistance,
            edgeBindings: edgeBindings,
            edgePalmRejectionEnabled: edgePalmRejectionEnabled,
            edgePalmRejectionLevel: edgePalmRejectionLevel,
            edgeDisableWhileTyping: edgeDisableWhileTyping,
            drawGesturesEnabled: drawGesturesEnabled,
            drawTriggerModifier: drawTriggerModifier,
            drawTriggerCustomShortcut: drawTriggerCustomShortcut,
            drawMinScore: drawMinScore,
            drawBindings: drawBindings,
            doubleClickShortcutEnabled: doubleClickShortcutEnabled,
            doubleClickShortcut: doubleClickShortcut,
            doubleClickAction: doubleClickAction,
            doubleClickIntervalSec: doubleClickIntervalMs / 1000.0
        )

        lock.lock()
        _snapshot = snap
        lock.unlock()

        onChange?(snap)
    }
}
