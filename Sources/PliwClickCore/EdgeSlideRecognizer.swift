import Foundation

public struct EdgeSlideStep: Equatable, Sendable {
    public let edge: TrackpadEdge
    public let fingerCount: Int
    public let slot: EdgeSlotConfig
    /// `+1` for positive direction (up / right, or inverted), `-1` for negative direction (down / left, or inverted).
    public let direction: Int

    public init(edge: TrackpadEdge, fingerCount: Int, slot: EdgeSlotConfig, direction: Int) {
        self.edge = edge
        self.fingerCount = fingerCount
        self.slot = slot
        self.direction = direction
    }
}

public struct EdgeSlideFrameResult: Equatable, Sendable {
    public let isEdgeSlideActive: Bool
    public let shouldSuppressPointer: Bool
    public let steps: [EdgeSlideStep]

    public init(isEdgeSlideActive: Bool, shouldSuppressPointer: Bool, steps: [EdgeSlideStep]) {
        self.isEdgeSlideActive = isEdgeSlideActive
        self.shouldSuppressPointer = shouldSuppressPointer
        self.steps = steps
    }

    public static let idle = EdgeSlideFrameResult(
        isEdgeSlideActive: false,
        shouldSuppressPointer: false,
        steps: []
    )
}

/// Pure, thread-safe state machine for 4-edge trackpad sliders supporting independent
/// 1-finger AND 2-finger actions simultaneously on every edge.
public final class EdgeSlideRecognizer {
    private enum State {
        case idle
        case rejected
        case waitingForSecondFinger(edge: TrackpadEdge, startTime: TimeInterval, anchor: SIMD2<Float>)
        case candidate(edge: TrackpadEdge, fingerCount: Int, startTime: TimeInterval, anchor: SIMD2<Float>, lastPos: SIMD2<Float>)
        case active(edge: TrackpadEdge, fingerCount: Int, lastPos: SIMD2<Float>, accumulatedDelta: Float)
    }

    private var state: State = .idle

    /// Typical MacBook trackpad physical aspect ratio (width / height ≈ 1.55).
    /// Used so top/bottom edges have the exact same physical thickness (in mm) as left/right edges.
    public static let trackpadAspectRatio: Float = 1.55

    // Tuning constants (normalized to trackpad width)
    private let secondFingerSettleWindow: TimeInterval = 0.10
    private let activationPrimaryThreshold: Float = 0.025
    private let candidateCrossCancelThreshold: Float = 0.045
    private let candidateAxisRatio: Float = 1.5
    private let activeEdgeGraceMargin: Float = 0.09

    public init() {}

    public func reset() {
        state = .idle
    }

    public func processFrame(
        touches: [NormalizedTouchPoint],
        timestamp: TimeInterval,
        config: ConfigSnapshot,
        lastKeyDownTimestamp: TimeInterval? = nil
    ) -> EdgeSlideFrameResult {
        guard config.isEnabled, config.edgeSlidersEnabled else {
            state = .idle
            return .idle
        }

        let count = touches.count
        if count == 0 {
            state = .idle
            return .idle
        }

        // Never interfere with 3+ finger gestures (middle-click / macOS system gestures)
        if count > 2 {
            state = .rejected
            return .idle
        }

        // Palm rejection: reject any frame containing a palm-sized contact
        if config.edgePalmRejectionEnabled,
           touches.contains(where: { config.edgePalmRejectionLevel.isLikelyPalm($0) }) {
            state = .rejected
            return .idle
        }

        let zoneWidth = max(0.02, min(0.20, config.edgeZoneWidth))
        let centroid = computeCentroid(touches)

        switch state {
        case .rejected:
            return .idle

        case .idle:
            // Disable-while-typing cooldown: prevent resting palms from starting a new edge slide
            if config.edgeDisableWhileTyping,
               let lastKey = lastKeyDownTimestamp,
               timestamp >= lastKey,
               (timestamp - lastKey) < config.edgeTypingCooldownSec {
                state = .rejected
                return .idle
            }

            guard let matched = matchEdgeForStart(touches: touches, zoneWidth: zoneWidth, config: config) else {
                state = .rejected
                return .idle
            }

            let binding = matched.binding
            if count == 1 {
                if binding.oneFinger.isEnabled {
                    state = .candidate(
                        edge: matched.edge,
                        fingerCount: 1,
                        startTime: timestamp,
                        anchor: centroid,
                        lastPos: centroid
                    )
                } else if binding.twoFinger.isEnabled {
                    state = .waitingForSecondFinger(
                        edge: matched.edge,
                        startTime: timestamp,
                        anchor: centroid
                    )
                } else {
                    state = .rejected
                }
            } else if count == 2 {
                if binding.twoFinger.isEnabled {
                    state = .candidate(
                        edge: matched.edge,
                        fingerCount: 2,
                        startTime: timestamp,
                        anchor: centroid,
                        lastPos: centroid
                    )
                } else {
                    state = .rejected
                }
            }
            return .idle

        case .waitingForSecondFinger(let edge, let startTime, let anchor):
            guard let binding = config.edgeBindings[edge], binding.twoFinger.isEnabled else {
                state = .rejected
                return .idle
            }

            if count == 2 {
                if allTouchesInEdge(touches, edge: edge, zoneWidth: zoneWidth + 0.035) {
                    state = .candidate(
                        edge: edge,
                        fingerCount: 2,
                        startTime: timestamp,
                        anchor: centroid,
                        lastPos: centroid
                    )
                    return .idle
                } else {
                    state = .rejected
                    return .idle
                }
            }

            // Still 1 finger: cancel if settle window expired or finger moved significantly
            let elapsed = timestamp - startTime
            let moved = abs(centroid.x - anchor.x) + abs(centroid.y - anchor.y)
            if elapsed > secondFingerSettleWindow || moved > 0.04 {
                state = .rejected
            }
            return .idle

        case .candidate(let edge, let expectedFingers, let startTime, let anchor, _):
            guard let binding = config.edgeBindings[edge] else {
                state = .rejected
                return .idle
            }

            // Seamless upgrade: if 1 finger was in candidate on an edge that ALSO enables 2-finger,
            // and a 2nd finger lands in that edge within the settle window, promote to 2-finger candidate!
            if expectedFingers == 1 && count == 2 {
                let elapsed = timestamp - startTime
                if binding.twoFinger.isEnabled,
                   elapsed <= secondFingerSettleWindow,
                   allTouchesInEdge(touches, edge: edge, zoneWidth: zoneWidth + 0.035) {
                    state = .candidate(
                        edge: edge,
                        fingerCount: 2,
                        startTime: timestamp,
                        anchor: centroid,
                        lastPos: centroid
                    )
                    return .idle
                } else {
                    // Otherwise cancel so normal 2-finger scroll works unimpeded
                    state = .rejected
                    return .idle
                }
            }

            if count != expectedFingers {
                state = .rejected
                return .idle
            }

            guard let slot = binding.slot(forFingers: expectedFingers), slot.isEnabled else {
                state = .rejected
                return .idle
            }

            let delta = centroid - anchor
            let primary = edge.isVertical ? delta.y : delta.x
            let cross = edge.isVertical ? delta.x : delta.y

            if abs(cross) > candidateCrossCancelThreshold {
                state = .rejected
                return .idle
            }

            if abs(primary) >= activationPrimaryThreshold && abs(primary) >= abs(cross) * candidateAxisRatio {
                let (steps, remainder) = extractSteps(
                    accumulated: primary,
                    edge: edge,
                    fingerCount: expectedFingers,
                    slot: slot,
                    baseStep: config.edgeStepDistance
                )
                state = .active(
                    edge: edge,
                    fingerCount: expectedFingers,
                    lastPos: centroid,
                    accumulatedDelta: remainder
                )
                return EdgeSlideFrameResult(
                    isEdgeSlideActive: true,
                    shouldSuppressPointer: true,
                    steps: steps
                )
            }

            state = .candidate(
                edge: edge,
                fingerCount: expectedFingers,
                startTime: startTime,
                anchor: anchor,
                lastPos: centroid
            )
            let earlySuppress = abs(primary) > 0.012 && abs(primary) > abs(cross) * 1.4
            return EdgeSlideFrameResult(
                isEdgeSlideActive: false,
                shouldSuppressPointer: earlySuppress,
                steps: []
            )

        case .active(let edge, let expectedFingers, let lastPos, let prevAccumulated):
            guard let binding = config.edgeBindings[edge],
                  let slot = binding.slot(forFingers: expectedFingers),
                  slot.isEnabled else {
                state = .rejected
                return .idle
            }

            if count != expectedFingers {
                state = .rejected
                return .idle
            }

            if !allTouchesInEdge(touches, edge: edge, zoneWidth: zoneWidth + activeEdgeGraceMargin) {
                state = .rejected
                return .idle
            }

            let stepDelta = centroid - lastPos
            let primaryDelta = edge.isVertical ? stepDelta.y : stepDelta.x
            let totalAccumulated = prevAccumulated + primaryDelta

            let (steps, remainder) = extractSteps(
                accumulated: totalAccumulated,
                edge: edge,
                fingerCount: expectedFingers,
                slot: slot,
                baseStep: config.edgeStepDistance
            )

            state = .active(
                edge: edge,
                fingerCount: expectedFingers,
                lastPos: centroid,
                accumulatedDelta: remainder
            )

            return EdgeSlideFrameResult(
                isEdgeSlideActive: true,
                shouldSuppressPointer: true,
                steps: steps
            )
        }
    }

    // MARK: - Helpers

    private func computeCentroid(_ touches: [NormalizedTouchPoint]) -> SIMD2<Float> {
        var sum: SIMD2<Float> = .zero
        for t in touches {
            sum += SIMD2<Float>(t.x, t.y)
        }
        return sum / Float(touches.count)
    }

    /// Returns distance from the specified edge normalized to trackpad *width* so all 4 edges
    /// have identical physical thickness in millimeters regardless of trackpad aspect ratio.
    private func distanceFromEdge(_ point: NormalizedTouchPoint, edge: TrackpadEdge) -> Float {
        switch edge {
        case .left: return point.x
        case .right: return 1.0 - point.x
        case .bottom: return point.y / Self.trackpadAspectRatio
        case .top: return (1.0 - point.y) / Self.trackpadAspectRatio
        }
    }

    private func allTouchesInEdge(_ touches: [NormalizedTouchPoint], edge: TrackpadEdge, zoneWidth: Float) -> Bool {
        for t in touches {
            if distanceFromEdge(t, edge: edge) > zoneWidth {
                return false
            }
        }
        return true
    }

    private func matchEdgeForStart(
        touches: [NormalizedTouchPoint],
        zoneWidth: Float,
        config: ConfigSnapshot
    ) -> (edge: TrackpadEdge, binding: EdgeBindingConfig)? {
        let count = touches.count
        var best: (edge: TrackpadEdge, binding: EdgeBindingConfig, avgDist: Float, exactMatch: Bool)?

        for edge in TrackpadEdge.allCases {
            guard let binding = config.edgeBindings[edge], binding.hasAnyEnabled else { continue }

            let exactMatch = (count == 1 && binding.oneFinger.isEnabled)
                || (count == 2 && binding.twoFinger.isEnabled)
            let canWaitForSecond = (count == 1 && !binding.oneFinger.isEnabled && binding.twoFinger.isEnabled)
            guard exactMatch || canWaitForSecond else { continue }

            let effectiveZone = count == 2 ? (zoneWidth + 0.03) : zoneWidth
            guard allTouchesInEdge(touches, edge: edge, zoneWidth: effectiveZone) else { continue }

            let avgDist = touches.reduce(Float(0)) { $0 + distanceFromEdge($1, edge: edge) } / Float(count)

            if let current = best {
                if exactMatch != current.exactMatch {
                    if exactMatch {
                        best = (edge, binding, avgDist, exactMatch)
                    }
                } else if avgDist < current.avgDist {
                    best = (edge, binding, avgDist, exactMatch)
                }
            } else {
                best = (edge, binding, avgDist, exactMatch)
            }
        }

        if let best {
            return (best.edge, best.binding)
        }
        return nil
    }

    private func extractSteps(
        accumulated: Float,
        edge: TrackpadEdge,
        fingerCount: Int,
        slot: EdgeSlotConfig,
        baseStep: Float
    ) -> ([EdgeSlideStep], Float) {
        let clampedBase = max(0.02, min(0.15, baseStep))
        let stepThreshold = slot.preset.isDiscrete ? max(clampedBase * 1.8, 0.08) : clampedBase

        var remainder = accumulated
        var steps: [EdgeSlideStep] = []

        while abs(remainder) >= stepThreshold {
            let rawDir = remainder > 0 ? 1 : -1
            let effectiveDir = slot.invertDirection ? -rawDir : rawDir
            steps.append(EdgeSlideStep(edge: edge, fingerCount: fingerCount, slot: slot, direction: effectiveDir))
            remainder -= Float(rawDir) * stepThreshold
        }

        return (steps, remainder)
    }
}
