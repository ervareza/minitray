import AppKit
import MiniTrayCore
import SwiftUI

struct TrayTab: View {
    @ObservedObject var store: SettingsStore
    @ObservedObject var model: PanelModel
    @ObservedObject var theme: ThemeObserver
    let hasBattery: Bool
    let hasTemperature: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("Preview")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Image(nsImage: TrayRenderer.image(for: TrayLayout.segments(
                    settings: store.settings,
                    snapshot: model.snapshot,
                    hasBattery: hasBattery,
                    hasTemperature: hasTemperature
                )))
                    .renderingMode(.template)
                    .foregroundStyle(theme.isDark ? Color.white : Color.black)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .frame(minHeight: NSStatusBar.system.thickness + 8)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(theme.isDark ? Color.black.opacity(0.68) : Color.white.opacity(0.84))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.primary.opacity(theme.isDark ? 0.14 : 0.12), lineWidth: 0.5)
            )

            Text(L("Shown in the menu bar · drag to reorder"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.top, 6)
            List {
                ForEach($store.settings.trayItems, id: \.metric) { $item in
                    TrayRow(item: $item, available: isAvailable(item.metric))
                }
                .onMove { source, destination in
                    store.settings.trayItems.move(fromOffsets: source, toOffset: destination)
                }
            }
            .listStyle(.inset(alternatesRowBackgrounds: false))
        }
        .padding()
    }

    private func isAvailable(_ metric: Metric) -> Bool {
        switch metric {
        case .battery: return hasBattery
        case .temperature: return hasTemperature
        default: return true
        }
    }
}

private struct TrayRow: View {
    @Binding var item: TrayItemConfig
    let available: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "line.3.horizontal").foregroundStyle(.tertiary)
            Toggle("", isOn: $item.enabled)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .disabled(!available)
            VStack(alignment: .leading, spacing: 1) {
                Text(displayName(item.metric))
                if !available {
                    Text(L("Not available on this Mac")).font(.caption2).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Picker("", selection: $item.style) {
                ForEach(TrayStyle.allCases, id: \.self) { style in
                    Text(styleName(style)).tag(style)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 230)
            .disabled(!available || !item.enabled)
        }
        .padding(.vertical, 2)
    }

    private func styleName(_ style: TrayStyle) -> String {
        switch style {
        case .stacked: return L("Text")
        case .graph: return L("Graph")
        case .inline: return L("Line")
        case .icon: return L("Icon")
        }
    }
}
