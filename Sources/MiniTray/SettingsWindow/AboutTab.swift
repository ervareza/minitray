import AppKit
import SwiftUI

struct AboutTab: View {
    private let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "gauge.with.dots.needle.33percent")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(.secondary)
            Text("MiniTray").font(.title2.weight(.semibold))
            Text("\(L("Version")) \(version)").foregroundStyle(.secondary)
            Text(L("A very lightweight menu bar system monitor.")).multilineTextAlignment(.center)
            Link("github.com/ervareza/minitray", destination: URL(string: "https://github.com/ervareza/minitray")!)
            Text(L("MIT License")).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
}
