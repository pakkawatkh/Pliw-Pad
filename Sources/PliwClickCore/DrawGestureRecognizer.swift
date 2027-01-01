import Foundation

public struct DrawGestureMatch: Equatable, Sendable {
    public let binding: DrawGestureBinding
    public let score: Float

    public init(binding: DrawGestureBinding, score: Float) {
        self.binding = binding
        self.score = score
    }
}

public struct DrawGestureFrameResult: Equatable, Sendable {
    public let isDrawingActive: Bool
    public let shouldSuppressPointer: Bool
    public let fingerCount: Int
    public let livePoints: [GesturePoint]
    public let previewMatch: DrawGestureMatch?
    public let triggeredMatch: DrawGestureMatch?
    public let didFinishWithoutMatch: Bool

    public init(
        isDrawingActive: Bool,
        shouldSuppressPointer: Bool,
        fingerCount: Int = 0,
        livePoints: [GesturePoint],
        previewMatch: DrawGestureMatch? = nil,
        triggeredMatch: DrawGestureMatch? = nil,
        didFinishWithoutMatch: Bool = false
    ) {
        self.isDrawingActive = isDrawingActive
        self.shouldSuppressPointer = shouldSuppressPointer
        self.fingerCount = fingerCount
        self.livePoints = livePoints
        self.previewMatch = previewMatch
        self.triggeredMatch = triggeredMatch
        self.didFinishWithoutMatch = didFinishWithoutMatch
    }

    public static let idle = DrawGestureFrameResult(
        isDrawingActive: false,
        shouldSuppressPointer: false,
        fingerCount: 0,
        livePoints: []
    )
}

/// Pure `$1 Unistroke` recognizer using uniform aspect-preserving scaling and bounded rotation
/// alignment (±28°) so directional gestures (e.g. `C` vs `U`, `V` vs `^`, `L` vs `Γ`) remain distinct
/// while still forgiving natural wrist tilt.
public final class DrawGestureRecognizer {
    private enum State {
        case idle
        case candidate(anchor: GesturePoint, points: [GesturePoint], fingerCount: Int)
        case drawing(points: [GesturePoint], fingerCount: Int)
        case cancelled
    }

    private var state: State = .idle

    public static let sampleCount: Int = 64
    private static let angleRangeRad: Float = 38.0 * .pi / 180.0
    private static let anglePrecisionRad: Float = 2.0 * .pi / 180.0
    private static let phi: Float = 0.5 * (-1.0 + Float(5.0).squareRoot())
    /// Half-diagonal of the unit normalization square `[-0.5, 0.5]^2`.
    private static let halfDiagonal: Float = Float(2.0).squareRoot() * 0.5

    // Interaction thresholds (normalized to trackpad size)
    private let activationThreshold: Float = 0.035
    private let minPointSpacing: Float = 0.004
    private let minMatchPathLength: Float = 0.09

    public init() {}

    public func reset() {
        state = .idle
    }

    /// Cancels the active gesture session until touches lift or modifier is released.
    public func cancel() {
        state = .cancelled
    }

    public func processFrame(
        touches: [NormalizedTouchPoint],
        isModifierHeld: Bool,
        timestamp: TimeInterval,
        config: ConfigSnapshot
    ) -> DrawGestureFrameResult {
        _ = timestamp
        guard config.isEnabled, config.drawGesturesEnabled else {
            state = .idle
            return .idle
        }

        // Release modifier: finalize if currently drawing
        if !isModifierHeld {
            return finalizeIfDrawing(config: config, fingersStillDown: false)
        }

        // Filter out palm-sized contacts when edge palm rejection is enabled
        let activeTouches: [NormalizedTouchPoint]
        if config.edgePalmRejectionEnabled {
            activeTouches = touches.filter { !config.edgePalmRejectionLevel.isLikelyPalm($0) }
        } else {
            activeTouches = touches
        }

        // All valid fingers lifted: finalize if currently drawing, otherwise reset to idle
        guard !activeTouches.isEmpty else {
            if case .drawing = state {
                return finalizeIfDrawing(config: config, fingersStillDown: false)
            }
            state = .idle
            return .idle
        }

        let count = activeTouches.count
        let supportedCounts = Self.supportedFingerCounts(in: config)
        let maxSupported = supportedCounts.max() ?? 1
        let point = Self.touchCentroid(activeTouches)

        switch state {
        case .cancelled:
            return .idle

        case .idle:
            if count > maxSupported {
                state = .cancelled
                return .idle
            }
            state = .candidate(anchor: point, points: [point], fingerCount: count)
            return .idle

        case .candidate(let anchor, var points, let currentCount):
            if count > maxSupported {
                state = .cancelled
                return .idle
            }
            if count > currentCount {
                // Additional finger landed during initial placement: upgrade finger count cleanly
                state = .candidate(anchor: point, points: [point], fingerCount: count)
                return .idle
            }
            if count < currentCount {
                state = .cancelled
                return .idle
            }
            if let last = points.last, last.distance(to: point) >= minPointSpacing {
                points.append(point)
            }
            let moved = Self.pathLength(points)
            if moved >= activationThreshold || anchor.distance(to: point) >= activationThreshold {
                guard supportedCounts.contains(count) else {
                    state = .cancelled
                    return .idle
                }
                state = .drawing(points: points, fingerCount: count)
                let preview = matchIfLongEnough(points: points, fingerCount: count, config: config)
                return DrawGestureFrameResult(
                    isDrawingActive: true,
                    shouldSuppressPointer: true,
                    fingerCount: count,
                    livePoints: points,
                    previewMatch: preview
                )
            }
            state = .candidate(anchor: anchor, points: points, fingerCount: currentCount)
            return .idle

        case .drawing(var points, let lockedCount):
            if count < lockedCount {
                // Finger lifted at end of multi-finger stroke: finalize immediately and wait for remaining fingers to lift
                return finalizeIfDrawing(config: config, fingersStillDown: true)
            }
            if count > lockedCount {
                state = .cancelled
                return .idle
            }
            if let last = points.last, last.distance(to: point) >= minPointSpacing {
                points.append(point)
            }
            state = .drawing(points: points, fingerCount: lockedCount)
            let preview = matchIfLongEnough(points: points, fingerCount: lockedCount, config: config)
            return DrawGestureFrameResult(
                isDrawingActive: true,
                shouldSuppressPointer: true,
                fingerCount: lockedCount,
                livePoints: points,
                previewMatch: preview
            )
        }
    }

    private func finalizeIfDrawing(config: ConfigSnapshot, fingersStillDown: Bool) -> DrawGestureFrameResult {
        guard case .drawing(let points, let fingerCount) = state else {
            state = fingersStillDown ? .cancelled : .idle
            return .idle
        }
        state = fingersStillDown ? .cancelled : .idle

        guard Self.pathLength(points) >= minMatchPathLength else {
            return .idle
        }

        if let match = Self.bestMatch(
            points: points,
            bindings: config.drawBindings,
            minScore: config.drawMinScore,
            fingerCount: fingerCount
        ) {
            return DrawGestureFrameResult(
                isDrawingActive: false,
                shouldSuppressPointer: false,
                fingerCount: fingerCount,
                livePoints: points,
                previewMatch: match,
                triggeredMatch: match,
                didFinishWithoutMatch: false
            )
        }

        return DrawGestureFrameResult(
            isDrawingActive: false,
            shouldSuppressPointer: false,
            fingerCount: fingerCount,
            livePoints: points,
            previewMatch: nil,
            triggeredMatch: nil,
            didFinishWithoutMatch: true
        )
    }

    private func matchIfLongEnough(
        points: [GesturePoint],
        fingerCount: Int,
        config: ConfigSnapshot
    ) -> DrawGestureMatch? {
        guard Self.pathLength(points) >= minMatchPathLength else {
            return nil
        }
        return Self.bestMatch(
            points: points,
            bindings: config.drawBindings,
            minScore: config.drawMinScore,
            fingerCount: fingerCount
        )
    }

    private static func supportedFingerCounts(in config: ConfigSnapshot) -> Set<Int> {
        var counts = Set<Int>()
        for binding in config.drawBindings where binding.isEnabled && binding.templatePoints.count >= 4 {
            counts.insert(binding.fingerCount)
        }
        return counts
    }

    private static func touchCentroid(_ touches: [NormalizedTouchPoint]) -> GesturePoint {
        var sx: Float = 0
        var sy: Float = 0
        for t in touches {
            sx += t.x
            sy += t.y
        }
        let inv = 1.0 / Float(touches.count)
        return GesturePoint(x: sx * inv, y: sy * inv)
    }

    // MARK: - Unistroke Geometry

    public static func bestMatch(
        points: [GesturePoint],
        bindings: [DrawGestureBinding],
        minScore: Float,
        fingerCount: Int = 1
    ) -> DrawGestureMatch? {
        guard points.count >= 4 else { return nil }
        let smoothed = smooth(points, passes: 2)
        let candidate = normalize(smoothed)
        guard candidate.count == sampleCount else { return nil }
        let candidateClosed = isClosedLoop(candidate, threshold: 0.45)
        let reversedCandidate = Array(candidate.reversed())

        var bestBinding: DrawGestureBinding?
        var bestDistance = Float.greatestFiniteMagnitude

        for binding in bindings where binding.isEnabled && binding.fingerCount == fingerCount && binding.templatePoints.count >= 4 {
            let template = normalize(binding.templatePoints)
            guard template.count == candidate.count else { continue }

            let d: Float
            if isClosedLoop(template, threshold: 0.35) && candidateClosed {
                // Closed loops (like "O") match regardless of starting point or CW/CCW direction
                var minLoopDist = Float.greatestFiniteMagnitude
                let strideStep = 4
                for shift in stride(from: 0, to: sampleCount, by: strideStep) {
                    let fwd = shifted(candidate, by: shift)
                    let df = distanceAtBestAngle(
                        points: fwd,
                        template: template,
                        minAngle: -angleRangeRad,
                        maxAngle: angleRangeRad,
                        threshold: anglePrecisionRad
                    )
                    if df < minLoopDist { minLoopDist = df }

                    let rev = shifted(reversedCandidate, by: shift)
                    let dr = distanceAtBestAngle(
                        points: rev,
                        template: template,
                        minAngle: -angleRangeRad,
                        maxAngle: angleRangeRad,
                        threshold: anglePrecisionRad
                    )
                    if dr < minLoopDist { minLoopDist = dr }
                }
                d = minLoopDist
            } else {
                d = distanceAtBestAngle(
                    points: candidate,
                    template: template,
                    minAngle: -angleRangeRad,
                    maxAngle: angleRangeRad,
                    threshold: anglePrecisionRad
                )
            }

            if d < bestDistance {
                bestDistance = d
                bestBinding = binding
            }
        }

        guard let match = bestBinding else { return nil }
        let score = max(0.0, min(1.0, 1.0 - (bestDistance / halfDiagonal)))
        guard score >= minScore else { return nil }
        return DrawGestureMatch(binding: match, score: score)
    }

    /// Applies lightweight moving-average smoothing to remove hand jitter while keeping endpoints anchored.
    public static func smooth(_ points: [GesturePoint], passes: Int = 2) -> [GesturePoint] {
        guard points.count >= 3, passes > 0 else { return points }
        var current = points
        for _ in 0..<passes {
            var next = current
            for i in 1..<(current.count - 1) {
                let prev = current[i - 1]
                let curr = current[i]
                let nxt = current[i + 1]
                next[i] = GesturePoint(
                    x: 0.25 * prev.x + 0.5 * curr.x + 0.25 * nxt.x,
                    y: 0.25 * prev.y + 0.5 * curr.y + 0.25 * nxt.y
                )
            }
            current = next
        }
        return current
    }

    public static func isClosedLoop(_ normalizedPoints: [GesturePoint], threshold: Float = 0.35) -> Bool {
        guard let first = normalizedPoints.first, let last = normalizedPoints.last else { return false }
        return first.distance(to: last) <= threshold
    }

    private static func shifted(_ points: [GesturePoint], by offset: Int) -> [GesturePoint] {
        let n = points.count
        guard n > 0, offset != 0 else { return points }
        let k = ((offset % n) + n) % n
        return Array(points[k..<n] + points[0..<k])
    }

    public static func normalize(_ points: [GesturePoint], count: Int = sampleCount) -> [GesturePoint] {
        guard points.count >= 2, count >= 2 else { return [] }
        let resampled = resample(points, count: count)
        guard resampled.count == count else { return [] }

        let center = centroid(resampled)
        var translated = resampled.map { GesturePoint(x: $0.x - center.x, y: $0.y - center.y) }

        var minX = Float.greatestFiniteMagnitude
        var maxX = -Float.greatestFiniteMagnitude
        var minY = Float.greatestFiniteMagnitude
        var maxY = -Float.greatestFiniteMagnitude
        for p in translated {
            if p.x < minX { minX = p.x }
            if p.x > maxX { maxX = p.x }
            if p.y < minY { minY = p.y }
            if p.y > maxY { maxY = p.y }
        }

        let maxDim = max(maxX - minX, maxY - minY)
        guard maxDim > 1e-4 else { return [] }

        for i in translated.indices {
            translated[i] = GesturePoint(
                x: translated[i].x / maxDim,
                y: translated[i].y / maxDim
            )
        }
        return translated
    }

    public static func resample(_ points: [GesturePoint], count: Int = sampleCount) -> [GesturePoint] {
        guard points.count >= 2, count >= 2 else { return points }
        let total = pathLength(points)
        guard total > 1e-5 else { return [] }

        let interval = total / Float(count - 1)
        var src = points
        var output: [GesturePoint] = [src[0]]
        var accumulated: Float = 0

        var i = 1
        while i < src.count {
            let d = src[i - 1].distance(to: src[i])
            if (accumulated + d) >= interval && d > 1e-6 {
                let ratio = (interval - accumulated) / d
                let q = GesturePoint(
                    x: src[i - 1].x + ratio * (src[i].x - src[i - 1].x),
                    y: src[i - 1].y + ratio * (src[i].y - src[i - 1].y)
                )
                output.append(q)
                src.insert(q, at: i)
                accumulated = 0
                i += 1
            } else {
                accumulated += d
                i += 1
            }
        }

        while output.count < count {
            output.append(src[src.count - 1])
        }
        if output.count > count {
            output.removeLast(output.count - count)
        }
        return output
    }

    public static func pathLength(_ points: [GesturePoint]) -> Float {
        guard points.count >= 2 else { return 0 }
        var total: Float = 0
        for i in 1..<points.count {
            total += points[i - 1].distance(to: points[i])
        }
        return total
    }

    private static func centroid(_ points: [GesturePoint]) -> GesturePoint {
        var sx: Float = 0
        var sy: Float = 0
        for p in points {
            sx += p.x
            sy += p.y
        }
        let inv = 1.0 / Float(points.count)
        return GesturePoint(x: sx * inv, y: sy * inv)
    }

    private static func distanceAtBestAngle(
        points: [GesturePoint],
        template: [GesturePoint],
        minAngle: Float,
        maxAngle: Float,
        threshold: Float
    ) -> Float {
        var a = minAngle
        var b = maxAngle
        var x1 = phi * a + (1.0 - phi) * b
        var x2 = (1.0 - phi) * a + phi * b
        var f1 = distanceAtAngle(points: points, template: template, angle: x1)
        var f2 = distanceAtAngle(points: points, template: template, angle: x2)

        while abs(b - a) > threshold {
            if f1 < f2 {
                b = x2
                x2 = x1
                f2 = f1
                x1 = phi * a + (1.0 - phi) * b
                f1 = distanceAtAngle(points: points, template: template, angle: x1)
            } else {
                a = x1
                x1 = x2
                f1 = f2
                x2 = (1.0 - phi) * a + phi * b
                f2 = distanceAtAngle(points: points, template: template, angle: x2)
            }
        }
        return min(f1, f2)
    }

    private static func distanceAtAngle(
        points: [GesturePoint],
        template: [GesturePoint],
        angle: Float
    ) -> Float {
        let c = cos(angle)
        let s = sin(angle)
        var total: Float = 0
        for i in 0..<points.count {
            let p = points[i]
            let rx = p.x * c - p.y * s
            let ry = p.x * s + p.y * c
            let dx = template[i].x - rx
            let dy = template[i].y - ry
            total += (dx * dx + dy * dy).squareRoot()
        }
        return total / Float(points.count)
    }
}
