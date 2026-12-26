import AppKit
import SwiftUI

/// One Settings window, built when shown and released when closed.
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private let store: SettingsStore
    private let model: PanelModel
    private let theme: ThemeObserver
    private let onVisibilityChange: (Bool) -> Void
    private var window: NSWindow?

    var isOpen: Bool { window?.isVisible ?? false }

    init(store: SettingsStore, model: PanelModel, theme: ThemeObserver, onVisibilityChange: @escaping (Bool) -> Void) {
        self.store = store
        self.model = model
        self.theme = theme
        self.onVisibilityChange = onVisibilityChange
        super.init()
    }

    func show() {
        theme.refresh()
        if window == nil {
            let hosting = NSHostingController(rootView: SettingsView(store: store, model: model, theme: theme))
            hosting.view.appearance = theme.appearance
            let window = NSWindow(contentViewController: hosting)
            window.title = L("MiniTray Settings")
            window.styleMask = [.titled, .closable]
            window.appearance = theme.appearance
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            self.window = window
        } else {
            applyTheme()
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        onVisibilityChange(true)
    }

    func applyTheme() {
        let appearance = theme.appearance
        window?.appearance = appearance
        window?.contentViewController?.view.appearance = appearance
        window?.contentView?.needsDisplay = true
    }

    func windowWillClose(_ notification: Notification) {
        onVisibilityChange(false)
        DispatchQueue.main.async { [weak self] in
            self?.window?.contentViewController = nil
            self?.window = nil
        }
    }
}
