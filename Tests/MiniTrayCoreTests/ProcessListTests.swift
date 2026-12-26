import Testing
@testable import MiniTrayCore

private let sample = """
 5194 152.9 1082208 /Applications/RobloxStudio.app/Contents/MacOS/RobloxStudio
 5716  44.9  268832 /Applications/Claude.app/Contents/Frameworks/Claude Helper (Renderer).app/Contents/MacOS/Claude Helper (Renderer)
 5572   2.0   77136 /Applications/Claude.app/Contents/MacOS/Claude
  606  21.6   28816 /System/Library/PrivateFrameworks/SkyLight.framework/Resources/WindowServer
    0  10.0    8000 kernel_task
  700   5.0   50000 /System/Library/Frameworks/WebKit.framework/Versions/A/XPCServices/com.apple.WebKit.WebContent.xpc/Contents/MacOS/com.apple.WebKit.WebContent
  650   1.0   90000 /Applications/Safari.app/Contents/MacOS/Safari
garbage line
"""

@Test func parsesPathsWithSpaces() {
    let rows = ProcessList.parse(sample)
    #expect(rows.count == 7)
    #expect(rows[1] == PSRow(pid: 5716, cpuPercent: 44.9, rssKB: 268832,
        path: "/Applications/Claude.app/Contents/Frameworks/Claude Helper (Renderer).app/Contents/MacOS/Claude Helper (Renderer)"))
}

@Test func appNameUsesOutermostBundle() {
    #expect(ProcessList.appName(forPath: "/Applications/Claude.app/Contents/Frameworks/Claude Helper (Renderer).app/Contents/MacOS/Claude Helper (Renderer)") == "Claude")
    #expect(ProcessList.appName(forPath: "/System/Library/PrivateFrameworks/SkyLight.framework/Resources/WindowServer") == "WindowServer")
    #expect(ProcessList.appName(forPath: "kernel_task") == "kernel_task")
}

@Test func groupsHelpersAndWebKitByApp() {
    let rows = ProcessList.parse(sample)
    let apps = ProcessList.topApps(rows: rows, responsiblePID: { $0 == 700 ? 650 : nil }, limit: 5)
    #expect(apps.map(\.name) == ["RobloxStudio", "Claude", "WindowServer", "kernel_task", "Safari"])
    #expect(apps[1].cpuPercent == 46.9)
    #expect(apps[1].memoryBytes == (268832 + 77136) * 1024)
    #expect(apps[4].cpuPercent == 6.0)
}

@Test func unknownResponsibleFallsBackToProcessName() {
    let rows = ProcessList.parse(sample)
    let apps = ProcessList.topApps(rows: rows, responsiblePID: { _ in nil }, limit: 10)
    #expect(apps.contains { $0.name == "com.apple.WebKit.WebContent" })
}

@Test func prefersPhysicalFootprintWhenAvailable() {
    let rows = ProcessList.parse(sample)
    let footprints: [Int32: UInt64] = [5716: 120_000_000, 5572: 40_000_000]
    let apps = ProcessList.topApps(
        rows: rows,
        responsiblePID: { _ in nil },
        memoryBytes: { footprints[$0] },
        limit: 10
    )
    let claude = apps.first { $0.name == "Claude" }
    let windowServer = apps.first { $0.name == "WindowServer" }
    #expect(claude?.memoryBytes == 160_000_000)
    #expect(windowServer?.memoryBytes == 28816 * 1024)
}
