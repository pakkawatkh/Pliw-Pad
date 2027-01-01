import AppKit
import SwiftUI
import PliwClickCore

@MainActor
public final class PliwPadRuntime: NSObject, NSWindowDelegate {
    public private(set) var isRunning = false
    private let config = PliwClickConfig.shared
    private var accessibilityMonitor: AccessibilityMonitor?
    private var overlayController: AutoscrollOverlayController?
    private var drawOverlayController: DrawGestureOverlayController?
    private var settingsWindow: NSWindow?

    public override init() {
        super.init()
    }

    public func start() {
        guard !isRunning else { return }
        isRunning = true

        let monitor = AccessibilityMonitor()
        let overlay = AutoscrollOverlayController()
        let drawOverlay = DrawGestureOverlayController()
        self.accessibilityMonitor = monitor
        self.overlayController = overlay
        self.drawOverlayController = drawOverlay

        InputController.shared.configure(overlay: overlay, drawOverlay: drawOverlay)
        InputController.shared.start(accessibilityMonitor: monitor)
        monitor.start()
    }

    public func stop() {
        guard isRunning else { return }
        isRunning = false

        InputController.shared.stop()
        accessibilityMonitor?.stop()
        accessibilityMonitor = nil
        overlayController = nil
        drawOverlayController = nil

        settingsWindow?.close()
        settingsWindow = nil
    }

    public func setLanguageCode(_ code: String) {
        config.language = (code == "th") ? .th : .en
    }

    public func openSettings() {
        let lang = config.language
        if let window = settingsWindow {
            window.title = L10n.t("การตั้งค่า Pliw Pad", "Pliw Pad Settings", lang: lang)
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let monitor = accessibilityMonitor ?? AccessibilityMonitor()
        let rootView = SettingsView(
            config: config,
            accessibilityMonitor: monitor,
            updater: UpdateChecker.shared
        )
        let hosting = NSHostingController(rootView: rootView)
        let window = NSWindow(contentViewController: hosting)
        window.title = L10n.t("การตั้งค่า Pliw Pad", "Pliw Pad Settings", lang: lang)
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.center()
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.settingsWindow = window
    }

    public func windowWillClose(_ notification: Notification) {
        if (notification.object as? NSWindow) === settingsWindow {
            settingsWindow?.contentViewController = nil
            settingsWindow = nil
        }
    }
}
