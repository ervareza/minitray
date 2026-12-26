import AppKit
import Combine
import SwiftUI

/// Tracks macOS Light/Dark appearance and display option changes in real time,
/// including while running as an inactive `.accessory` menu bar app.
final class ThemeObserver: ObservableObject {
    @Published private(set) var isDark: Bool
    @Published private(set) var revision: UInt = 0

    var onChange: (() -> Void)?

    private var distributedObserver: NSObjectProtocol?
    private var accessibilityObserver: NSObjectProtocol?
    private var appearanceObservation: NSKeyValueObservation?

    var colorScheme: ColorScheme { isDark ? .dark : .light }

    var appearance: NSAppearance {
        NSAppearance(named: isDark ? .darkAqua : .aqua) ?? NSApp.effectiveAppearance
    }

    init() {
        self.isDark = Self.readSystemIsDark()

        distributedObserver = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.refresh()
        }

        accessibilityObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.refresh()
        }

        appearanceObservation = NSApp.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
            DispatchQueue.main.async { self?.refresh() }
        }
    }

    deinit {
        if let distributedObserver { DistributedNotificationCenter.default().removeObserver(distributedObserver) }
        if let accessibilityObserver { NSWorkspace.shared.notificationCenter.removeObserver(accessibilityObserver) }
        appearanceObservation?.invalidate()
    }

    func refresh() {
        let dark = Self.readSystemIsDark()
        if dark != isDark {
            isDark = dark
        }
        revision &+= 1
        onChange?()
    }

    /// Reads the live global interface style directly from cfprefsd so an inactive accessory app
    /// never sees a stale cached appearance before being clicked.
    static func readSystemIsDark() -> Bool {
        CFPreferencesAppSynchronize(kCFPreferencesAnyApplication)
        if let style = CFPreferencesCopyAppValue("AppleInterfaceStyle" as CFString, kCFPreferencesAnyApplication) as? String {
            return style.caseInsensitiveCompare("Dark") == .orderedSame
        }
        return false
    }
}
