import XCTest
@testable import PliwClickCore

final class EdgeSlideRecognizerTests: XCTestCase {

    func testRightEdgeOneFingerSlideUpEmitsPositiveVolumeSteps() {
        let recognizer = EdgeSlideRecognizer()
        let config = ConfigSnapshot(
            edgeSlidersEnabled: true,
            edgeZoneWidth: 0.08,
            edgeStepDistance: 0.05
        )

        let r0 = recognizer.processFrame(
            touches: [NormalizedTouchPoint(x: 0.96, y: 0.30)],
            timestamp: 1.00,
            config: config
        )
        XCTAssertFalse(r0.isEdgeSlideActive)
        XCTAssertTrue(r0.steps.isEmpty)

        let r1 = recognizer.processFrame(
            touches: [NormalizedTouchPoint(x: 0.96, y: 0.36)],
            timestamp: 1.02,
            config: config
        )
        XCTAssertTrue(r1.isEdgeSlideActive)
        XCTAssertTrue(r1.shouldSuppressPointer)
        XCTAssertEqual(r1.steps.count, 1)
        XCTAssertEqual(r1.steps.first?.edge, .right)
        XCTAssertEqual(r1.steps.first?.fingerCount, 1)
        XCTAssertEqual(r1.steps.first?.slot.preset, .volume)
        XCTAssertEqual(r1.steps.first?.direction, 1)

        let r2 = recognizer.processFrame(
            touches: [NormalizedTouchPoint(x: 0.95, y: 0.24)],
            timestamp: 1.05,
            config: config
        )
        XCTAssertTrue(r2.isEdgeSlideActive)
        XCTAssertEqual(r2.steps.map(\.direction), [-1, -1])

        let rEnd = recognizer.processFrame(touches: [], timestamp: 1.08, config: config)
        XCTAssertFalse(rEnd.isEdgeSlideActive)
        XCTAssertFalse(rEnd.shouldSuppressPointer)
    }

    func testSameEdgeSupportsDifferentOneFingerAndTwoFingerActions() {
        let recognizer = EdgeSlideRecognizer()
        var bindings = EdgeBindingConfig.defaults
        bindings[.right] = EdgeBindingConfig(
            oneFinger: EdgeSlotConfig(isEnabled: true, preset: .volume),
            twoFinger: EdgeSlotConfig(isEnabled: true, preset: .mediaTrack)
        )
        let config = ConfigSnapshot(edgeZoneWidth: 0.08, edgeStepDistance: 0.05, edgeBindings: bindings)

        // 1) 1-finger slide on right edge -> Volume
        _ = recognizer.processFrame(touches: [NormalizedTouchPoint(x: 0.96, y: 0.40)], timestamp: 1.00, config: config)
        let r1 = recognizer.processFrame(touches: [NormalizedTouchPoint(x: 0.96, y: 0.47)], timestamp: 1.03, config: config)
        XCTAssertTrue(r1.isEdgeSlideActive)
        XCTAssertEqual(r1.steps.first?.fingerCount, 1)
        XCTAssertEqual(r1.steps.first?.slot.preset, .volume)
        XCTAssertEqual(r1.steps.first?.direction, 1)

        // Lift fingers
        _ = recognizer.processFrame(touches: [], timestamp: 1.10, config: config)

        // 2) Staggered 2-finger landing on the SAME right edge -> upgrades seamlessly to Media Track!
        _ = recognizer.processFrame(touches: [NormalizedTouchPoint(x: 0.96, y: 0.40)], timestamp: 2.00, config: config)
        let r2Land = recognizer.processFrame(
            touches: [
                NormalizedTouchPoint(x: 0.96, y: 0.40),
                NormalizedTouchPoint(x: 0.95, y: 0.45)
            ],
            timestamp: 2.03,
            config: config
        )
        XCTAssertFalse(r2Land.isEdgeSlideActive)

        // Slide up by 0.11 (discrete preset threshold >= 0.09)
        let r2Slide = recognizer.processFrame(
            touches: [
                NormalizedTouchPoint(x: 0.96, y: 0.51),
                NormalizedTouchPoint(x: 0.95, y: 0.56)
            ],
            timestamp: 2.07,
            config: config
        )
        XCTAssertTrue(r2Slide.isEdgeSlideActive)
        XCTAssertTrue(r2Slide.shouldSuppressPointer)
        XCTAssertEqual(r2Slide.steps.count, 1)
        XCTAssertEqual(r2Slide.steps.first?.edge, .right)
        XCTAssertEqual(r2Slide.steps.first?.fingerCount, 2)
        XCTAssertEqual(r2Slide.steps.first?.slot.preset, .mediaTrack)
        XCTAssertEqual(r2Slide.steps.first?.direction, 1)
    }

    func testLeftEdgeOneFingerSlideControlsDisplayBrightness() {
        let recognizer = EdgeSlideRecognizer()
        let config = ConfigSnapshot(edgeZoneWidth: 0.08, edgeStepDistance: 0.05)

        _ = recognizer.processFrame(touches: [NormalizedTouchPoint(x: 0.03, y: 0.50)], timestamp: 1.0, config: config)
        let r1 = recognizer.processFrame(touches: [NormalizedTouchPoint(x: 0.03, y: 0.43)], timestamp: 1.03, config: config)

        XCTAssertTrue(r1.isEdgeSlideActive)
        XCTAssertEqual(r1.steps.count, 1)
        XCTAssertEqual(r1.steps.first?.edge, .left)
        XCTAssertEqual(r1.steps.first?.slot.preset, .displayBrightness)
        XCTAssertEqual(r1.steps.first?.direction, -1)
    }

    func testTopEdgeOneFingerSlideControlsKeyboardBrightness() {
        let recognizer = EdgeSlideRecognizer()
        let config = ConfigSnapshot(edgeZoneWidth: 0.08, edgeStepDistance: 0.05)

        _ = recognizer.processFrame(touches: [NormalizedTouchPoint(x: 0.40, y: 0.96)], timestamp: 2.0, config: config)
        let r1 = recognizer.processFrame(touches: [NormalizedTouchPoint(x: 0.47, y: 0.96)], timestamp: 2.03, config: config)

        XCTAssertTrue(r1.isEdgeSlideActive)
        XCTAssertEqual(r1.steps.count, 1)
        XCTAssertEqual(r1.steps.first?.edge, .top)
        XCTAssertEqual(r1.steps.first?.slot.preset, .keyboardBrightness)
        XCTAssertEqual(r1.steps.first?.direction, 1)
    }

    func testTwoFingerOnlyBottomEdgeAllowsStaggeredSecondFingerLanding() {
        let recognizer = EdgeSlideRecognizer()
        var bindings = EdgeBindingConfig.defaults
        bindings[.bottom] = EdgeBindingConfig(
            oneFinger: EdgeSlotConfig(isEnabled: false, preset: .switchTab),
            twoFinger: EdgeSlotConfig(isEnabled: true, preset: .mediaTrack)
        )
        let config = ConfigSnapshot(edgeZoneWidth: 0.08, edgeStepDistance: 0.05, edgeBindings: bindings)

        let r0 = recognizer.processFrame(
            touches: [NormalizedTouchPoint(x: 0.40, y: 0.04)],
            timestamp: 3.00,
            config: config
        )
        XCTAssertFalse(r0.isEdgeSlideActive)

        let r1 = recognizer.processFrame(
            touches: [
                NormalizedTouchPoint(x: 0.40, y: 0.04),
                NormalizedTouchPoint(x: 0.46, y: 0.05)
            ],
            timestamp: 3.03,
            config: config
        )
        XCTAssertFalse(r1.isEdgeSlideActive)

        let r2 = recognizer.processFrame(
            touches: [
                NormalizedTouchPoint(x: 0.51, y: 0.04),
                NormalizedTouchPoint(x: 0.57, y: 0.05)
            ],
            timestamp: 3.07,
            config: config
        )
        XCTAssertTrue(r2.isEdgeSlideActive)
        XCTAssertTrue(r2.shouldSuppressPointer)
        XCTAssertEqual(r2.steps.count, 1)
        XCTAssertEqual(r2.steps.first?.edge, .bottom)
        XCTAssertEqual(r2.steps.first?.fingerCount, 2)
        XCTAssertEqual(r2.steps.first?.slot.preset, .mediaTrack)
        XCTAssertEqual(r2.steps.first?.direction, 1)
    }

    func testTouchStartingInCenterNeverTriggersWhenDraggedIntoEdge() {
        let recognizer = EdgeSlideRecognizer()
        let config = ConfigSnapshot(edgeZoneWidth: 0.08, edgeStepDistance: 0.05)

        _ = recognizer.processFrame(touches: [NormalizedTouchPoint(x: 0.50, y: 0.50)], timestamp: 4.0, config: config)
        _ = recognizer.processFrame(touches: [NormalizedTouchPoint(x: 0.96, y: 0.50)], timestamp: 4.02, config: config)
        let r2 = recognizer.processFrame(touches: [NormalizedTouchPoint(x: 0.96, y: 0.70)], timestamp: 4.05, config: config)

        XCTAssertFalse(r2.isEdgeSlideActive)
        XCTAssertFalse(r2.shouldSuppressPointer)
        XCTAssertTrue(r2.steps.isEmpty)
    }

    func testInwardDragFromEdgeCancelsGesture() {
        let recognizer = EdgeSlideRecognizer()
        let config = ConfigSnapshot(edgeZoneWidth: 0.08, edgeStepDistance: 0.05)

        _ = recognizer.processFrame(touches: [NormalizedTouchPoint(x: 0.96, y: 0.50)], timestamp: 5.0, config: config)
        let r1 = recognizer.processFrame(touches: [NormalizedTouchPoint(x: 0.85, y: 0.52)], timestamp: 5.02, config: config)
        let r2 = recognizer.processFrame(touches: [NormalizedTouchPoint(x: 0.85, y: 0.70)], timestamp: 5.05, config: config)

        XCTAssertFalse(r1.isEdgeSlideActive)
        XCTAssertFalse(r2.isEdgeSlideActive)
        XCTAssertTrue(r2.steps.isEmpty)
    }

    func testThreeFingersCancelEdgeSlideImmediately() {
        let recognizer = EdgeSlideRecognizer()
        let config = ConfigSnapshot(edgeZoneWidth: 0.08, edgeStepDistance: 0.05)

        _ = recognizer.processFrame(touches: [NormalizedTouchPoint(x: 0.96, y: 0.50)], timestamp: 6.0, config: config)
        let r1 = recognizer.processFrame(
            touches: [
                NormalizedTouchPoint(x: 0.96, y: 0.50),
                NormalizedTouchPoint(x: 0.95, y: 0.55),
                NormalizedTouchPoint(x: 0.95, y: 0.60)
            ],
            timestamp: 6.02,
            config: config
        )

        XCTAssertFalse(r1.isEdgeSlideActive)
        XCTAssertFalse(r1.shouldSuppressPointer)
        XCTAssertTrue(r1.steps.isEmpty)
    }

    func testInvertDirectionAndDualSlotCodableRoundTrip() throws {
        let pos = ShortcutBinding(keyCode: 124, modifiers: 0x40000, displayLabel: "⌃→")
        let neg = ShortcutBinding(keyCode: 123, modifiers: 0x40000, displayLabel: "⌃←")
        let binding = EdgeBindingConfig(
            oneFinger: EdgeSlotConfig(
                isEnabled: true,
                preset: .customShortcut,
                invertDirection: true,
                customPositiveShortcut: pos,
                customNegativeShortcut: neg
            ),
            twoFinger: EdgeSlotConfig(
                isEnabled: true,
                preset: .zoom
            )
        )

        let data = try JSONEncoder().encode([TrackpadEdge.right: binding])
        let decoded = try JSONDecoder().decode([TrackpadEdge: EdgeBindingConfig].self, from: data)
        XCTAssertEqual(decoded[.right], binding)

        let recognizer = EdgeSlideRecognizer()
        let config = ConfigSnapshot(edgeZoneWidth: 0.08, edgeStepDistance: 0.05, edgeBindings: decoded)
        _ = recognizer.processFrame(touches: [NormalizedTouchPoint(x: 0.96, y: 0.40)], timestamp: 7.0, config: config)
        let r1 = recognizer.processFrame(touches: [NormalizedTouchPoint(x: 0.96, y: 0.52)], timestamp: 7.04, config: config)

        XCTAssertEqual(r1.steps.first?.direction, -1)
        XCTAssertEqual(r1.steps.first?.slot.customNegativeShortcut, neg)
    }

    func testTopEdgeCompensatesForTrackpadAspectRatioToMatchPhysicalWidth() {
        let recognizer = EdgeSlideRecognizer()
        // At 5% width, top edge physical depth corresponds to ~7.75% of trackpad height (0.05 * 1.55)
        let config = ConfigSnapshot(edgeZoneWidth: 0.05, edgeStepDistance: 0.05)

        // y = 0.93 -> 7% from top (physical distance 0.07 / 1.55 = 0.045 <= 0.05) -> must trigger!
        _ = recognizer.processFrame(touches: [NormalizedTouchPoint(x: 0.40, y: 0.93)], timestamp: 8.0, config: config)
        let r1 = recognizer.processFrame(touches: [NormalizedTouchPoint(x: 0.47, y: 0.93)], timestamp: 8.03, config: config)

        XCTAssertTrue(r1.isEdgeSlideActive)
        XCTAssertEqual(r1.steps.first?.edge, .top)
        XCTAssertEqual(r1.steps.first?.slot.preset, .keyboardBrightness)
        XCTAssertEqual(r1.steps.first?.direction, 1)
    }
}
