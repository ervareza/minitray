import Foundation
import Testing
@testable import MiniTraySystem

@Test func cpuReaderGivesFractionOnSecondCall() throws {
    let r = CPUReader()
    _ = r.sample()
    Thread.sleep(forTimeInterval: 0.2)
    let s = try #require(r.sample())
    #expect((0...1).contains(s.usage))
    #expect(s.perCore.count == ProcessInfo.processInfo.activeProcessorCount)
}

@Test func memoryReaderMatchesPhysicalMemory() throws {
    let s = try #require(MemoryReader().sample())
    #expect(s.totalBytes == ProcessInfo.processInfo.physicalMemory)
    #expect(s.usedBytes > 0 && s.usedBytes <= s.totalBytes)
    #expect(s.appBytes > 0 && s.wiredBytes > 0)
    #expect(s.usedBytes == min(s.appBytes + s.wiredBytes + s.compressedBytes, s.totalBytes))
}

@Test func networkReaderNeverNegative() {
    let r = NetworkReader()
    _ = r.sample(at: 0)
    Thread.sleep(forTimeInterval: 0.2)
    if let s = r.sample(at: 0.2)?.sample {
        #expect(s.downBytesPerSecond >= 0 && s.upBytesPerSecond >= 0)
    }
}

@Test func diskReaderReportsRootVolume() throws {
    let r = DiskReader()
    _ = r.sample(at: 0)
    let s = try #require(r.sample(at: 1))
    #expect(s.freeBytes > 0 && s.freeBytes < s.totalBytes)
    #expect(s.readBytesPerSecond >= 0 && s.writeBytesPerSecond >= 0)
}

@Test func batteryReaderIsSaneWhenPresent() {
    guard let b = BatteryReader().sample() else { return }
    #expect((0...100).contains(b.percent))
    if let h = b.healthPercent { #expect((1...150).contains(h)) }
}

@Test func temperatureIsPlausibleWhenReadable() {
    guard let c = TemperatureReader().celsius() else { return }
    #expect((1...150).contains(c))
}

@Test func processReaderSeesSystemProcesses() {
    let apps = ProcessReader().topApps(limit: 500)
    #expect(apps.contains { $0.name == "WindowServer" || $0.name == "kernel_task" || $0.name == "launchd" })
}

@Test func networkReaderReportsFromSecondCall() {
    let r = NetworkReader()
    let first = r.sample(at: 0)
    if let first, first.sample.interfaceName == nil { return }   // no network on this machine
    #expect(r.sample(at: 1) != nil)
    #expect(r.sample(at: 2) != nil)
}
