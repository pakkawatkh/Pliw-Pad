import AppKit
import SwiftUI
import PliwClickCore

@MainActor
final class DrawGestureOverlayModel: ObservableObject {
    enum Mode {
        case drawing
        case matched
        case noMatch
    }

    @Published var isVisible: Bool = false
    @Published var mode: Mode = .drawing
    @Published var points: [GesturePoint] = []
    @Published var fingerCount: Int = 1
    @Published var appIcon: NSImage? = nil
    @Published var systemImage: String = "command"
}

private struct DrawGestureOverlayView: View {
    @ObservedObject var model: DrawGestureOverlayModel

    private let panelWidth: CGFloat = 280
    private let panelHeight: CGFloat = 190

    private var strokeColor: Color {
        switch model.fingerCount {
        case 2: return Color(red: 0.42, green: 0.90, blue: 1.0).opacity(0.95)
        case 3: return Color(red: 0.78, green: 0.62, blue: 1.0).opacity(0.95)
        default: return Color.white.opacity(0.92)
        }
    }

    var body: some View {
        ZStack {
            if model.mode == .drawing || model.mode == .noMatch {
                Canvas { context, size in
                    let smoothed = DrawGestureRecognizer.smooth(model.points, passes: 2)
                    guard smoothed.count >= 2 else { return }

                    let mapped = smoothed.map { p in
                        CGPoint(
                            x: CGFloat(p.x) * (size.width - 36) + 18,
                            y: CGFloat(1.0 - p.y) * (size.height - 36) + 18
                        )
                    }

                    // Silky smooth Quadratic Bézier curve through midpoints
                    var path = Path()
                    path.move(to: mapped[0])
                    if mapped.count == 2 {
                        path.addLine(to: mapped[1])
                    } else {
                        for i in 1..<(mapped.count - 1) {
                            let mid = CGPoint(
                                x: (mapped[i].x + mapped[i + 1].x) * 0.5,
                                y: (mapped[i].y + mapped[i + 1].y) * 0.5
                            )
                            path.addQuadCurve(to: mid, control: mapped[i])
                        }
                        if let last = mapped.last {
                            path.addLine(to: last)
                        }
                    }

                    // Subtle dark shadow pass so the stroke stays legible on light backgrounds
                    context.stroke(
                        path,
                        with: .color(Color.black.opacity(0.28)),
                        style: StrokeStyle(lineWidth: 6.0, lineCap: .round, lineJoin: .round)
                    )

                    // Clean crisp tinted stroke floating freely with zero box/frame
                    context.stroke(
                        path,
                        with: .color(strokeColor),
                        style: StrokeStyle(lineWidth: 3.4, lineCap: .round, lineJoin: .round)
                    )
                }
                .frame(width: panelWidth, height: panelHeight)
                .overlay(alignment: .bottom) {
                    if model.fingerCount >= 2 {
                        Text("\(model.fingerCount)F")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2.5)
                            .background(Color.black.opacity(0.55))
                            .clipShape(Capsule())
                            .padding(.bottom, 6)
                    }
                }
                .opacity(model.mode == .noMatch ? 0.0 : 1.0)
                .animation(.easeOut(duration: 0.22), value: model.mode)
            } else if model.mode == .matched {
                Group {
                    if let icon = model.appIcon {
                        Image(nsImage: icon)
                            .resizable()
                            .interpolation(.high)
                            .frame(width: 72, height: 72)
                            .shadow(color: Color.black.opacity(0.28), radius: 12, y: 5)
                    } else {
                        Image(systemName: model.systemImage)
                            .font(.system(size: 46, weight: .semibold))
                            .foregroundColor(.white)
                            .shadow(color: Color.black.opacity(0.35), radius: 10, y: 4)
                    }
                }
                .transition(.scale(scale: 0.65).combined(with: .opacity))
            }
        }
        .frame(width: panelWidth, height: panelHeight)
        .background(Color.clear)
        .opacity(model.isVisible ? 1.0 : 0.0)
        .animation(.spring(response: 0.20, dampingFraction: 0.78), value: model.mode)
        .animation(.easeOut(duration: 0.16), value: model.isVisible)
    }
}

@MainActor
final class DrawGestureOverlayController {
    private let model = DrawGestureOverlayModel()
    private var panel: NSPanel?
    private var dismissWorkItem: DispatchWorkItem?

    func updateDrawing(
        points: [GesturePoint],
        fingerCount: Int = 1,
        previewMatch: DrawGestureMatch?,
        lang: AppLanguage
    ) {
        _ = previewMatch
        _ = lang
        cancelDismiss()

        model.mode = .drawing
        model.points = points
        model.fingerCount = max(1, fingerCount)
        model.appIcon = nil

        showPanelOnCursorScreen()
        model.isVisible = true
    }

    func showResult(match: DrawGestureMatch, lang: AppLanguage) {
        _ = lang
        cancelDismiss()

        let binding = match.binding
        model.systemImage = binding.action.systemImage

        if case .openApp(let bundleID, let path, _) = binding.action {
            let url: URL?
            if let path, FileManager.default.fileExists(atPath: path) {
                url = URL(fileURLWithPath: path)
            } else if !bundleID.isEmpty {
                url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
            } else {
                url = nil
            }
            model.appIcon = url.map { NSWorkspace.shared.icon(forFile: $0.path) }
        } else {
            model.appIcon = nil
        }

        model.mode = .matched
        showPanelOnCursorScreen()
        model.isVisible = true

        scheduleDismiss(after: 0.55)
    }

    func showNoMatch(lang: AppLanguage) {
        _ = lang
        cancelDismiss()

        model.mode = .noMatch
        model.appIcon = nil
        scheduleDismiss(after: 0.25)
    }

    func hide() {
        cancelDismiss()
        model.isVisible = false
        model.points = []
        model.appIcon = nil
        panel?.orderOut(nil)
    }

    private func scheduleDismiss(after delay: TimeInterval) {
        let item = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                self?.hide()
            }
        }
        dismissWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func cancelDismiss() {
        dismissWorkItem?.cancel()
        dismissWorkItem = nil
    }

    private func showPanelOnCursorScreen() {
        let panel = ensurePanel()
        let size = NSSize(width: 280, height: 190)
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main ?? NSScreen.screens.first
        if let frame = screen?.visibleFrame {
            let origin = NSPoint(
                x: frame.midX - size.width / 2,
                y: frame.midY - size.height / 2
            )
            panel.setFrame(NSRect(origin: origin, size: size), display: true)
        }
        panel.orderFrontRegardless()
    }

    private func ensurePanel() -> NSPanel {
        if let existing = panel { return existing }

        let p = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 280, height: 190),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .screenSaver
        p.ignoresMouseEvents = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]

        let hosting = NSHostingView(rootView: DrawGestureOverlayView(model: model))
        hosting.frame = NSRect(x: 0, y: 0, width: 280, height: 190)
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        p.contentView = hosting

        self.panel = p
        return p
    }
}
