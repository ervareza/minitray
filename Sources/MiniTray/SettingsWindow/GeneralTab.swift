import AppKit
import MiniTrayCore
import SwiftUI

struct GeneralTab: View {
    @ObservedObject var store: SettingsStore
    @State private var launchAtLogin = LoginItem.isEnabled
    @State private var loginNeedsHelp = false
    @State private var languageChanged = false

    var body: some View {
        Form {
            Toggle(L("Launch at login"), isOn: Binding(get: { launchAtLogin }, set: setLaunchAtLogin))
            if loginNeedsHelp {
                Text(L("Open System Settings → General → Login Items and add MiniTray."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Picker(L("Update every"), selection: $store.settings.interval) {
                ForEach(SampleInterval.allCases, id: \.self) { interval in
                    Text("\(interval.rawValue) s").tag(interval)
                }
            }
            .pickerStyle(.segmented)
            Picker(L("Language"), selection: Binding(get: { store.settings.language }, set: setLanguage)) {
                Text(L("System")).tag(AppLanguage.system)
                Text("English").tag(AppLanguage.en)
                Text("Bahasa Indonesia").tag(AppLanguage.id)
            }
            if languageChanged {
                Button(L("Restart MiniTray"), action: relaunch)
            }
        }
        .formStyle(.grouped)
    }

    private func setLaunchAtLogin(_ on: Bool) {
        do {
            try LoginItem.setEnabled(on)
        } catch {
            NSLog("MiniTray: login item change failed: \(error)")
        }
        launchAtLogin = LoginItem.isEnabled
        loginNeedsHelp = on && !launchAtLogin
    }

    private func setLanguage(_ language: AppLanguage) {
        guard language != store.settings.language else { return }
        store.settings.language = language
        if language == .system {
            UserDefaults.standard.removeObject(forKey: "AppleLanguages")
        } else {
            UserDefaults.standard.set([language.rawValue], forKey: "AppleLanguages")
        }
        languageChanged = true
    }

    private func relaunch() {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, _ in
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }
}
