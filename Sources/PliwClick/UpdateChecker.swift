import AppKit
import Foundation
import SwiftUI
import PliwClickCore

struct ReleaseMetadata: Decodable {
    let latestVersion: String
    let releaseDate: String?
    let downloadUrl: String
    let zipUrl: String?
    let pageUrl: String?
    let releaseNotes: String?
    let publishedAt: String?
}

// MARK: - macOS Liquid Glass Update Toast

private enum UpdateToastState {
    case upToDate(version: String)
    case updateAvailable(meta: ReleaseMetadata, currentVersion: String)
    case downloading(version: String)
    case error(message: String)
}

@MainActor
private final class UpdateToastModel: ObservableObject {
    @Published var state: UpdateToastState = .upToDate(version: "1.0.0")
    @Published var language: AppLanguage = PliwClickConfig.shared.language
    var onUpdate: (() -> Void)?
    var onDismiss: (() -> Void)?
}

private struct ToastGlassBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        view.wantsLayer = true
        view.layer?.cornerRadius = 16
        view.layer?.masksToBounds = true
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.state = .active
    }
}

private struct UpdateToastView: View {
    @ObservedObject var model: UpdateToastModel
    @Environment(\.colorScheme) private var colorScheme

    private var lang: AppLanguage { model.language }

    var body: some View {
        HStack(spacing: 12) {
            // App icon badge
            if let icon = NSApp.applicationIconImage {
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 34, height: 34)
            }

            // Content
            VStack(alignment: .leading, spacing: 2) {
                switch model.state {
                case let .upToDate(version):
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.green)
                            .font(.system(size: 12, weight: .semibold))
                        Text(L10n.t("เป็นเวอร์ชันล่าสุดแล้ว", "Up to Date", lang: lang))
                            .font(.system(size: 13, weight: .semibold))
                    }
                    Text("Pliw Pad v\(version)")
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary)

                case let .updateAvailable(meta, currentVersion):
                    Text(L10n.t("มีอัปเดตใหม่ v\(meta.latestVersion)", "Update Available · v\(meta.latestVersion)", lang: lang))
                        .font(.system(size: 13, weight: .semibold))
                    Text(L10n.t("ปัจจุบัน v\(currentVersion)", "Current v\(currentVersion)", lang: lang))
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary)

                case let .downloading(version):
                    HStack(spacing: 6) {
                        ProgressView()
                            .controlSize(.small)
                        Text(L10n.t("กำลังอัปเดตเป็น v\(version)…", "Updating to v\(version)…", lang: lang))
                            .font(.system(size: 13, weight: .semibold))
                    }
                    Text(L10n.t("แอปจะเปิดใหม่ให้อัตโนมัติ", "The app will relaunch automatically", lang: lang))
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary)

                case let .error(message):
                    HStack(spacing: 5) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(.orange)
                            .font(.system(size: 12, weight: .semibold))
                        Text(L10n.t("ตรวจหาอัปเดตไม่สำเร็จ", "Update Check Failed", lang: lang))
                            .font(.system(size: 13, weight: .semibold))
                    }
                    Text(message)
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 4)

            // Action buttons (only shown when update is available)
            if case .updateAvailable = model.state {
                Button(L10n.t("อัปเดต", "Update", lang: lang)) {
                    model.onUpdate?()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)

                Button {
                    model.onDismiss?()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.secondary)
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .frame(width: 320, height: 64, alignment: .leading)
        .background(
            ZStack {
                ToastGlassBackground()
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(colorScheme == .dark ? Color.black.opacity(0.18) : Color.white.opacity(0.28))
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(colorScheme == .dark ? 0.38 : 0.85),
                                Color.white.opacity(colorScheme == .dark ? 0.10 : 0.25)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.9
                    )
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.black.opacity(colorScheme == .dark ? 0.40 : 0.12), lineWidth: 0.5)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

@MainActor
private final class UpdateToastController {
    private let model = UpdateToastModel()
    private var panel: NSPanel?
    private var dismissWorkItem: DispatchWorkItem?
    private var isShowing = false

    func show(
        state: UpdateToastState,
        autoHideAfter delay: TimeInterval?,
        onUpdate: (() -> Void)? = nil
    ) {
        dismissWorkItem?.cancel()
        dismissWorkItem = nil

        model.language = PliwClickConfig.shared.language
        model.state = state
        model.onUpdate = onUpdate
        model.onDismiss = { [weak self] in
            self?.hide()
        }

        let panel = ensurePanel()
        let targetOrigin = topRightOrigin(for: panel)
        let wasShowing = isShowing && panel.isVisible && panel.alphaValue > 0.05
        isShowing = true

        if !wasShowing {
            panel.alphaValue = 0
            panel.setFrameOrigin(NSPoint(x: targetOrigin.x, y: targetOrigin.y + 10))
            panel.orderFrontRegardless()
            panel.invalidateShadow()

            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.22
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().alphaValue = 1
                panel.animator().setFrameOrigin(targetOrigin)
            }
        } else {
            panel.setFrameOrigin(targetOrigin)
            panel.alphaValue = 1
            panel.orderFrontRegardless()
            panel.invalidateShadow()
        }

        if let delay {
            let item = DispatchWorkItem { [weak self] in
                self?.hide()
            }
            dismissWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
        }
    }

    func hide() {
        dismissWorkItem?.cancel()
        dismissWorkItem = nil
        isShowing = false

        guard let panel else { return }
        let currentOrigin = panel.frame.origin
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.20
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
            panel.animator().setFrameOrigin(NSPoint(x: currentOrigin.x, y: currentOrigin.y + 8))
        }, completionHandler: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, !self.isShowing else { return }
                self.panel?.orderOut(nil)
            }
        })
    }

    private func topRightOrigin(for panel: NSPanel) -> NSPoint {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return .zero }
        let visible = screen.visibleFrame
        let size = panel.frame.size
        let x = visible.maxX - size.width - 14
        let y = visible.maxY - size.height - 12
        return NSPoint(x: x, y: y)
    }

    private func ensurePanel() -> NSPanel {
        if let existing = panel { return existing }

        let width: CGFloat = 320
        let height: CGFloat = 64
        let p = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: width, height: height),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]

        let hosting = NSHostingView(rootView: UpdateToastView(model: model))
        hosting.frame = NSRect(x: 0, y: 0, width: width, height: height)
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        hosting.layer?.cornerRadius = 16
        hosting.layer?.masksToBounds = true
        p.contentView = hosting

        self.panel = p
        return p
    }
}

// MARK: - UpdateChecker

@MainActor
final class UpdateChecker: ObservableObject {
    static let shared = UpdateChecker()

    @Published var isChecking = false
    @Published var statusMessage: String = ""
    @Published var availableRelease: ReleaseMetadata?

    static let versionURL = URL(string: "https://pakkawatkh.github.io/public/pliw-pad/version.json")!

    private let toast = UpdateToastController()

    var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
    }

    private var lang: AppLanguage { PliwClickConfig.shared.language }

    func checkForUpdates(silent: Bool = false) {
        guard !isChecking else { return }
        isChecking = true
        if !silent {
            statusMessage = L10n.t("กำลังตรวจสอบอัปเดต…", "Checking for updates…", lang: lang)
        }

        Task {
            defer { isChecking = false }
            do {
                var request = URLRequest(url: Self.versionURL)
                request.cachePolicy = .reloadIgnoringLocalCacheData
                request.timeoutInterval = 10

                let (data, response) = try await URLSession.shared.data(for: request)
                guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                    let msg = L10n.t("ไม่สามารถเชื่อมต่อเซิร์ฟเวอร์ได้", "Unable to reach update server", lang: lang)
                    if !silent {
                        statusMessage = msg
                        toast.show(state: .error(message: msg), autoHideAfter: 3.0)
                    }
                    return
                }

                let meta = try JSONDecoder().decode(ReleaseMetadata.self, from: data)
                if VersionComparator.isNewer(meta.latestVersion, than: currentVersion) {
                    availableRelease = meta
                    statusMessage = L10n.t(
                        "มีเวอร์ชันใหม่ v\(meta.latestVersion)",
                        "Update available (v\(meta.latestVersion))",
                        lang: lang
                    )
                    toast.show(
                        state: .updateAvailable(meta: meta, currentVersion: currentVersion),
                        autoHideAfter: 12.0,
                        onUpdate: {
                            self.performUpdate(meta)
                        }
                    )
                } else {
                    availableRelease = nil
                    statusMessage = L10n.t(
                        "เป็นเวอร์ชันล่าสุดแล้ว (v\(currentVersion))",
                        "Up to date (v\(currentVersion))",
                        lang: lang
                    )
                    if !silent {
                        toast.show(
                            state: .upToDate(version: currentVersion),
                            autoHideAfter: 2.8
                        )
                    }
                }
            } catch {
                if !silent {
                    statusMessage = error.localizedDescription
                    toast.show(state: .error(message: error.localizedDescription), autoHideAfter: 3.0)
                }
            }
        }
    }

    func performUpdate(_ meta: ReleaseMetadata) {
        guard let zipStr = meta.zipUrl, let zipURL = URL(string: zipStr) else {
            openDownloadPage(meta)
            return
        }

        toast.show(state: .downloading(version: meta.latestVersion), autoHideAfter: nil)

        Task {
            do {
                let (downloadedURL, response) = try await URLSession.shared.download(from: zipURL)
                guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                    openDownloadPage(meta)
                    toast.hide()
                    return
                }

                let fm = FileManager.default
                let tempDir = fm.temporaryDirectory.appendingPathComponent("pliw-pad-update-\(UUID().uuidString)")
                try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
                var handoffToScript = false
                defer {
                    if !handoffToScript {
                        try? fm.removeItem(at: tempDir)
                    }
                }

                let ditto = Process()
                ditto.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
                ditto.arguments = ["-xk", downloadedURL.path, tempDir.path]
                try ditto.run()
                ditto.waitUntilExit()

                let candidateNew = tempDir.appendingPathComponent("Pliw Pad.app")
                let candidateLegacyPad = tempDir.appendingPathComponent("PliwPad.app")
                let candidateOld = tempDir.appendingPathComponent("Pliw Click.app")
                let extractedApp: URL
                if fm.fileExists(atPath: candidateNew.path) {
                    extractedApp = candidateNew
                } else if fm.fileExists(atPath: candidateLegacyPad.path) {
                    extractedApp = candidateLegacyPad
                } else {
                    extractedApp = candidateOld
                }
                guard ditto.terminationStatus == 0, fm.fileExists(atPath: extractedApp.path) else {
                    openDownloadPage(meta)
                    toast.hide()
                    return
                }

                let targetPath = "/Applications/Pliw Pad.app"
                let pid = ProcessInfo.processInfo.processIdentifier
                let scriptURL = tempDir.appendingPathComponent("install_update.sh")
                let script = """
                #!/bin/bash
                set -e
                while kill -0 \(pid) 2>/dev/null; do
                  sleep 0.2
                done
                rm -rf "/Applications/PliwPad.app" "/Applications/Pliw Click.app" "/Applications/pliw-click.app"
                DST="\(targetPath)"
                BAK="\(tempDir.path)/Pliw Pad.app.bak"
                if [ -d "$DST" ]; then
                  mv "$DST" "$BAK"
                fi
                if ! /usr/bin/ditto "\(extractedApp.path)" "$DST"; then
                  if [ -d "$BAK" ]; then
                    rm -rf "$DST"
                    mv "$BAK" "$DST"
                  fi
                  rm -rf "\(tempDir.path)"
                  exit 1
                fi
                /usr/bin/xattr -d -r com.apple.quarantine "$DST" 2>/dev/null || true
                /usr/bin/open "$DST"
                rm -rf "\(tempDir.path)"
                """
                try script.write(to: scriptURL, atomically: true, encoding: .utf8)
                try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

                let launcher = Process()
                launcher.executableURL = URL(fileURLWithPath: "/bin/bash")
                launcher.arguments = [scriptURL.path]
                try launcher.run()
                handoffToScript = true

                NSApp.terminate(nil)
            } catch {
                logger.error("In-app update failed: \(error.localizedDescription)")
                openDownloadPage(meta)
                toast.hide()
            }
        }
    }

    private func openDownloadPage(_ meta: ReleaseMetadata) {
        if let url = URL(string: meta.downloadUrl) {
            NSWorkspace.shared.open(url)
        }
    }
}
