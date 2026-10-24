import Testing
@testable import MiniTrayCore

@Test func rateFormatting() {
    #expect(Format.rate(0, compact: false) == "0 KB/s")
    #expect(Format.rate(512, compact: false) == "0.5 KB/s")
    #expect(Format.rate(12_000, compact: false) == "12 KB/s")
    #expect(Format.rate(9_960, compact: false) == "10 KB/s")
    #expect(Format.rate(1_000_000, compact: false) == "1 MB/s")
    #expect(Format.rate(1_400_000, compact: false) == "1.4 MB/s")
    #expect(Format.rate(120_000_000, compact: false) == "120 MB/s")
    #expect(Format.rate(1_200_000_000, compact: false) == "1.2 GB/s")
    #expect(Format.rate(12_000, compact: true) == "12K")
    #expect(Format.rate(1_400_000, compact: true) == "1.4M")
    #expect(Format.rate(1_200_000_000, compact: true) == "1.2G")
}

@Test func bytesFormatting() {
    #expect(Format.bytes(114_000_000_000, binary: false) == "114 GB")
    #expect(Format.bytes(640_000_000, binary: false) == "640 MB")
    #expect(Format.bytes(8_589_934_592, binary: true) == "8 GB")
    #expect(Format.bytes(5_261_334_938, binary: true) == "4.9 GB")
}

@Test func percentClamps() {
    #expect(Format.percent(0.123) == "12%")
    #expect(Format.percent(1.2) == "100%")
    #expect(Format.percent(-0.1) == "0%")
}

@Test func temperatureAndDuration() {
    #expect(Format.temperature(41.4) == "41°")
    #expect(Format.duration(minutes: 276) == "4:36")
    #expect(Format.duration(minutes: 5) == "0:05")
}
