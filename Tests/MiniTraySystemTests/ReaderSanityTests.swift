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
