import AppKit
import SwiftUI

/// Shows the popup under the menu bar icon.
@MainActor
final class PopupController {
    private let model: RephraseModel
    private let statusItemWindow: () -> NSWindow?
    private let panel: PopupPanel
    private var outsideClickMonitor: Any?

    init(model: RephraseModel, statusItemWindow: @escaping () -> NSWindow?, openSettings: @escaping () -> Void) {
        self.model = model
        self.statusItemWindow = statusItemWindow
        panel = PopupPanel()

        let content = PopupView(
            model: model,
            close: { [weak self] in self?.close() },
            openSettings: { [weak self] in
                self?.close()
                openSettings()
            }
        )
        .onGeometryChange(for: CGSize.self) { $0.size } action: { [weak self] in self?.resize(to: $0) }
        .background(PopupBackground())
        .clipShape(.rect(cornerRadius: PopupBackground.cornerRadius))
        .frame(maxHeight: .infinity, alignment: .top)

        let hostingView = NSHostingView(rootView: content)
        // The panel follows the content through `resize(to:)`, which keeps the top edge in place.
        hostingView.sizingOptions = []
        panel.contentView = hostingView
        panel.onCancel = { [weak self] in self?.close() }
    }

    /// - Parameter takingFocus: Pass false while the other app still needs the keyboard focus.
    func show(takingFocus: Bool = true) {
        place(size: panel.frame.size)
        panel.orderFrontRegardless()
        if takingFocus { takeFocus() }

        outsideClickMonitor = outsideClickMonitor ?? NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.closeIfIdle() }
        }
    }

    /// The panel can receive keys without making this app active, so the user's app stays in front.
    func takeFocus() {
        if panel.isVisible { panel.makeKey() }
    }

    func close() {
        panel.orderOut(nil)
        if let outsideClickMonitor { NSEvent.removeMonitor(outsideClickMonitor) }
        outsideClickMonitor = nil
        model.reset()
    }

    /// Setup and running requests stay open, because the user may be getting a key or just waiting.
    private func closeIfIdle() {
        switch model.phase {
        case .finished, .failed, .ready: close()
        case .needsAPIKey, .needsAccessibility, .reading, .writing: break
        }
    }

    private func resize(to size: CGSize) {
        guard size.width > 0, size.height > 0, size != panel.frame.size else { return }
        place(size: size)
        panel.invalidateShadow()
    }

    private func place(size: CGSize) {
        // The screen the user is working on, which may not be the one the icon window reports.
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let area = screen.visibleFrame
        let margin: CGFloat = 8

        var x = area.maxX - size.width - margin
        if let icon = statusItemWindow(), icon.screen == screen, screen.frame.contains(icon.frame) {
            x = min(max(icon.frame.midX - size.width / 2, area.minX + margin), x)
        }
        panel.setFrame(
            CGRect(x: x, y: area.maxY - margin - size.height, width: size.width, height: size.height),
            display: true
        )
    }
}

private final class PopupPanel: NSPanel {
    var onCancel: () -> Void = {}

    init() {
        super.init(
            contentRect: CGRect(x: 0, y: 0, width: PopupView.width, height: 120),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        title = "Sudhar"
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .utilityWindow
    }

    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { onCancel() }
}

private struct PopupBackground: NSViewRepresentable {
    static let cornerRadius: CGFloat = 14

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .behindWindow
        // This app is never active while the popup is open, and should not look dimmed.
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
