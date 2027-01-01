import XCTest
@testable import PliwClickCore

final class DrawGestureRecognizerTests: XCTestCase {
    private func makeConfig(minScore: Float = 0.72) -> ConfigSnapshot {
        ConfigSnapshot(
            isEnabled: true,
            drawGesturesEnabled: true,
            drawTriggerModifier: .control,
            drawMinScore: minScore,
            drawBindings: DrawGestureBinding.defaults
        )
    }

    private func scaleAndOffset(_ points: [GesturePoint], scale: Float = 0.45, offsetX: Float = 0.25, offsetY: Float = 0.25) -> [NormalizedTouchPoint] {
        points.map { p in
            NormalizedTouchPoint(
                x: offsetX + p.x * scale,
                y: offsetY + p.y * scale
            )
        }
    }

    func testRoughClockwiseCircleFromBottomMatchesO() {
        let bindings = DrawGestureBinding.defaults
        let count = 36
        let startAngle: Float = -Float.pi / 2.0 // Start at bottom instead of top
        let endAngle: Float = startAngle - 1.92 * Float.pi // Clockwise & slightly open
        let roughCircle: [GesturePoint] = (0..<count).map { i in
            let t = Float(i) / Float(count - 1)
            let angle = startAngle + t * (endAngle - startAngle)
            let wobble: Float = (i % 2 == 0) ? 0.03 : -0.025
            let rx: Float = 0.34 + wobble
            let ry: Float = 0.28 - wobble
            return GesturePoint(x: 0.5 + rx * cos(angle), y: 0.5 + ry * sin(angle))
        }

        let match = DrawGestureRecognizer.bestMatch(points: roughCircle, bindings: bindings, minScore: 0.62)
        XCTAssertNotNil(match)
        XCTAssertEqual(match?.binding.name, "O")
    }

    func testSmoothAnchorsEndpoints() {
        let raw = [
            GesturePoint(x: 0.0, y: 0.0),
            GesturePoint(x: 0.25, y: 0.4),
            GesturePoint(x: 0.5, y: 0.0),
            GesturePoint(x: 0.75, y: 0.4),
            GesturePoint(x: 1.0, y: 0.0)
        ]
        let smoothed = DrawGestureRecognizer.smooth(raw, passes: 2)
        XCTAssertEqual(smoothed.first, raw.first)
        XCTAssertEqual(smoothed.last, raw.last)
        XCTAssertLessThan(smoothed[1].y, raw[1].y)
    }

    func testMatchesDefaultTemplatesDistinctly() {
        let bindings = DrawGestureBinding.defaults
        let cases: [(String, [GesturePoint])] = [
            ("C", DrawGestureTemplates.letterC),
            ("L", DrawGestureTemplates.letterL),
            ("O", DrawGestureTemplates.letterO),
            ("V", DrawGestureTemplates.letterV),
            ("Z", DrawGestureTemplates.letterZ)
        ]

        for (expectedName, points) in cases {
            let match = DrawGestureRecognizer.bestMatch(points: points, bindings: bindings, minScore: 0.62)
            XCTAssertNotNil(match, "Expected match for \(expectedName)")
            XCTAssertEqual(match?.binding.name, expectedName)
            XCTAssertGreaterThanOrEqual(match?.score ?? 0, 0.90)
        }
    }

    func testRecognizerTriggersActionOnLift() {
        let recognizer = DrawGestureRecognizer()
        let config = makeConfig()
        let frames = scaleAndOffset(DrawGestureTemplates.letterC)

        var sawDrawing = false
        for (idx, touch) in frames.enumerated() {
            let res = recognizer.processFrame(
                touches: [touch],
                isModifierHeld: true,
                timestamp: Double(idx) * 0.016,
                config: config
            )
            if res.isDrawingActive {
                sawDrawing = true
                XCTAssertTrue(res.shouldSuppressPointer)
            }
        }
        XCTAssertTrue(sawDrawing)

        let finish = recognizer.processFrame(
            touches: [],
            isModifierHeld: true,
            timestamp: 1.0,
            config: config
        )
        XCTAssertFalse(finish.isDrawingActive)
        XCTAssertEqual(finish.triggeredMatch?.binding.name, "C")
    }

    func testShortMovementBelowDeadzoneDoesNotTrigger() {
        let recognizer = DrawGestureRecognizer()
        let config = makeConfig()

        for i in 0..<5 {
            let res = recognizer.processFrame(
                touches: [NormalizedTouchPoint(x: 0.5 + Float(i) * 0.002, y: 0.5)],
                isModifierHeld: true,
                timestamp: Double(i) * 0.016,
                config: config
            )
            XCTAssertFalse(res.isDrawingActive)
            XCTAssertFalse(res.shouldSuppressPointer)
        }

        let finish = recognizer.processFrame(touches: [], isModifierHeld: true, timestamp: 0.2, config: config)
        XCTAssertNil(finish.triggeredMatch)
        XCTAssertFalse(finish.didFinishWithoutMatch)
    }

    func testTwoFingerTouchCancelsDrawGesture() {
        let recognizer = DrawGestureRecognizer()
        let config = makeConfig()

        _ = recognizer.processFrame(
            touches: [NormalizedTouchPoint(x: 0.5, y: 0.5)],
            isModifierHeld: true,
            timestamp: 0.0,
            config: config
        )

        let twoFinger = recognizer.processFrame(
            touches: [
                NormalizedTouchPoint(x: 0.48, y: 0.5),
                NormalizedTouchPoint(x: 0.55, y: 0.5)
            ],
            isModifierHeld: true,
            timestamp: 0.02,
            config: config
        )
        XCTAssertFalse(twoFinger.isDrawingActive)
        XCTAssertFalse(twoFinger.shouldSuppressPointer)

        // Subsequent single finger frame stays cancelled until all fingers lift
        let after = recognizer.processFrame(
            touches: [NormalizedTouchPoint(x: 0.7, y: 0.5)],
            isModifierHeld: true,
            timestamp: 0.04,
            config: config
        )
        XCTAssertFalse(after.isDrawingActive)
    }

    func testModifierExactMatching() {
        let ctrl: UInt64 = 1 << 18
        let opt: UInt64 = 1 << 19
        let cmd: UInt64 = 1 << 20

        XCTAssertTrue(DrawTriggerModifier.control.matches(cgFlagsRaw: ctrl))
        XCTAssertFalse(DrawTriggerModifier.control.matches(cgFlagsRaw: ctrl | opt))
        XCTAssertTrue(DrawTriggerModifier.controlOption.matches(cgFlagsRaw: ctrl | opt))
        XCTAssertTrue(DrawTriggerModifier.command.matches(cgFlagsRaw: cmd))
        XCTAssertFalse(DrawTriggerModifier.command.matches(cgFlagsRaw: 0))
    }

    func testCustomTriggerShortcutMatching() {
        let ctrl = DrawTriggerModifier.maskControl
        let shift = DrawTriggerModifier.maskShift
        let fn = DrawTriggerModifier.maskSecondaryFn

        let ctrlShiftOnly = DrawTriggerShortcut(modifiers: ctrl | shift, keyCode: nil, displayLabel: "⌃⇧")
        XCTAssertTrue(ctrlShiftOnly.matches(cgFlagsRaw: ctrl | shift))
        XCTAssertFalse(ctrlShiftOnly.matches(cgFlagsRaw: ctrl))

        let fnOnly = DrawTriggerShortcut(modifiers: fn, keyCode: nil, displayLabel: "Fn")
        XCTAssertTrue(fnOnly.matches(cgFlagsRaw: fn))
        XCTAssertFalse(fnOnly.matches(cgFlagsRaw: 0))

        let ctrlSpace = DrawTriggerShortcut(modifiers: ctrl, keyCode: 49, displayLabel: "⌃Space")
        XCTAssertTrue(ctrlSpace.matches(cgFlagsRaw: ctrl, pressedKeyCodes: [49]))
        XCTAssertFalse(ctrlSpace.matches(cgFlagsRaw: ctrl, pressedKeyCodes: []))
        XCTAssertFalse(ctrlSpace.matches(cgFlagsRaw: 0, pressedKeyCodes: [49]))

        let singleF13 = DrawTriggerShortcut(modifiers: 0, keyCode: 105, displayLabel: "F13")
        XCTAssertTrue(singleF13.matches(cgFlagsRaw: 0, pressedKeyCodes: [105]))
        XCTAssertFalse(singleF13.matches(cgFlagsRaw: ctrl, pressedKeyCodes: [105]))
    }

    func testConfigPersistsDrawSettings() {
        let suiteName = "com.local.pliw-click.draw-tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let custom = DrawGestureBinding(
            name: "Custom",
            isEnabled: true,
            templatePoints: DrawGestureTemplates.letterV,
            action: .quickAction(.copy)
        )
        let customTrigger = DrawTriggerShortcut(
            modifiers: DrawTriggerModifier.maskControl,
            keyCode: 49,
            displayLabel: "⌃Space"
        )

        let cfg = PliwClickConfig(defaults: defaults)
        cfg.drawGesturesEnabled = false
        cfg.drawTriggerModifier = .option
        cfg.drawTriggerCustomShortcut = customTrigger
        cfg.drawMinScore = 0.80
        cfg.drawBindings = [custom]

        let reloaded = PliwClickConfig(defaults: defaults)
        XCTAssertFalse(reloaded.drawGesturesEnabled)
        XCTAssertEqual(reloaded.drawTriggerModifier, .option)
        XCTAssertEqual(reloaded.drawTriggerCustomShortcut, customTrigger)
        XCTAssertEqual(reloaded.drawMinScore, 0.80, accuracy: 0.001)
        XCTAssertEqual(reloaded.drawBindings.count, 1)
        XCTAssertEqual(reloaded.drawBindings.first?.name, "Custom")
    }

    func testInsertTextAndScreenshotCopyActions() throws {
        let binding = DrawGestureBinding(
            name: "Hi",
            isEnabled: true,
            templatePoints: DrawGestureTemplates.letterC,
            action: .insertText("สวัสดีครับ\nHello!")
        )
        let data = try JSONEncoder().encode(binding)
        let decoded = try JSONDecoder().decode(DrawGestureBinding.self, from: data)
        XCTAssertEqual(decoded.action, .insertText("สวัสดีครับ\nHello!"))
        XCTAssertEqual(decoded.action.kindIndex, 3)

        let expectedCopyMods = DrawTriggerModifier.maskControl
            | DrawTriggerModifier.maskCommand
            | DrawTriggerModifier.maskShift
        XCTAssertEqual(DrawQuickAction.screenshotCopy.keyCode, 21)
        XCTAssertEqual(DrawQuickAction.screenshotCopy.modifiers, expectedCopyMods)
        XCTAssertEqual(DrawQuickAction.screenshotFullCopy.keyCode, 20)
        XCTAssertEqual(DrawQuickAction.screenshotFullCopy.modifiers, expectedCopyMods)
    }

    func testMultiFingerDrawDistinguishesSameShapeAcrossFingerCounts() {
        let oneFingerC = DrawGestureBinding(
            name: "C-1F",
            fingerCount: 1,
            templatePoints: DrawGestureTemplates.letterC,
            action: .quickAction(.copy)
        )
        let twoFingerC = DrawGestureBinding(
            name: "C-2F",
            fingerCount: 2,
            templatePoints: DrawGestureTemplates.letterC,
            action: .quickAction(.togglePliwShelf)
        )
        let threeFingerC = DrawGestureBinding(
            name: "C-3F",
            fingerCount: 3,
            templatePoints: DrawGestureTemplates.letterC,
            action: .quickAction(.paste)
        )
        let config = ConfigSnapshot(
            isEnabled: true,
            drawGesturesEnabled: true,
            drawTriggerModifier: .control,
            drawMinScore: 0.72,
            drawBindings: [oneFingerC, twoFingerC, threeFingerC]
        )

        let recognizer = DrawGestureRecognizer()
        let baseFrames = scaleAndOffset(DrawGestureTemplates.letterC)

        // Staggered landing: 1st finger lands before 2nd finger
        _ = recognizer.processFrame(
            touches: [baseFrames[0]],
            isModifierHeld: true,
            timestamp: 0.0,
            config: config
        )

        var sawTwoFingerDrawing = false
        for (idx, pt) in baseFrames.enumerated() {
            let pair = [
                NormalizedTouchPoint(x: pt.x - 0.03, y: pt.y),
                NormalizedTouchPoint(x: pt.x + 0.03, y: pt.y)
            ]
            let res = recognizer.processFrame(
                touches: pair,
                isModifierHeld: true,
                timestamp: Double(idx + 1) * 0.016,
                config: config
            )
            if res.isDrawingActive {
                sawTwoFingerDrawing = true
                XCTAssertEqual(res.fingerCount, 2)
                XCTAssertTrue(res.shouldSuppressPointer)
            }
        }
        XCTAssertTrue(sawTwoFingerDrawing)

        // Staggered lift: 1 finger lifts first -> should immediately trigger 2F binding
        let liftOne = recognizer.processFrame(
            touches: [baseFrames.last!],
            isModifierHeld: true,
            timestamp: 1.0,
            config: config
        )
        XCTAssertEqual(liftOne.triggeredMatch?.binding.name, "C-2F")

        // Trailing 1 finger stays cancelled until all fingers lift
        let trailing = recognizer.processFrame(
            touches: [NormalizedTouchPoint(x: 0.8, y: 0.8)],
            isModifierHeld: true,
            timestamp: 1.02,
            config: config
        )
        XCTAssertFalse(trailing.isDrawingActive)
        XCTAssertNil(trailing.triggeredMatch)

        // All fingers lift -> back to idle; now test 3-finger C
        _ = recognizer.processFrame(touches: [], isModifierHeld: true, timestamp: 1.05, config: config)
        for (idx, pt) in baseFrames.enumerated() {
            let trio = [
                NormalizedTouchPoint(x: pt.x - 0.04, y: pt.y),
                NormalizedTouchPoint(x: pt.x, y: pt.y + 0.02),
                NormalizedTouchPoint(x: pt.x + 0.04, y: pt.y)
            ]
            _ = recognizer.processFrame(
                touches: trio,
                isModifierHeld: true,
                timestamp: 1.1 + Double(idx) * 0.016,
                config: config
            )
        }
        let finish3F = recognizer.processFrame(touches: [], isModifierHeld: true, timestamp: 2.0, config: config)
        XCTAssertEqual(finish3F.triggeredMatch?.binding.name, "C-3F")
    }

    func testLegacyBindingJSONWithoutFingerCountDefaultsToOne() throws {
        let json = """
        {
          "id": "A1B2C3D4-1001-4000-8000-000000000099",
          "name": "Legacy",
          "isEnabled": true,
          "templatePoints": [{"x":0.1,"y":0.1},{"x":0.2,"y":0.2},{"x":0.3,"y":0.3},{"x":0.4,"y":0.4}],
          "action": {"quickAction": {"_0": "copy"}}
        }
        """
        let decoded = try JSONDecoder().decode(DrawGestureBinding.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.fingerCount, 1)
        XCTAssertEqual(decoded.name, "Legacy")
    }
}
