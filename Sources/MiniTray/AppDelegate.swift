import AppKit
import Combine
import MiniTrayCore
import MiniTraySystem

final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = SettingsStore()
    private(set) var latestSnapshot = MetricsSnapshot.empty

    private let sampler = Sampler(source: SystemMetricsSource())
    private var statusItem: StatusItemController!
    private var panelOpen = false
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        statusItem = StatusItemController(store: store) { [weak self] button in
            self?.statusItemClicked(button)
        }
        sampler.onSnapshot = { [weak self] snapshot in
            self?.received(snapshot)
        }
        applyDemand()
        sampler.start(interval: store.settings.interval)

        // receive(on:) runs after @Published's willSet, so `store.settings` is already the new value.
        store.$settings
            .removeDuplicates()
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.settingsChanged() }
            .store(in: &cancellables)

        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            self?.sampler.stop()
        }
        workspace.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.sampler.start(interval: self.store.settings.interval)
        }
    }

    private var lastInterval: SampleInterval?

    private func settingsChanged() {
        applyDemand()
        if lastInterval != store.settings.interval {
            sampler.start(interval: store.settings.interval)
        }
        lastInterval = store.settings.interval
        statusItem.update(snapshot: latestSnapshot)
    }

    private func applyDemand() {
        lastInterval = lastInterval ?? store.settings.interval
        sampler.setDemand(trayMetrics: Set(store.settings.enabledTrayMetrics), panelOpen: panelOpen)
    }

    private func received(_ snapshot: MetricsSnapshot) {
        latestSnapshot = snapshot
        statusItem.update(snapshot: snapshot)
    }

    private func statusItemClicked(_ button: NSStatusBarButton) {
        NSLog("MiniTray: status item clicked")
    }
}
