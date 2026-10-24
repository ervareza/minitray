import AppKit
import MiniTrayCore
import MiniTraySystem
import SwiftUI

/// Shows the detail panel under the tray item. The popover is built on open and released on close,
/// and the sampler reads every metric (plus top apps) only while it is visible.
final class PanelController: NSObject, NSPopoverDelegate {
    let model: PanelModel

    private let store: SettingsStore
    private let sampler: Sampler
    private let onOpenSettings: () -> Void
    private var popover: NSPopover?

    var isOpen: Bool { popover?.isShown ?? false }

    init(store: SettingsStore, sampler: Sampler, onOpenSettings: @escaping () -> Void) {
        self.store = store
        self.sampler = sampler
        self.onOpenSettings = onOpenSettings
        self.model = PanelModel(settings: store.settings)
        super.init()
    }

    func toggle(relativeTo button: NSStatusBarButton) {
        if let popover, popover.isShown {
            popover.performClose(nil)
            return
        }
        let view = PanelView(model: model) { [weak self] in
            self?.popover?.performClose(nil)
            self?.onOpenSettings()
        }
        let hosting = NSHostingController(rootView: view)
        hosting.sizingOptions = .preferredContentSize

        let popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        popover.contentViewController = hosting
        self.popover = popover

        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        sampler.setDemand(trayMetrics: Set(store.settings.enabledTrayMetrics), panelOpen: true)
    }

    func update(snapshot: MetricsSnapshot) {
        model.snapshot = snapshot
    }

    func update(settings: AppSettings) {
        model.settings = settings
    }

    func popoverDidClose(_ notification: Notification) {
        popover?.contentViewController = nil
        popover = nil
        sampler.setDemand(trayMetrics: Set(store.settings.enabledTrayMetrics), panelOpen: false)
    }
}
