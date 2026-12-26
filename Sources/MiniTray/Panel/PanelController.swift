import AppKit
import MiniTrayCore
import MiniTraySystem
import SwiftUI

/// Shows the semi-transparent detail panel anchored under the tray item.
/// The panel is built on open and released on close, and the sampler reads every metric
/// (plus top apps) only while it is visible.
final class PanelController: NSObject, NSWindowDelegate {
    let model: PanelModel

    private let store: SettingsStore
    private let sampler: Sampler
    private let theme: ThemeObserver
    private let onOpenSettings: () -> Void
    private let onClose: () -> Void

    private var panel: FloatingPanel?
    private var hostingView: NSHostingView<PanelView>?
    private var anchorButton: NSStatusBarButton?
    private var globalClickMonitor: Any?
    private var localKeyMonitor: Any?
    private var resignObserver: NSObjectProtocol?
    private var closeGeneration: UInt = 0
    private var lastClosedAt: TimeInterval = 0

    var isOpen: Bool { panel?.isVisible ?? false }

    init(store: SettingsStore, sampler: Sampler, theme: ThemeObserver,
         onOpenSettings: @escaping () -> Void, onClose: @escaping () -> Void) {
        self.store = store
        self.sampler = sampler
        self.theme = theme
        self.onOpenSettings = onOpenSettings
        self.onClose = onClose
        self.model = PanelModel(settings: store.settings)
        super.init()
    }

    deinit {
        removeMonitors()
    }

    func toggle(relativeTo button: NSStatusBarButton) {
        if isOpen {
            close()
            return
        }
        if ProcessInfo.processInfo.systemUptime - lastClosedAt < 0.25 {
            return
        }
        open(relativeTo: button)
    }

    func open(relativeTo button: NSStatusBarButton) {
        closeGeneration &+= 1
        theme.refresh()
        anchorButton = button

        let dark = Self.shouldUseDarkGlass(theme: theme, button: button)
        model.isDarkGlass = dark
        let panelAppearance = NSAppearance(named: dark ? .darkAqua : .aqua) ?? theme.appearance

        let view = PanelView(model: model, theme: theme) { [weak self] in
            self?.close()
            self?.onOpenSettings()
        }
        let hosting = NSHostingView(rootView: view)
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        hosting.appearance = panelAppearance
        hosting.autoresizingMask = [.width, .height]

        let size = hosting.fittingSize

        let panel = FloatingPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        // Individual Liquid Glass cards draw their own shadow & specular rim; a window shadow
        // would leave a faint box around the transparent gaps between cards.
        panel.hasShadow = false
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = false
        panel.appearance = panelAppearance
        hosting.frame = NSRect(origin: .zero, size: size)
        panel.contentView = hosting
        panel.delegate = self
        panel.onCancel = { [weak self] in self?.close() }

        self.panel = panel
        self.hostingView = hosting

        position(panel: panel, size: size, relativeTo: button)
        panel.alphaValue = 0

        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.14
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
        }

        installMonitors()
        sampler.setDemand(trayMetrics: Set(store.settings.enabledTrayMetrics), panelOpen: true)
    }

    func close() {
        guard let panel else { return }
        removeMonitors()
        closeGeneration &+= 1
        lastClosedAt = ProcessInfo.processInfo.systemUptime
        let generation = closeGeneration

        self.panel = nil
        self.hostingView = nil
        self.anchorButton = nil

        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.10
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            panel.orderOut(nil)
            panel.contentView = nil
            if self?.closeGeneration == generation {
                self?.onClose()
            }
        })
        onClose()
    }

    func applyTheme() {
        guard let panel, panel.isVisible else { return }
        let dark = Self.shouldUseDarkGlass(theme: theme, button: anchorButton)
        model.isDarkGlass = dark
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua) ?? theme.appearance
        panel.appearance = appearance
        hostingView?.appearance = appearance
        hostingView?.needsDisplay = true
    }

    func update(snapshot: MetricsSnapshot) {
        model.snapshot = snapshot
        resizeIfNeeded()
    }

    func update(settings: AppSettings) {
        model.settings = settings
        resizeIfNeeded()
    }

    // MARK: - Positioning & Appearance

    /// Matches Apple Control Center: uses dark Liquid Glass in Dark Mode OR when the menu bar
    /// itself is dark (white icons over a dark wallpaper/window), and light glass over light menu bars.
    private static func shouldUseDarkGlass(theme: ThemeObserver, button: NSStatusBarButton?) -> Bool {
        if theme.isDark { return true }
        guard let appearance = button?.effectiveAppearance else { return false }
        let match = appearance.bestMatch(from: [.darkAqua, .vibrantDark, .aqua, .vibrantLight])
        return match == .darkAqua || match == .vibrantDark
    }

    func windowDidResignKey(_ notification: Notification) {
        if let button = anchorButton, let win = button.window {
            let rect = win.convertToScreen(button.convert(button.bounds, to: nil))
            if rect.contains(NSEvent.mouseLocation) { return }
        }
        close()
    }

    /// Anchors to the right edge of the display directly below the menu bar (`visibleFrame.maxY`),
    /// matching Apple Control Center's exact top (~13pt) and right (~15pt) margins.
    private func position(panel: NSPanel, size: NSSize, relativeTo button: NSStatusBarButton) {
        guard let buttonWindow = button.window else { return }
        let buttonRectInWindow = button.convert(button.bounds, to: nil)
        let buttonRect = buttonWindow.convertToScreen(buttonRectInWindow)
        let screen = buttonWindow.screen ?? NSScreen.main ?? NSScreen.screens.first
        let screenFrame = screen?.visibleFrame ?? .zero

        // PanelView has 12pt horizontal and 12pt top padding for glass shadow room:
        // - x = screenFrame.maxX - size.width - 3  -> visible right gap = 15pt (Control Center: ~14.5pt)
        // - topY = visibleFrame.maxY - 1           -> visible top gap   = 13pt (Control Center: ~12.5pt)
        let x: CGFloat
        if screenFrame.width > 0 {
            x = screenFrame.maxX - size.width - 3
        } else {
            x = buttonRect.maxX - size.width
        }
        let menuBarBottom = screenFrame.height > 0 ? min(screenFrame.maxY, buttonRect.minY) : buttonRect.minY
        let y = menuBarBottom - 1 - size.height
        panel.setFrame(NSRect(x: round(x), y: round(y), width: ceil(size.width), height: ceil(size.height)), display: true)
    }

    private func resizeIfNeeded() {
        guard let panel, panel.isVisible, hostingView != nil else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, let panel = self.panel, panel.isVisible, let hosting = self.hostingView else { return }
            hosting.layoutSubtreeIfNeeded()
            let newSize = hosting.fittingSize
            guard abs(newSize.height - panel.frame.height) > 0.5 || abs(newSize.width - panel.frame.width) > 0.5 else { return }
            let topY = panel.frame.maxY
            let screenFrame = (panel.screen ?? NSScreen.main)?.visibleFrame ?? .zero
            let x = screenFrame.width > 0 ? (screenFrame.maxX - newSize.width - 3) : (panel.frame.maxX - newSize.width)
            let frame = NSRect(x: round(x), y: round(topY - newSize.height), width: ceil(newSize.width), height: ceil(newSize.height))
            panel.setFrame(frame, display: true)
        }
    }

    // MARK: - Dismiss Monitors

    private func installMonitors() {
        removeMonitors()
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self, self.isOpen else { return }
            let location = NSEvent.mouseLocation
            if let button = self.anchorButton, let win = button.window {
                let rect = win.convertToScreen(button.convert(button.bounds, to: nil))
                if rect.contains(location) { return }
            }
            if let panel = self.panel, panel.frame.contains(location) { return }
            self.close()
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            if event.keyCode == 53 { // Escape
                self?.close()
                return nil
            }
            return event
        }
        resignObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.close()
        }
    }

    private func removeMonitors() {
        if let globalClickMonitor { NSEvent.removeMonitor(globalClickMonitor) }
        if let localKeyMonitor { NSEvent.removeMonitor(localKeyMonitor) }
        if let resignObserver { NotificationCenter.default.removeObserver(resignObserver) }
        globalClickMonitor = nil
        localKeyMonitor = nil
        resignObserver = nil
    }
}

private final class FloatingPanel: NSPanel {
    var onCancel: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }
}
