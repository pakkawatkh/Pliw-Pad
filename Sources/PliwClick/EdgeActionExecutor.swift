import AppKit
import CoreGraphics
import Foundation
import ObjectiveC.runtime
import PliwClickCore

/// Executes macOS system controls and custom keyboard shortcuts triggered by Trackpad Edge Sliders.
/// All methods are safe to call from the main thread.
@MainActor
final class EdgeActionExecutor {
    static let shared = EdgeActionExecutor()

    private let keyboardBacklight = KeyboardBacklightController()

    // NX_KEYTYPE constants (from IOKit/hidsystem/ev_keymap.h)
    private enum MediaKey {
        static let soundUp: Int32 = 0
        static let soundDown: Int32 = 1
        static let brightnessUp: Int32 = 2
        static let brightnessDown: Int32 = 3
        static let nextTrack: Int32 = 17
        static let previousTrack: Int32 = 18
        static let illuminationUp: Int32 = 21
        static let illuminationDown: Int32 = 22
    }

    // Virtual key codes (Carbon/HIToolbox Events.h)
    private enum KeyCode {
        static let equal: UInt16 = 24         // = / +
        static let minus: UInt16 = 27         // -
        static let rightBracket: UInt16 = 30  // ]
        static let leftBracket: UInt16 = 33   // [
        static let tab: UInt16 = 48           // Tab
    }

    private init() {}

    func execute(_ step: EdgeSlideStep) {
        let isPositive = step.direction > 0

        switch step.slot.preset {
        case .volume:
            postSystemMediaKey(isPositive ? MediaKey.soundUp : MediaKey.soundDown)

        case .displayBrightness:
            postSystemMediaKey(isPositive ? MediaKey.brightnessUp : MediaKey.brightnessDown)

        case .keyboardBrightness:
            if !keyboardBacklight.step(delta: isPositive ? (1.0 / 16.0) : -(1.0 / 16.0)) {
                postSystemMediaKey(isPositive ? MediaKey.illuminationUp : MediaKey.illuminationDown)
            }

        case .mediaTrack:
            postSystemMediaKey(isPositive ? MediaKey.nextTrack : MediaKey.previousTrack)

        case .zoom:
            let key = isPositive ? KeyCode.equal : KeyCode.minus
            postKeyboardShortcut(keyCode: key, modifiers: CGEventFlags.maskCommand.rawValue)

        case .switchTab:
            let flags: CGEventFlags = isPositive ? [.maskControl] : [.maskControl, .maskShift]
            postKeyboardShortcut(keyCode: KeyCode.tab, modifiers: flags.rawValue)

        case .navigateForwardBack:
            // Safari ignores hardware mouse buttons 3/4 natively, so send ⌘[/⌘] for Safari
            // and authentic Mouse Side Button 4 (Forward) / Button 3 (Back) for all IDEs & other apps.
            let frontmost = AppInspector.frontmostBundleID()?.lowercased() ?? ""
            if frontmost.contains("com.apple.safari") {
                let key = isPositive ? KeyCode.rightBracket : KeyCode.leftBracket
                postKeyboardShortcut(keyCode: key, modifiers: CGEventFlags.maskCommand.rawValue)
            } else {
                postMouseSideButton(buttonNumber: isPositive ? 4 : 3)
            }

        case .customShortcut:
            let shortcut = isPositive
                ? step.slot.customPositiveShortcut
                : step.slot.customNegativeShortcut
            if let shortcut {
                postKeyboardShortcut(keyCode: shortcut.keyCode, modifiers: shortcut.modifiers)
            }
        }
    }

    private func postSystemMediaKey(_ keyType: Int32) {
        func send(isDown: Bool) {
            let flagsValue: UInt = isDown ? 0xa00 : 0xb00
            let data1 = (Int(keyType) << 16) | (Int(flagsValue))
            guard let nsEvent = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: NSEvent.ModifierFlags(rawValue: flagsValue),
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                subtype: 8,
                data1: data1,
                data2: -1
            ),
            let cgEvent = nsEvent.cgEvent else {
                return
            }
            cgEvent.setIntegerValueField(.eventSourceUserData, value: kPliwSyntheticEventTag)
            cgEvent.post(tap: .cghidEventTap)
        }

        send(isDown: true)
        send(isDown: false)
    }

    private func postMouseSideButton(buttonNumber: UInt32) {
        let location = CGEvent(source: nil)?.location ?? .zero
        let source = CGEventSource(stateID: .hidSystemState)
        guard let button = CGMouseButton(rawValue: buttonNumber),
              let down = CGEvent(
                mouseEventSource: source,
                mouseType: .otherMouseDown,
                mouseCursorPosition: location,
                mouseButton: button
              ),
              let up = CGEvent(
                mouseEventSource: source,
                mouseType: .otherMouseUp,
                mouseCursorPosition: location,
                mouseButton: button
              ) else {
            return
        }

        down.setIntegerValueField(.mouseEventButtonNumber, value: Int64(buttonNumber))
        up.setIntegerValueField(.mouseEventButtonNumber, value: Int64(buttonNumber))
        down.setIntegerValueField(.eventSourceUserData, value: kPliwSyntheticEventTag)
        up.setIntegerValueField(.eventSourceUserData, value: kPliwSyntheticEventTag)

        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }

    private func postKeyboardShortcut(keyCode: UInt16, modifiers: UInt64) {
        let source = CGEventSource(stateID: .hidSystemState)
        let flags = CGEventFlags(rawValue: modifiers)

        guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false) else {
            return
        }

        keyDown.flags = flags
        keyUp.flags = flags
        keyDown.setIntegerValueField(.eventSourceUserData, value: kPliwSyntheticEventTag)
        keyUp.setIntegerValueField(.eventSourceUserData, value: kPliwSyntheticEventTag)

        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
    }
}

/// Safe dynamic wrapper around Apple's private CoreBrightness `KeyboardBrightnessClient`
/// so keyboard backlight works reliably on Apple Silicon MacBooks.
private final class KeyboardBacklightController {
    private var clientObject: NSObject?
    private var didAttemptLoad = false

    private let keyboardID: UInt64 = 1

    func step(delta: Float) -> Bool {
        guard let client = ensureClient() else { return false }

        let getSel = NSSelectorFromString("brightnessForKeyboard:")
        let setSel = NSSelectorFromString("setBrightness:forKeyboard:")

        guard client.responds(to: getSel), client.responds(to: setSel) else {
            return false
        }

        typealias GetFn = @convention(c) (AnyObject, Selector, UInt64) -> Float
        typealias SetFn = @convention(c) (AnyObject, Selector, Float, UInt64) -> Bool

        guard let getIMP = class_getMethodImplementation(type(of: client), getSel),
              let setIMP = class_getMethodImplementation(type(of: client), setSel) else {
            return false
        }

        let getFunc = unsafeBitCast(getIMP, to: GetFn.self)
        let setFunc = unsafeBitCast(setIMP, to: SetFn.self)

        let current = getFunc(client, getSel, keyboardID)
        let clampedCurrent = current.isFinite ? max(0.0, min(1.0, current)) : 0.5
        let next = max(0.0, min(1.0, clampedCurrent + delta))

        return setFunc(client, setSel, next, keyboardID)
    }

    private func ensureClient() -> NSObject? {
        if let clientObject {
            return clientObject
        }
        if didAttemptLoad {
            return nil
        }
        didAttemptLoad = true

        _ = dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_LAZY)
        guard let cls = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type else {
            return nil
        }
        let instance = cls.init()
        self.clientObject = instance
        return instance
    }
}
