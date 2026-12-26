import AppKit
import Combine
import MiniTrayCore
import SwiftUI

final class GeneralTabState: ObservableObject {
    @Published var launchAtLogin = LoginItem.isEnabled
    @Published var loginNeedsHelp = false
    @Published var languageChanged = false
}

struct GeneralTab: View {
    @ObservedObject var store: SettingsStore
    @ObservedObject var state: GeneralTabState

    var body: some View {
        Form {
            Toggle(L("Launch at login"), isOn: Binding(get: { state.launchAtLogin }, set: setLaunchAtLogin))
            if state.loginNeedsHelp {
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
            if state.languageChanged {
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
        state.launchAtLogin = LoginItem.isEnabled
        state.loginNeedsHelp = on && !state.launchAtLogin
    }

    private func setLanguage(_ language: AppLanguage) {
        guard language != store.settings.language else { return }
        store.settings.language = language
        if language == .system {
            UserDefaults.standard.removeObject(forKey: "AppleLanguages")
        } else {
            UserDefaults.standard.set([language.rawValue], forKey: "AppleLanguages")
        }
        state.languageChanged = true
    }

    private func relaunch() {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, _ in
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }
}
