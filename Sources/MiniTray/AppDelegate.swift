import AppKit
import Combine
import MiniTrayCore
import MiniTraySystem

final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = SettingsStore()
    let theme = ThemeObserver()
    private(set) var latestSnapshot = MetricsSnapshot.empty

    private let sampler = Sampler(source: SystemMetricsSource())
    private var statusItem: StatusItemController!
    private var panel: PanelController!
    private var settingsWindow: SettingsWindowController?
    private var settingsOpen = false
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        statusItem = StatusItemController(store: store) { [weak self] button in
            self?.statusItemClicked(button)
        }
        statusItem.onAppearanceChange = { [weak self] in
            self?.panel.applyTheme()
        }
        panel = PanelController(
            store: store,
            sampler: sampler,
            theme: theme,
            onOpenSettings: { [weak self] in self?.openSettings() },
            onHighlightChange: { [weak self] highlighted in self?.statusItem.setHighlighted(highlighted) },
            onClose: { [weak self] in self?.applyDemand() }
        )
        theme.onChange = { [weak self] in
            self?.themeChanged()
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
            self.theme.refresh()
            self.sampler.start(interval: self.store.settings.interval)
        }

        // `open MiniTray.app --args -MiniTrayOpenSettings YES` (or -MiniTrayOpenPanel YES) opens it directly.
        if UserDefaults.standard.bool(forKey: "MiniTrayOpenSettings") {
            openSettings()
        }
        if UserDefaults.standard.bool(forKey: "MiniTrayOpenPanel") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
                guard let self, let button = self.statusItem.button else { return }
                self.panel.toggle(relativeTo: button)
            }
        }
    }

    private var lastInterval: SampleInterval?

    private func themeChanged() {
        statusItem.refreshAppearance()
        panel.applyTheme()
        settingsWindow?.applyTheme()
    }

    private func settingsChanged() {
        applyDemand()
        if lastInterval != store.settings.interval {
            sampler.start(interval: store.settings.interval)
        }
        lastInterval = store.settings.interval
        panel.update(settings: store.settings)
        statusItem.update(snapshot: latestSnapshot)
    }

    private func applyDemand() {
        lastInterval = lastInterval ?? store.settings.interval
        sampler.setDemand(
            trayMetrics: Set(store.settings.enabledTrayMetrics),
            panelOpen: panel?.isOpen ?? false,
            settingsOpen: settingsOpen
        )
    }

    private func received(_ snapshot: MetricsSnapshot) {
        latestSnapshot = snapshot
        statusItem.update(snapshot: snapshot)
        panel.update(snapshot: snapshot)
    }

    private func statusItemClicked(_ button: NSStatusBarButton) {
        panel.toggle(relativeTo: button)
    }

    private func openSettings() {
        if settingsWindow == nil {
            settingsWindow = SettingsWindowController(store: store, model: panel.model, theme: theme) { [weak self] isOpen in
                guard let self else { return }
                self.settingsOpen = isOpen
                self.applyDemand()
            }
        }
        settingsWindow?.show()
    }
}
