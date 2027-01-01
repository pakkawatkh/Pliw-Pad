import AppKit
import CoreGraphics
import Foundation
import MultitouchSupport
import PliwClickCore

/// Central input coordinator combining MultitouchSupport (Trackpad / Magic Mouse)
/// with CGEventTap (Middle-Click, Middle-Drag, and Universal Autoscroll).
final class InputController {
    static let shared = InputController()

    private let stateLock = NSLock()
    private let tapRecognizer = TapGestureRecognizer()
    private let doubleClickTracker = MultiFingerDoubleClickTracker()
    private let edgeRecognizer = EdgeSlideRecognizer()
    private let drawRecognizer = DrawGestureRecognizer()
    private var isTargetFingersDown = false
    private var convertedDragActive = false
    private var deferredPhysicalClickActive = false
    private var deferredPhysicalClickDownLocation: CGPoint = .zero
    private var suppressingDoubleClickUp = false
    private var pendingSingleClickWorkItem: DispatchWorkItem?
    private var isEdgeSlideSuppressingPointer = false
    private var isDrawGestureSuppressingPointer = false
    private var isCursorLocked = false
    private var previousTouchCount = 0
    private var edgeAnchorCursorPoint: CGPoint?
    private var lastKeyDownTimestamp: TimeInterval?
    private var currentModifierFlagsRaw: UInt64 = 0
    private var pressedKeyCodes: Set<UInt16> = []
    private var shortcutRecordingHandler: ((UInt16, CGEventFlags, String?) -> Void)?
    private var swallowedRecordingKeyCode: UInt16?

    private var currentDevices: [MTDevice] = []
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var restartTimer: Timer?
    private var isUserSessionActive = true

    private var ioMonitor: IOMultitouchMonitor?
    private var autoscrollEngine: AutoscrollEngine!
    private var drawOverlayController: DrawGestureOverlayController?
    private var hasStarted = false
    private var hasObservedSystemEvents = false

    private static let kCenterButton = Int64(CGMouseButton.center.rawValue)
    private static let kEscapeKeyCode: Int64 = 53

    private init() {}

    @MainActor
    func configure(overlay: AutoscrollOverlayController, drawOverlay: DrawGestureOverlayController? = nil) {
        self.autoscrollEngine = AutoscrollEngine(overlay: overlay)
        self.drawOverlayController = drawOverlay
        self.ioMonitor = IOMultitouchMonitor { [weak self] in
            self?.scheduleRestart(delay: 2.0, reason: "Multitouch device connected")
        }
    }

    @MainActor
    func start(accessibilityMonitor: AccessibilityMonitor) {
        guard !hasStarted else { return }
        hasStarted = true

        logger.info("Starting pliw-click input listeners")
        registerMultitouchDevices()
        ioMonitor?.start()
        observeSystemEvents()

        accessibilityMonitor.addListener { [weak self] trusted in
            guard let self, self.hasStarted else { return }
            if trusted {
                _ = self.startEventTap()
            } else {
                self.autoscrollEngine?.forceStop()
                self.stopEventTap()
            }
        }
    }

    @MainActor
    func stop() {
        guard hasStarted else { return }
        hasStarted = false
        logger.info("Stopping pliw-click input listeners")
        restartTimer?.invalidate()
        restartTimer = nil
        releaseCursorLock()
        cancelPendingDoubleClick()
        drawRecognizer.reset()
        drawOverlayController?.hide()
        autoscrollEngine?.forceStop()
        stopMultitouchDevices()
        stopEventTap()
        ioMonitor?.stop()
    }

    @MainActor
    func restartListeners() {
        logger.info("Restarting pliw-click listeners...")
        releaseCursorLock()
        cancelPendingDoubleClick()
        drawRecognizer.reset()
        drawOverlayController?.hide()
        autoscrollEngine?.forceStop()
        stopMultitouchDevices()
        stopEventTap()

        guard hasStarted, isUserSessionActive else { return }

        registerMultitouchDevices()
        if SystemPermissions.isAccessibilityGranted(prompt: false) {
            _ = startEventTap()
        }
    }

    func scheduleRestart(delay: TimeInterval, reason: String) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.hasStarted, self.isUserSessionActive else { return }
            logger.info("Scheduling restart (\(reason)) in \(delay)s")
            self.restartTimer?.invalidate()
            self.restartTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.restartListeners()
                }
            }
        }
    }

    /// Intercepts the next keyDown at the HID CGEventTap level so system hotkeys
    /// (e.g. ⌘⌃⇧4 Screenshot, ⌘Space Spotlight) are captured cleanly without firing macOS actions.
    func beginShortcutRecording(_ handler: @escaping (UInt16, CGEventFlags, String?) -> Void) -> Bool {
        guard let tap = eventTap, CFMachPortIsValid(tap) else {
            return false
        }
        stateLock.lock()
        shortcutRecordingHandler = handler
        swallowedRecordingKeyCode = nil
        stateLock.unlock()
        return true
    }

    func endShortcutRecording() {
        stateLock.lock()
        shortcutRecordingHandler = nil
        stateLock.unlock()
    }

    /// Always safe to call from any thread to ensure the macOS cursor is never stuck detached.
    func releaseCursorLock() {
        stateLock.lock()
        let wasLocked = isCursorLocked
        isCursorLocked = false
        isEdgeSlideSuppressingPointer = false
        isDrawGestureSuppressingPointer = false
        edgeAnchorCursorPoint = nil
        stateLock.unlock()

        if wasLocked {
            CGAssociateMouseAndMouseCursorPosition(1)
        }
    }

    private func updateCursorLock(shouldLock: Bool, anchorPoint: CGPoint?) {
        stateLock.lock()
        let wasLocked = isCursorLocked
        isCursorLocked = shouldLock
        stateLock.unlock()

        if shouldLock {
            if !wasLocked {
                CGAssociateMouseAndMouseCursorPosition(0)
            }
            if let anchorPoint {
                CGWarpMouseCursorPosition(anchorPoint)
            }
        } else if wasLocked {
            CGAssociateMouseAndMouseCursorPosition(1)
        }
    }

    // MARK: - Multitouch Callback

    private static let multitouchCallback: MTFrameCallbackFunction = { _, data, nFingers, _, _ in
        InputController.shared.handleMultitouchFrame(data: data, count: Int(nFingers))
    }

    private func handleMultitouchFrame(data: UnsafePointer<MTTouch>?, count: Int) {
        let config = PliwClickConfig.shared.snapshot
        guard config.isEnabled else {
            stateLock.lock()
            isTargetFingersDown = false
            isEdgeSlideSuppressingPointer = false
            isDrawGestureSuppressingPointer = false
            previousTouchCount = 0
            edgeAnchorCursorPoint = nil
            edgeRecognizer.reset()
            drawRecognizer.reset()
            stateLock.unlock()
            cancelPendingDoubleClick()
            updateCursorLock(shouldLock: false, anchorPoint: nil)
            DispatchQueue.main.async { [weak self] in
                self?.drawOverlayController?.hide()
            }
            return
        }

        if let bundleID = AppInspector.frontmostBundleID(),
           config.ignoredAppBundles.contains(bundleID) {
            stateLock.lock()
            isTargetFingersDown = false
            isEdgeSlideSuppressingPointer = false
            isDrawGestureSuppressingPointer = false
            previousTouchCount = 0
            edgeAnchorCursorPoint = nil
            edgeRecognizer.reset()
            drawRecognizer.reset()
            stateLock.unlock()
            cancelPendingDoubleClick()
            updateCursorLock(shouldLock: false, anchorPoint: nil)
            DispatchQueue.main.async { [weak self] in
                self?.drawOverlayController?.hide()
            }
            return
        }

        var points: [NormalizedTouchPoint] = []
        var edgePoints: [NormalizedTouchPoint] = []
        if let data, count > 0 {
            points.reserveCapacity(count)
            edgePoints.reserveCapacity(count)
            for touch in UnsafeBufferPointer(start: data, count: count) {
                let point = NormalizedTouchPoint(
                    x: touch.normalizedVector.position.x,
                    y: touch.normalizedVector.position.y,
                    majorAxis: touch.majorAxis,
                    minorAxis: touch.minorAxis,
                    totalSize: touch.total
                )
                points.append(point)
                if touch.stage == .makeTouch || touch.stage == .touching {
                    edgePoints.append(point)
                }
            }
        }

        let now = ProcessInfo.processInfo.systemUptime
        let liveFlags = CGEventSource.flagsState(.combinedSessionState).rawValue
        let lang = PliwClickConfig.shared.language
        // Capture the cursor location at the exact moment fingers first land on the trackpad
        var capturedAnchor: CGPoint?
        stateLock.lock()
        let prevCount = previousTouchCount
        previousTouchCount = edgePoints.count
        if prevCount == 0 && edgePoints.count > 0 {
            edgeAnchorCursorPoint = CGEvent(source: nil)?.location
        } else if edgePoints.count == 0 {
            edgeAnchorCursorPoint = nil
        }
        capturedAnchor = edgeAnchorCursorPoint
        let lastKeyDown = lastKeyDownTimestamp
        let flagsToCheck = currentModifierFlagsRaw != 0 ? currentModifierFlagsRaw : liveFlags
        let heldKeys = pressedKeyCodes
        let drawModifierHeld = config.isDrawTriggerHeld(cgFlagsRaw: flagsToCheck, pressedKeyCodes: heldKeys)
        let wasDrawing = isDrawGestureSuppressingPointer

        let drawResult = drawRecognizer.processFrame(
            touches: edgePoints,
            isModifierHeld: drawModifierHeld,
            timestamp: now,
            config: config
        )

        if drawResult.isDrawingActive || drawResult.shouldSuppressPointer {
            isDrawGestureSuppressingPointer = true
            isEdgeSlideSuppressingPointer = false
            isTargetFingersDown = false
            edgeRecognizer.reset()
            stateLock.unlock()

            updateCursorLock(shouldLock: true, anchorPoint: capturedAnchor)
            let livePts = drawResult.livePoints
            let preview = drawResult.previewMatch
            let activeFingers = drawResult.fingerCount
            DispatchQueue.main.async { [weak self] in
                self?.drawOverlayController?.updateDrawing(
                    points: livePts,
                    fingerCount: activeFingers,
                    previewMatch: preview,
                    lang: lang
                )
            }
            return
        }

        if let triggered = drawResult.triggeredMatch {
            isDrawGestureSuppressingPointer = false
            isEdgeSlideSuppressingPointer = false
            isTargetFingersDown = false
            edgeRecognizer.reset()
            stateLock.unlock()

            updateCursorLock(shouldLock: false, anchorPoint: nil)
            DispatchQueue.main.async { [weak self] in
                self?.drawOverlayController?.showResult(match: triggered, lang: lang)
                DrawGestureExecutor.shared.execute(triggered.binding)
            }
            return
        }

        if drawResult.didFinishWithoutMatch {
            isDrawGestureSuppressingPointer = false
            stateLock.unlock()

            updateCursorLock(shouldLock: false, anchorPoint: nil)
            DispatchQueue.main.async { [weak self] in
                self?.drawOverlayController?.showNoMatch(lang: lang)
            }
            return
        }

        isDrawGestureSuppressingPointer = false
        if wasDrawing {
            DispatchQueue.main.async { [weak self] in
                self?.drawOverlayController?.hide()
            }
        }

        let edgeResult = edgeRecognizer.processFrame(
            touches: edgePoints,
            timestamp: now,
            config: config,
            lastKeyDownTimestamp: lastKeyDown
        )
        isEdgeSlideSuppressingPointer = edgeResult.shouldSuppressPointer
        let result = tapRecognizer.processFrame(touches: points, timestamp: now, config: config)
        isTargetFingersDown = result.isTargetFingerCountActive
        stateLock.unlock()

        updateCursorLock(shouldLock: edgeResult.shouldSuppressPointer, anchorPoint: capturedAnchor)

        if !edgeResult.steps.isEmpty {
            let steps = edgeResult.steps
            DispatchQueue.main.async {
                for step in steps {
                    EdgeActionExecutor.shared.execute(step)
                }
            }
        }

        if result.shouldTriggerTapMiddleClick && !edgeResult.isEdgeSlideActive {
            let location = CGEvent(source: nil)?.location ?? .zero
            handleMultiFingerClickCompletion(at: location, timestamp: now, config: config)
        }
    }

    private func cancelPendingDoubleClick() {
        stateLock.lock()
        doubleClickTracker.cancelPending()
        deferredPhysicalClickActive = false
        suppressingDoubleClickUp = false
        let workItem = pendingSingleClickWorkItem
        pendingSingleClickWorkItem = nil
        stateLock.unlock()
        workItem?.cancel()
    }

    private func handleMultiFingerClickCompletion(at location: CGPoint, timestamp: TimeInterval, config: ConfigSnapshot) {
        if autoscrollEngine?.isActive == true {
            cancelPendingDoubleClick()
            DispatchQueue.main.async { [weak self] in
                self?.autoscrollEngine?.forceStop()
            }
            return
        }

        stateLock.lock()
        let outcome = doubleClickTracker.registerClick(at: timestamp, config: config)
        let oldWorkItem = pendingSingleClickWorkItem
        if case .deferSingleMiddleClick = outcome {
            // Replaced with new work item below
        } else {
            pendingSingleClickWorkItem = nil
        }
        stateLock.unlock()

        oldWorkItem?.cancel()

        switch outcome {
        case .emitSingleMiddleClickImmediately:
            DispatchQueue.main.async { [weak self] in
                self?.executeMiddleClick(at: location, config: config)
            }

        case .deferSingleMiddleClick(let scheduledAt):
            let workItem = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.stateLock.lock()
                let shouldEmit = self.doubleClickTracker.consumePendingIfMatching(scheduledAt: scheduledAt)
                if shouldEmit {
                    self.pendingSingleClickWorkItem = nil
                }
                self.stateLock.unlock()
                if shouldEmit {
                    self.executeMiddleClick(at: location, config: config)
                }
            }
            stateLock.lock()
            pendingSingleClickWorkItem = workItem
            stateLock.unlock()
            DispatchQueue.main.asyncAfter(deadline: .now() + config.doubleClickIntervalSec, execute: workItem)

        case .triggerDoubleClickShortcut:
            if let action = config.effectiveDoubleClickAction {
                DispatchQueue.main.async {
                    DrawGestureExecutor.shared.execute(action)
                }
            }
        }
    }

    private func executeMiddleClick(at location: CGPoint, config: ConfigSnapshot) {
        let frontmost = AppInspector.frontmostBundleID()
        let autoscrollAllowed = config.autoscrollEnabled
            && !(frontmost.map { config.autoscrollIgnoredBundles.contains($0) } ?? false)

        if autoscrollAllowed, let engine = autoscrollEngine {
            // If already scrolling, tap cancels it
            if engine.isActive {
                engine.forceStop()
                return
            }
            // In Smart mode, tapping on scrollable empty browser area toggles Autoscroll!
            let swallowedDown = engine.handleMiddleDown(at: location, bundleID: frontmost, config: config)
            if swallowedDown {
                _ = engine.handleMiddleUp(at: location, config: config)
                return
            }
        }

        AutoscrollEngine.postSyntheticMiddleClick(at: location)
    }

    private static func postSyntheticMiddleDown(at location: CGPoint) {
        let source = CGEventSource(stateID: .hidSystemState)
        guard let down = CGEvent(
            mouseEventSource: source,
            mouseType: .otherMouseDown,
            mouseCursorPosition: location,
            mouseButton: .center
        ) else {
            return
        }
        down.setIntegerValueField(.mouseEventButtonNumber, value: kCenterButton)
        down.setIntegerValueField(.eventSourceUserData, value: kPliwSyntheticEventTag)
        down.post(tap: .cghidEventTap)
    }

    private func registerMultitouchDevices() {
        stopMultitouchDevices()
        currentDevices = MTDevice.createList()
        for device in currentDevices {
            device.registerAndStart(Self.multitouchCallback)
        }
    }

    private func stopMultitouchDevices() {
        for device in currentDevices {
            device.unregisterAndStop(Self.multitouchCallback)
        }
        currentDevices.removeAll()
    }

    // MARK: - CGEventTap

    @discardableResult
    private func startEventTap() -> Bool {
        if let tap = eventTap, CFMachPortIsValid(tap), runLoopSource != nil {
            CGEvent.tapEnable(tap: tap, enable: true)
            return true
        }
        stopEventTap()

        let mask: CGEventMask = [
            CGEventType.leftMouseDown,
            .leftMouseDragged,
            .leftMouseUp,
            .rightMouseDown,
            .rightMouseDragged,
            .rightMouseUp,
            .otherMouseDown,
            .otherMouseDragged,
            .otherMouseUp,
            .mouseMoved,
            .scrollWheel,
            .keyDown,
            .keyUp,
            .flagsChanged
        ].reduce(0) { $0 | (1 << $1.rawValue) }

        let callback: CGEventTapCallBack = { _, type, event, _ in
            InputController.shared.handleCGEvent(type: type, event: event)
        }

        guard let tap = CGEvent.tapCreate(
            tap: .cghidEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: nil
        ) else {
            logger.error("Failed to create CGEventTap (Accessibility permission required)")
            return false
        }

        guard let src = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) else {
            CFMachPortInvalidate(tap)
            return false
        }

        CFRunLoopAddSource(CFRunLoopGetMain(), src, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        eventTap = tap
        runLoopSource = src
        logger.info("CGEventTap started successfully")
        return true
    }

    private func stopEventTap() {
        releaseCursorLock()
        stateLock.lock()
        shortcutRecordingHandler = nil
        swallowedRecordingKeyCode = nil
        stateLock.unlock()
        guard let tap = eventTap else { return }
        if CFMachPortIsValid(tap) {
            CGEvent.tapEnable(tap: tap, enable: false)
            if let src = runLoopSource {
                CFRunLoopRemoveSource(CFRunLoopGetMain(), src, .commonModes)
            }
            CFMachPortInvalidate(tap)
        }
        eventTap = nil
        runLoopSource = nil
    }

    private func handleCGEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        // Re-enable automatically if macOS disables the tap due to timeout
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        // Never intercept our own synthetic events
        if event.getIntegerValueField(.eventSourceUserData) == kPliwSyntheticEventTag {
            return Unmanaged.passUnretained(event)
        }

        // Intercept key events at HID level while recording a shortcut so macOS system hotkeys
        // (Screenshot, Spotlight, etc.) never trigger system actions during recording.
        if type == .keyDown || type == .keyUp {
            let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            stateLock.lock()
            let recorder = shortcutRecordingHandler
            if type == .keyDown, recorder != nil {
                swallowedRecordingKeyCode = keyCode
                stateLock.unlock()

                let relevantFlags = event.flags.intersection([.maskControl, .maskAlternate, .maskShift, .maskCommand])
                let chars = NSEvent(cgEvent: event)?.charactersIgnoringModifiers
                DispatchQueue.main.async {
                    recorder?(keyCode, relevantFlags, chars)
                }
                return nil
            } else if type == .keyUp, let swallowed = swallowedRecordingKeyCode, swallowed == keyCode {
                swallowedRecordingKeyCode = nil
                stateLock.unlock()
                return nil
            }
            stateLock.unlock()
        }

        let config = PliwClickConfig.shared.snapshot
        guard config.isEnabled else {
            return Unmanaged.passUnretained(event)
        }

        let frontmost = AppInspector.frontmostBundleID()
        if let frontmost, config.ignoredAppBundles.contains(frontmost) {
            return Unmanaged.passUnretained(event)
        }

        let autoscrollAllowed = config.autoscrollEnabled
            && !(frontmost.map { config.autoscrollIgnoredBundles.contains($0) } ?? false)

        // Track live modifier flags for modifier-held Draw Gestures
        if type == .flagsChanged {
            stateLock.lock()
            currentModifierFlagsRaw = event.flags.rawValue
            stateLock.unlock()
            return Unmanaged.passUnretained(event)
        }

        // Track key releases for custom key-hold Draw Gesture triggers
        if type == .keyUp {
            let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            stateLock.lock()
            pressedKeyCodes.remove(keyCode)
            stateLock.unlock()
            return Unmanaged.passUnretained(event)
        }

        // Escape cancels active Toggle Autoscroll or active Draw Gesture;
        // other keyDown events cancel pending draw candidates unless it is the custom trigger's own key.
        if type == .keyDown {
            let now = ProcessInfo.processInfo.systemUptime
            let rawKeyCode = event.getIntegerValueField(.keyboardEventKeycode)
            let keyCode = UInt16(rawKeyCode)
            let isEscape = rawKeyCode == Self.kEscapeKeyCode
            let isCustomTriggerKey = config.drawTriggerCustomShortcut?.keyCode == keyCode
            stateLock.lock()
            lastKeyDownTimestamp = now
            pressedKeyCodes.insert(keyCode)
            let wasDrawing = isDrawGestureSuppressingPointer
            if isEscape && wasDrawing {
                drawRecognizer.cancel()
                isDrawGestureSuppressingPointer = false
            } else if !wasDrawing && !isCustomTriggerKey {
                drawRecognizer.cancel()
            }
            stateLock.unlock()

            if isEscape && wasDrawing {
                releaseCursorLock()
                DispatchQueue.main.async { [weak self] in
                    self?.drawOverlayController?.hide()
                }
                return nil
            }

            if isEscape,
               autoscrollEngine.handleCancelTrigger() {
                return nil
            }
            return Unmanaged.passUnretained(event)
        }

        // Suppress cursor movement and 2-finger scroll while an edge slider or draw gesture is active
        if type == .mouseMoved || type == .scrollWheel {
            stateLock.lock()
            let suppress = isEdgeSlideSuppressingPointer || isDrawGestureSuppressingPointer
            let anchor = edgeAnchorCursorPoint
            stateLock.unlock()
            if suppress {
                if type == .mouseMoved, let anchor {
                    CGWarpMouseCursorPosition(anchor)
                }
                return nil
            }
        }

        // Track cursor position for active or pending Autoscroll
        if type == .mouseMoved || type == .leftMouseDragged || type == .rightMouseDragged || type == .otherMouseDragged {
            autoscrollEngine.handleCursorMove(to: event.location, config: config)
        }

        // 1. Trackpad Multi-Finger Click & Middle-Drag conversion
        if type == .leftMouseDown || type == .rightMouseDown {
            let now = ProcessInfo.processInfo.systemUptime
            let doubleClickFeatureActive = config.doubleClickShortcutEnabled
                && config.effectiveDoubleClickAction != nil
                && !(autoscrollEngine?.isActive ?? false)
            var isSecondClickInWindow = false
            var shouldDeferPhysicalClick = false

            stateLock.lock()
            drawRecognizer.cancel()
            let fingersReady = isTargetFingersDown
            if fingersReady {
                isTargetFingersDown = false
                tapRecognizer.recordNaturalMiddleClick(at: now)
                if doubleClickFeatureActive {
                    if doubleClickTracker.isWithinDoubleClickWindow(at: now, config: config) {
                        isSecondClickInWindow = true
                        suppressingDoubleClickUp = true
                        deferredPhysicalClickActive = false
                        convertedDragActive = false
                    } else {
                        shouldDeferPhysicalClick = true
                        deferredPhysicalClickActive = true
                        deferredPhysicalClickDownLocation = event.location
                        convertedDragActive = false
                    }
                } else {
                    convertedDragActive = true
                }
            }
            stateLock.unlock()

            if fingersReady {
                if isSecondClickInWindow {
                    handleMultiFingerClickCompletion(at: event.location, timestamp: now, config: config)
                    return nil
                }
                if shouldDeferPhysicalClick {
                    return nil
                }
                if autoscrollAllowed && autoscrollEngine.handleMiddleDown(at: event.location, bundleID: frontmost, config: config) {
                    return nil
                }
                event.type = .otherMouseDown
                event.setIntegerValueField(.mouseEventButtonNumber, value: Self.kCenterButton)
                return Unmanaged.passUnretained(event)
            } else {
                cancelPendingDoubleClick()
                // Normal left/right click cancels active toggle autoscroll
                if autoscrollEngine.handleCancelTrigger() {
                    return nil
                }
                return Unmanaged.passUnretained(event)
            }
        }

        if type == .leftMouseDragged || type == .rightMouseDragged {
            stateLock.lock()
            let isSuppressed = suppressingDoubleClickUp
            let isDeferred = deferredPhysicalClickActive
            let downLocation = deferredPhysicalClickDownLocation
            var promotedToDrag = false
            if isDeferred {
                let dx = event.location.x - downLocation.x
                let dy = event.location.y - downLocation.y
                if hypot(dx, dy) > 6.0 {
                    deferredPhysicalClickActive = false
                    convertedDragActive = true
                    promotedToDrag = true
                }
            }
            let isConverted = convertedDragActive
            stateLock.unlock()

            if isSuppressed {
                return nil
            }
            if isDeferred && !promotedToDrag {
                return nil
            }
            if promotedToDrag {
                if autoscrollAllowed && autoscrollEngine.handleMiddleDown(at: downLocation, bundleID: frontmost, config: config) {
                    return nil
                }
                Self.postSyntheticMiddleDown(at: downLocation)
            }

            if isConverted {
                if autoscrollEngine.isActive {
                    return nil
                }
                // Proper Middle-Drag support!
                event.type = .otherMouseDragged
                event.setIntegerValueField(.mouseEventButtonNumber, value: Self.kCenterButton)
                return Unmanaged.passUnretained(event)
            }
            return Unmanaged.passUnretained(event)
        }

        if type == .leftMouseUp || type == .rightMouseUp {
            stateLock.lock()
            let isSuppressed = suppressingDoubleClickUp
            if isSuppressed {
                suppressingDoubleClickUp = false
            }
            let isDeferred = deferredPhysicalClickActive
            if isDeferred {
                deferredPhysicalClickActive = false
            }
            let isConverted = convertedDragActive
            if isConverted {
                convertedDragActive = false
            }
            stateLock.unlock()

            if isSuppressed {
                return nil
            }
            if isDeferred {
                handleMultiFingerClickCompletion(
                    at: event.location,
                    timestamp: ProcessInfo.processInfo.systemUptime,
                    config: config
                )
                return nil
            }

            if isConverted {
                if autoscrollAllowed && autoscrollEngine.handleMiddleUp(at: event.location, config: config) {
                    return nil
                }
                event.type = .otherMouseUp
                event.setIntegerValueField(.mouseEventButtonNumber, value: Self.kCenterButton)
                return Unmanaged.passUnretained(event)
            }
            return Unmanaged.passUnretained(event)
        }

        // 2. Physical Mouse Middle Button -> Universal Autoscroll
        if config.autoscrollForPhysicalMouse && autoscrollAllowed {
            let button = event.getIntegerValueField(.mouseEventButtonNumber)
            if button == Self.kCenterButton {
                switch type {
                case .otherMouseDown:
                    if autoscrollEngine.handleMiddleDown(at: event.location, bundleID: frontmost, config: config) {
                        return nil
                    }
                case .otherMouseDragged:
                    if autoscrollEngine.isActive {
                        return nil
                    }
                case .otherMouseUp:
                    if autoscrollEngine.handleMiddleUp(at: event.location, config: config) {
                        return nil
                    }
                default:
                    break
                }
            }
        }

        return Unmanaged.passUnretained(event)
    }

    // MARK: - System Lifecycle Resilience

    private func observeSystemEvents() {
        guard !hasObservedSystemEvents else { return }
        hasObservedSystemEvents = true
        let wsnc = NSWorkspace.shared.notificationCenter

        wsnc.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.scheduleRestart(delay: 6.0, reason: "System woke from sleep")
        }

        wsnc.addObserver(
            forName: NSWorkspace.sessionDidResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            self.isUserSessionActive = false
            self.restartTimer?.invalidate()
            self.stateLock.lock()
            self.pressedKeyCodes.removeAll()
            self.currentModifierFlagsRaw = 0
            self.stateLock.unlock()
            self.releaseCursorLock()
            self.cancelPendingDoubleClick()
            self.drawRecognizer.reset()
            Task { @MainActor [weak self] in
                self?.drawOverlayController?.hide()
            }
            self.autoscrollEngine?.forceStop()
            self.stopMultitouchDevices()
            self.stopEventTap()
        }

        wsnc.addObserver(
            forName: NSWorkspace.sessionDidBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            self.isUserSessionActive = true
            Task { @MainActor in
                self.restartListeners()
            }
        }

        wsnc.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            // Cancel toggle autoscroll cleanly when switching apps
            self?.cancelPendingDoubleClick()
            self?.autoscrollEngine?.forceStop()
        }

        CGDisplayRegisterReconfigurationCallback({ _, flags, _ in
            if flags.contains(.setModeFlag) || flags.contains(.addFlag) || flags.contains(.removeFlag) {
                InputController.shared.scheduleRestart(delay: 2.0, reason: "Display reconfigured")
            }
        }, nil)
    }
}
