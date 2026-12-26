import Foundation

/// Compact, fixed-style number formatting shared by the tray and the panel.
/// Values below 10 get one decimal (a trailing ".0" is dropped); larger values are integers.
public enum Format {
    public static let placeholder = "—"

    /// Network or disk throughput. Smallest unit is KB; decimal (1000) units.
    public static func rate(_ bytesPerSecond: Double, compact: Bool) -> String {
        let (number, unit) = scaled(bytesPerSecond / 1000, base: 1000, units: ["K", "M", "G", "T"])
        return compact ? "\(number)\(unit)" : "\(number) \(unit)B/s"
    }

    /// Byte size. `binary` uses 1024 steps (memory), otherwise 1000 (disk, like Finder).
    public static func bytes(_ bytes: UInt64, binary: Bool) -> String {
        let (number, unit) = scaled(Double(bytes), base: binary ? 1024 : 1000, units: ["B", "KB", "MB", "GB", "TB"])
        return "\(number) \(unit)"
    }

    /// Memory size in binary units (base 1024), keeping one decimal place for GB/TB values
    /// (e.g. `10.5 GB` instead of rounding to `11 GB` on 16 GB+ Macs) while dropping `.0`.
    public static func memory(_ bytes: UInt64, compact: Bool = false) -> String {
        let units = compact ? ["B", "K", "M", "G", "T"] : ["B", "KB", "MB", "GB", "TB"]
        var v = max(Double(bytes), 0)
        var index = 0
        while index < units.count - 1 {
            let keepDecimal = index >= 3
            let rounded = keepDecimal ? (v * 10).rounded() / 10 : number(v).1
            if rounded < 1000 { break }
            v /= 1024
            index += 1
        }
        let text: String
        if index >= 3 {
            let r = (v * 10).rounded() / 10
            text = r == r.rounded() ? "\(Int(r))" : String(format: "%.1f", r)
        } else {
            text = number(v).0
        }
        return compact ? "\(text)\(units[index])" : "\(text) \(units[index])"
    }

    public static func percent(_ fraction: Double) -> String {
        let clamped = min(max(fraction, 0), 1)
        return "\(Int((clamped * 100).rounded()))%"
    }

    public static func temperature(_ celsius: Double) -> String {
        "\(Int(celsius.rounded()))°"
    }

    public static func duration(minutes: Int) -> String {
        let m = max(minutes, 0)
        return String(format: "%d:%02d", m / 60, m % 60)
    }

    private static func scaled(_ value: Double, base: Double, units: [String]) -> (String, String) {
        var v = max(value, 0)
        var index = 0
        while true {
            let (text, rounded) = number(v)
            if rounded < 1000 || index == units.count - 1 {
                return (text, units[index])
            }
            v /= base
            index += 1
        }
    }

    private static func number(_ v: Double) -> (String, Double) {
        if v < 10 {
            let r = (v * 10).rounded() / 10
            if r == r.rounded() { return ("\(Int(r))", r) }
            return (String(format: "%.1f", r), r)
        }
        let r = v.rounded()
        return ("\(Int(r))", r)
    }
}
