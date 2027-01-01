import AppKit
import Foundation
import PliwClickCore

/// Executes actions triggered by Draw Gestures (opening apps, quick actions, or custom shortcuts).
@MainActor
final class DrawGestureExecutor {
    static let shared = DrawGestureExecutor()

    private init() {}

    func execute(_ binding: DrawGestureBinding) {
        execute(binding.action)
    }

    func execute(_ action: DrawGestureAction) {
        switch action {
        case .openApp(let bundleIdentifier, let appPath, let appName):
            openApplication(bundleIdentifier: bundleIdentifier, appPath: appPath, appName: appName)

        case .quickAction(let quick):
            if quick == .togglePliwShelf {
                triggerPliwShelfToggle()
            } else {
                EdgeActionExecutor.shared.postKeyboardShortcut(
                    keyCode: quick.keyCode,
                    modifiers: quick.modifiers
                )
            }

        case .customShortcut(let shortcut):
            EdgeActionExecutor.shared.postKeyboardShortcut(
                keyCode: shortcut.keyCode,
                modifiers: shortcut.modifiers
            )

        case .insertText(let text):
            insertText(text)
        }
    }

    private func triggerPliwShelfToggle() {
        let name = Notification.Name("com.local.pliw-shelf.togglePanel")
        NotificationCenter.default.post(name: name, object: nil)
        DistributedNotificationCenter.default().postNotificationName(
            name,
            object: nil,
            userInfo: nil,
            deliverImmediately: true
        )
    }

    private func insertText(_ text: String) {
        guard !text.isEmpty else { return }
        let pasteboard = NSPasteboard.general
        let previousString = pasteboard.string(forType: .string)

        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        let injectedChangeCount = pasteboard.changeCount

        // Paste using Command+V (supports Thai, English, emoji, and multi-line text reliably)
        EdgeActionExecutor.shared.postKeyboardShortcut(
            keyCode: DrawQuickAction.paste.keyCode,
            modifiers: DrawQuickAction.paste.modifiers
        )

        // Restore previous plain-text clipboard after target app finishes pasting
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            guard pasteboard.changeCount == injectedChangeCount else { return }
            pasteboard.clearContents()
            if let previousString {
                pasteboard.setString(previousString, forType: .string)
            }
        }
    }

    private func openApplication(bundleIdentifier: String, appPath: String?, appName: String) {
        let targetURL = resolveApplicationURL(bundleIdentifier: bundleIdentifier, appPath: appPath)

        // 1. If already running, unhide and force-activate immediately (works reliably on macOS 13-15+)
        let resolvedBundleID = targetURL.flatMap { Bundle(url: $0)?.bundleIdentifier } ?? bundleIdentifier
        if let runningApp = findRunningApp(bundleIdentifier: resolvedBundleID, appName: appName) {
            forceActivate(runningApp)
        }

        // 2. Also ask NSWorkspace to open/reopen the app so hidden/windowless apps (e.g. Finder, Safari, Terminal)
        // actually bring a window to the front, or launch cleanly if not running yet.
        guard let url = targetURL else {
            logger.error("DrawGesture: Could not locate app '\(appName)' (\(bundleIdentifier))")
            return
        }

        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        configuration.addsToRecentItems = false
        configuration.createsNewApplicationInstance = false

        NSWorkspace.shared.openApplication(at: url, configuration: configuration) { [weak self] app, error in
            Task { @MainActor [weak self] in
                if let error {
                    logger.error("DrawGesture: Failed to open \(appName): \(error.localizedDescription)")
                    self?.fallbackOpenWithCLI(appPath: url.path)
                    return
                }
                guard let app else {
                    self?.fallbackOpenWithCLI(appPath: url.path)
                    return
                }
                let activated = self?.forceActivate(app) ?? false
                if !activated {
                    self?.fallbackOpenWithCLI(appPath: url.path)
                }
            }
        }
    }

    private func resolveApplicationURL(bundleIdentifier: String, appPath: String?) -> URL? {
        if let appPath, FileManager.default.fileExists(atPath: appPath) {
            return URL(fileURLWithPath: appPath)
        }
        if !bundleIdentifier.isEmpty,
           let resolved = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) {
            return resolved
        }
        return nil
    }

    private func findRunningApp(bundleIdentifier: String, appName: String) -> NSRunningApplication? {
        let lowerID = bundleIdentifier.lowercased()
        let lowerName = appName.lowercased()
        return NSWorkspace.shared.runningApplications.first { app in
            if !lowerID.isEmpty, app.bundleIdentifier?.lowercased() == lowerID {
                return true
            }
            if !lowerName.isEmpty, app.localizedName?.lowercased() == lowerName {
                return true
            }
            return false
        }
    }

    @discardableResult
    private func forceActivate(_ app: NSRunningApplication) -> Bool {
        if app.isHidden {
            app.unhide()
        }
        if #available(macOS 14.0, *) {
            NSApp.yieldActivation(to: app)
        }
        return app.activate(options: [.activateAllWindows, .activateIgnoringOtherApps])
    }

    private func fallbackOpenWithCLI(appPath: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = ["-a", appPath]
        do {
            try process.run()
        } catch {
            logger.error("DrawGesture: Fallback open failed for \(appPath): \(error.localizedDescription)")
        }
    }
}
