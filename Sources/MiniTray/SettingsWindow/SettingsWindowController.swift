import AppKit
import SwiftUI

/// One Settings window, built when shown and released when closed.
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private let store: SettingsStore
    private let model: PanelModel
    private var window: NSWindow?

    init(store: SettingsStore, model: PanelModel) {
        self.store = store
        self.model = model
        super.init()
    }

    func show() {
        if window == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(store: store, model: model)))
            window.title = L("MiniTray Settings")
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            self?.window?.contentViewController = nil
            self?.window = nil
        }
    }
}
