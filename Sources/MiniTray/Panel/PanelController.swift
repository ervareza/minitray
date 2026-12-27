import AppKit
import MiniTrayCore
import MiniTraySystem
import QuartzCore
import SwiftUI

/// Shows the floating Liquid Glass detail panel anchored to Apple Control Center's screen
/// margins, using macOS 27 Control Center's open/close spring (`Spring(duration: 0.25,
/// bounce: -0.027)` → critically damped 0.25 s opacity fade + subtle 1.01 ↔ 1.0 scale).
final class PanelController: NSObject, NSWindowDelegate {
    let model: PanelModel

    private let store: SettingsStore
    private let sampler: Sampler
    private let theme: ThemeObserver
    private let onOpenSettings: () -> Void
    private let onHighlightChange: (Bool) -> Void
    private let onClose: () -> Void

    private var panel: FloatingPanel?
    private var animationContainer: NSView?
    private var hostingView: NSHostingView<PanelView>?
    private var anchorButton: NSStatusBarButton?

    private var globalClickMonitor: Any?
    private var localClickMonitor: Any?
    private var localKeyMonitor: Any?
    private var resignObserver: NSObjectProtocol?

    private var isPresented = false
    private var spring = PanelSpring(value: 0, velocity: 0, target: 0)
    private var reduceMotion = false
    private var lastFrameTimestamp: CFTimeInterval?
    private var displayLink: AnyObject?
    private var displayLinkProxy: AnyObject?
    private var fallbackTimer: Timer?
    private var lastClosedAt: TimeInterval = 0

    var isOpen: Bool { isPresented }

    init(
        store: SettingsStore,
        sampler: Sampler,
        theme: ThemeObserver,
        onOpenSettings: @escaping () -> Void,
        onHighlightChange: @escaping (Bool) -> Void = { _ in },
        onClose: @escaping () -> Void
    ) {
        self.store = store
        self.sampler = sampler
        self.theme = theme
        self.onOpenSettings = onOpenSettings
        self.onHighlightChange = onHighlightChange
        self.onClose = onClose
        self.model = PanelModel(settings: store.settings)
        super.init()
    }

    deinit {
        stopAnimationDriver()
        removeMonitors()
    }

    func toggle(relativeTo button: NSStatusBarButton) {
        if isPresented {
            close()
            return
        }
        if ProcessInfo.processInfo.systemUptime - lastClosedAt < 0.22 {
            return
        }
        open(relativeTo: button)
    }

    func open(relativeTo button: NSStatusBarButton) {
        theme.refresh()
        anchorButton = button
        isPresented = true
        onHighlightChange(true)

        reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let response = reduceMotion ? PanelSpring.reduceMotionResponse : PanelSpring.controlCenterResponse

        // If the panel is still fading out from a recent close, reverse the spring seamlessly in place.
        if let existingPanel = panel, animationContainer != nil, hostingView != nil {
            sampler.setDemand(trayMetrics: Set(store.settings.enabledTrayMetrics), panelOpen: true)
            existingPanel.ignoresMouseEvents = false
            NSApp.activate(ignoringOtherApps: true)
            existingPanel.makeKeyAndOrderFront(nil)
            installMonitors()
            spring = PanelSpring(value: spring.value, velocity: spring.velocity, target: 1, response: response)
            startAnimationDriver()
            return
        }

        let dark = Self.shouldUseDarkGlass(theme: theme, button: button)
        model.isDarkGlass = dark
        let fallbackAppearance = NSAppearance(named: dark ? .darkAqua : .aqua) ?? theme.appearance

        let view = PanelView(model: model, theme: theme) { [weak self] in
            self?.close()
            self?.onOpenSettings()
        }
        let hosting = NSHostingView(rootView: view)
        hosting.wantsLayer = true
        hosting.layer?.isOpaque = false
        hosting.layer?.masksToBounds = false
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        hosting.autoresizingMask = [.width, .height]

        let size = hosting.fittingSize

        let container = NSView(frame: NSRect(origin: .zero, size: size))
        container.wantsLayer = true
        container.layer?.isOpaque = false
        container.layer?.masksToBounds = false
        container.layer?.backgroundColor = NSColor.clear.cgColor
        container.autoresizingMask = [.width, .height]
        hosting.frame = container.bounds
        container.addSubview(hosting)

        let panel = FloatingPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.animationBehavior = .none
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = false
        // Match macOS Control Center (Tahoe/27): NSAppearanceNameVibrantDark + NSGlassEffectView
        // variant 9 yields Control Center's exact #BDBDBD silver glass over white pages and
        // dark smoked glass over dark windows with crisp white typography.
        if #available(macOS 26.0, *) {
            let vibrantDark = NSAppearance(named: .vibrantDark) ?? fallbackAppearance
            container.appearance = vibrantDark
            hosting.appearance = vibrantDark
            panel.appearance = vibrantDark
        } else {
            container.appearance = fallbackAppearance
            hosting.appearance = fallbackAppearance
            panel.appearance = fallbackAppearance
        }
        // Kick off sampling immediately so fresh panel metrics arrive as soon as possible.
        sampler.setDemand(trayMetrics: Set(store.settings.enabledTrayMetrics), panelOpen: true)

        panel.contentView = container
        panel.delegate = self
        panel.onCancel = { [weak self] in self?.close() }

        self.panel = panel
        self.animationContainer = container
        self.hostingView = hosting

        position(panel: panel, size: size, relativeTo: button)
        // Lay out the entire view tree (including NSGlassEffectView frames and corner radii)
        // BEFORE ordering the panel on screen so the glass backdrop is crisp from frame 0.
        container.layoutSubtreeIfNeeded()
        hosting.layoutSubtreeIfNeeded()

        spring = PanelSpring(value: 0, velocity: 0, target: 1, response: response)
        applyTransitionVisuals()

        panel.ignoresMouseEvents = false
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)

        installMonitors()
        startAnimationDriver()
    }

    func close() {
        guard let panel, isPresented else { return }
        isPresented = false
        removeMonitors()
        lastClosedAt = ProcessInfo.processInfo.systemUptime
        onHighlightChange(false)
        panel.ignoresMouseEvents = true
        onClose()

        reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let response = reduceMotion ? PanelSpring.reduceMotionResponse : PanelSpring.controlCenterResponse
        spring = PanelSpring(value: spring.value, velocity: spring.velocity, target: 0, response: response)
        startAnimationDriver()
    }

    func applyTheme() {
        guard let panel, panel.isVisible else { return }
        let dark = Self.shouldUseDarkGlass(theme: theme, button: anchorButton)
        model.isDarkGlass = dark
        let appearance: NSAppearance
        if #available(macOS 26.0, *) {
            appearance = NSAppearance(named: .vibrantDark) ?? theme.appearance
        } else {
            appearance = NSAppearance(named: dark ? .darkAqua : .aqua) ?? theme.appearance
        }
        panel.appearance = appearance
        animationContainer?.appearance = appearance
        hostingView?.appearance = appearance
        hostingView?.needsDisplay = true
    }

    func update(snapshot: MetricsSnapshot) {
        model.apply(snapshot: snapshot)
        resizeIfNeeded()
    }

    func update(settings: AppSettings) {
        model.settings = settings
        resizeIfNeeded()
    }

    // MARK: - Control Center Spring Animation

    private func startAnimationDriver() {
        guard displayLink == nil, fallbackTimer == nil else { return }
        lastFrameTimestamp = CACurrentMediaTime()

        if #available(macOS 14.0, *), let panel {
            let proxy = DisplayLinkProxy { [weak self] targetTimestamp in
                self?.stepAnimation(targetTimestamp: targetTimestamp)
            }
            let link = panel.displayLink(target: proxy, selector: #selector(DisplayLinkProxy.tick(_:)))
            link.add(to: .main, forMode: .common)
            displayLinkProxy = proxy
            displayLink = link
        } else {
            let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
                self?.stepAnimation(targetTimestamp: CACurrentMediaTime())
            }
            RunLoop.main.add(timer, forMode: .common)
            fallbackTimer = timer
        }
    }

    private func stopAnimationDriver() {
        if #available(macOS 14.0, *), let link = displayLink as? CADisplayLink {
            link.invalidate()
        }
        displayLink = nil
        displayLinkProxy = nil
        fallbackTimer?.invalidate()
        fallbackTimer = nil
        lastFrameTimestamp = nil
    }

    private func stepAnimation(targetTimestamp: CFTimeInterval) {
        let dt = lastFrameTimestamp.map { max(1.0 / 240.0, min(targetTimestamp - $0, 0.05)) } ?? (1.0 / 60.0)
        lastFrameTimestamp = targetTimestamp

        let running = spring.advance(by: dt)
        applyTransitionVisuals()

        if !running {
            stopAnimationDriver()
            if !isPresented {
                tearDownPanel()
            }
        }
    }

    private func applyTransitionVisuals() {
        guard let panel, let container = animationContainer else { return }
        let opacity = CGFloat(spring.opacity)
        let scale = CGFloat(spring.scale(reduceMotion: reduceMotion))

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        panel.alphaValue = opacity
        if let layer = container.layer {
            if abs(scale - 1.0) < 0.00005 {
                layer.sublayerTransform = CATransform3DIdentity
            } else {
                let bounds = container.bounds
                let cardsCenterX = (PanelLayout.leadingShadowPadding + (bounds.width - PanelLayout.trailingPadding)) * 0.5
                let cardsCenterY = (PanelLayout.bottomShadowPadding + (bounds.height - PanelLayout.topPadding)) * 0.5
                let anchorX = bounds.minX + layer.anchorPoint.x * bounds.width
                let anchorY = bounds.minY + layer.anchorPoint.y * bounds.height
                let dx = cardsCenterX - anchorX
                let dy = cardsCenterY - anchorY
                var transform = CATransform3DIdentity
                transform = CATransform3DTranslate(transform, dx, dy, 0)
                transform = CATransform3DScale(transform, scale, scale, 1)
                transform = CATransform3DTranslate(transform, -dx, -dy, 0)
                layer.sublayerTransform = transform
            }
        }
        CATransaction.commit()
    }

    private func tearDownPanel() {
        guard let panel else { return }
        panel.orderOut(nil)
        panel.contentView = nil
        self.panel = nil
        self.animationContainer = nil
        self.hostingView = nil
        self.anchorButton = nil
    }

    // MARK: - Positioning & Appearance

    private static func shouldUseDarkGlass(theme: ThemeObserver, button: NSStatusBarButton?) -> Bool {
        if theme.isDark { return true }
        guard let appearance = button?.effectiveAppearance else { return false }
        let match = appearance.bestMatch(from: [.darkAqua, .vibrantDark, .aqua, .vibrantLight])
        return match == .darkAqua || match == .vibrantDark
    }

    func windowDidResignKey(_ notification: Notification) {
        guard isPresented else { return }
        if let button = anchorButton, let win = button.window {
            let rect = win.convertToScreen(button.convert(button.bounds, to: nil))
            if rect.contains(NSEvent.mouseLocation) { return }
        }
        close()
    }

    /// Anchors visible cards to Apple Control Center's exact top (13pt below menu bar) and right (15pt
    /// from display right edge) margins, while leaving generous transparent shadow padding on left/bottom
    /// so card shadows fade smoothly without clipping into a rectangle.
    private func position(panel: NSPanel, size: NSSize, relativeTo button: NSStatusBarButton) {
        guard let buttonWindow = button.window else { return }
        let buttonRectInWindow = button.convert(button.bounds, to: nil)
        let buttonRect = buttonWindow.convertToScreen(buttonRectInWindow)
        let screen = buttonWindow.screen ?? NSScreen.main ?? NSScreen.screens.first
        let screenFrame = screen?.visibleFrame ?? .zero

        // PanelView uses PanelLayout.trailingPadding (15pt) and PanelLayout.topPadding (13pt),
        // so placing panel.maxX == screenFrame.maxX and panel.maxY == menuBarBottom puts the visible
        // cards at exactly 15pt from the right edge and 13pt below the menu bar.
        let x: CGFloat
        if screenFrame.width > 0 {
            x = screenFrame.maxX - size.width
        } else {
            x = buttonRect.maxX - size.width
        }
        let menuBarBottom = screenFrame.height > 0 ? min(screenFrame.maxY, buttonRect.minY) : buttonRect.minY
        let y = menuBarBottom - size.height
        panel.setFrame(NSRect(x: round(x), y: round(y), width: ceil(size.width), height: ceil(size.height)), display: true)
    }

    private func resizeIfNeeded() {
        guard let panel, isPresented, panel.isVisible, hostingView != nil else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, let panel = self.panel, self.isPresented, panel.isVisible, let hosting = self.hostingView else { return }
            hosting.layoutSubtreeIfNeeded()
            let newSize = hosting.fittingSize
            guard abs(newSize.height - panel.frame.height) > 0.5 || abs(newSize.width - panel.frame.width) > 0.5 else { return }
            let topY = panel.frame.maxY
            let screenFrame = (panel.screen ?? NSScreen.main)?.visibleFrame ?? .zero
            let x = screenFrame.width > 0 ? (screenFrame.maxX - newSize.width) : (panel.frame.maxX - newSize.width)
            let frame = NSRect(x: round(x), y: round(topY - newSize.height), width: ceil(newSize.width), height: ceil(newSize.height))
            panel.setFrame(frame, display: true)
        }
    }

    private func visibleCardsRect(in panel: NSPanel) -> NSRect {
        let f = panel.frame
        return NSRect(
            x: f.minX + PanelLayout.leadingShadowPadding,
            y: f.minY + PanelLayout.bottomShadowPadding,
            width: max(0, f.width - PanelLayout.leadingShadowPadding - PanelLayout.trailingPadding),
            height: max(0, f.height - PanelLayout.bottomShadowPadding - PanelLayout.topPadding)
        )
    }

    // MARK: - Dismiss Monitors

    private func installMonitors() {
        removeMonitors()
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self, self.isPresented else { return }
            let location = NSEvent.mouseLocation
            if let button = self.anchorButton, let win = button.window {
                let rect = win.convertToScreen(button.convert(button.bounds, to: nil))
                if rect.contains(location) { return }
            }
            if let panel = self.panel, self.visibleCardsRect(in: panel).contains(location) { return }
            self.close()
        }
        // Dismiss cleanly if user clicks inside the invisible left/bottom shadow padding around the cards.
        localClickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self, self.isPresented, let panel = self.panel, event.window === panel else { return event }
            let location = NSEvent.mouseLocation
            if !self.visibleCardsRect(in: panel).contains(location) {
                self.close()
                return nil
            }
            return event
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
        if let localClickMonitor { NSEvent.removeMonitor(localClickMonitor) }
        if let localKeyMonitor { NSEvent.removeMonitor(localKeyMonitor) }
        if let resignObserver { NotificationCenter.default.removeObserver(resignObserver) }
        globalClickMonitor = nil
        localClickMonitor = nil
        localKeyMonitor = nil
        resignObserver = nil
    }
}

@available(macOS 14.0, *)
private final class DisplayLinkProxy: NSObject {
    private let onTick: (CFTimeInterval) -> Void

    init(onTick: @escaping (CFTimeInterval) -> Void) {
        self.onTick = onTick
    }

    @objc func tick(_ link: CADisplayLink) {
        onTick(link.targetTimestamp)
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
