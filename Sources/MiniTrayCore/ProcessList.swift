import Foundation

/// One line of `ps -axo pid=,pcpu=,rss=,comm=`.
public struct PSRow: Equatable, Sendable {
    public var pid: Int32
    public var cpuPercent: Double
    public var rssKB: UInt64
    public var path: String

    public init(pid: Int32, cpuPercent: Double, rssKB: UInt64, path: String) {
        self.pid = pid
        self.cpuPercent = cpuPercent
        self.rssKB = rssKB
        self.path = path
    }
}

public enum ProcessList {
    /// Lines that do not start with three numeric fields are skipped; the rest of the line,
    /// spaces included, is the executable path.
    public static func parse(_ output: String) -> [PSRow] {
        output.split(separator: "\n").compactMap { line in
            var rest = line.drop { $0 == " " }
            var fields: [Substring] = []
            for _ in 0..<3 {
                guard let end = rest.firstIndex(of: " ") else { return nil }
                fields.append(rest[..<end])
                rest = rest[end...].drop { $0 == " " }
            }
            guard let pid = Int32(fields[0]), let cpu = Double(fields[1]), let rss = UInt64(fields[2]), !rest.isEmpty else {
                return nil
            }
            return PSRow(pid: pid, cpuPercent: cpu, rssKB: rss, path: String(rest))
        }
    }

    /// Outermost `.app` bundle name, otherwise the last path component.
    public static func appName(forPath path: String) -> String {
        let components = path.split(separator: "/")
        if let bundle = components.first(where: { $0.hasSuffix(".app") }) {
            return String(bundle.dropLast(4))
        }
        return components.last.map(String.init) ?? path
    }

    /// Groups processes per app (helpers by bundle path, XPC services such as WebKit by their
    /// responsible process) and returns the heaviest by CPU, then memory.
    /// `memoryBytes` may return a process's physical memory footprint (as shown by Activity Monitor);
    /// when nil, falls back to `rssKB * 1024`.
    public static func topApps(rows: [PSRow],
                               responsiblePID: (Int32) -> Int32?,
                               memoryBytes: (Int32) -> UInt64? = { _ in nil },
                               limit: Int) -> [AppUsage] {
        let byPID = Dictionary(rows.map { ($0.pid, $0) }, uniquingKeysWith: { first, _ in first })
        var totals: [String: (cpu: Double, memory: UInt64)] = [:]
        for row in rows {
            var owner = row
            if let responsible = responsiblePID(row.pid), responsible > 1, responsible != row.pid, let parent = byPID[responsible] {
                owner = parent
            }
            let name = appName(forPath: owner.path)
            let memory = memoryBytes(row.pid) ?? (row.rssKB * 1024)
            let current = totals[name] ?? (0, 0)
            totals[name] = (current.cpu + row.cpuPercent, current.memory + memory)
        }
        return totals
            .map { AppUsage(name: $0.key, cpuPercent: ($0.value.cpu * 10).rounded() / 10, memoryBytes: $0.value.memory) }
            .sorted { a, b in
                if a.cpuPercent != b.cpuPercent { return a.cpuPercent > b.cpuPercent }
                if a.memoryBytes != b.memoryBytes { return a.memoryBytes > b.memoryBytes }
                return a.name < b.name
            }
            .prefix(max(limit, 0))
            .map { $0 }
    }
}
