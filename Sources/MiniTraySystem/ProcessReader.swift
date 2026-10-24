import Darwin
import Foundation

/// Heaviest apps, including system processes, via `/bin/ps`. Only used while the panel is open:
/// without admin rights the process APIs cannot read processes owned by other users.
public final class ProcessReader {
    private typealias ResponsiblePID = @convention(c) (pid_t) -> pid_t

    private let responsible: ResponsiblePID? = {
        guard let pointer = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid") else {
            return nil
        }
        return unsafeBitCast(pointer, to: ResponsiblePID.self)
    }()

    public init() {}

    public func topApps(limit: Int) -> [AppUsage] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-axo", "pid=,pcpu=,rss=,comm="]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return []
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0, let output = String(data: data, encoding: .utf8) else { return [] }

        let responsible = self.responsible
        return ProcessList.topApps(rows: ProcessList.parse(output), responsiblePID: { pid in
            guard let owner = responsible?(pid), owner > 0 else { return nil }
            return owner
        }, limit: limit)
    }
}
