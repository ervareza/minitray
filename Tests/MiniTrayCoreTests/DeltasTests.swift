import Foundation
import Testing
@testable import MiniTrayCore

private func jakarta() -> Calendar {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "Asia/Jakarta")!
    return cal
}

private func date(_ iso: String) -> Date {
    ISO8601DateFormatter().date(from: iso)!
}

@Test func counterFirstSampleIsNil() {
    var d = CounterDelta()
    #expect(d.rate(current: 1000, at: 0) == nil)
    #expect(d.rate(current: 3000, at: 2) == 1000)
}

@Test func counterResetYieldsZero() {
    var d = CounterDelta()
    _ = d.rate(current: 5000, at: 0)
    #expect(d.rate(current: 100, at: 2) == 0)
    #expect(d.rate(current: 300, at: 4) == 100)
}

@Test func counterZeroElapsedYieldsZero() {
    var d = CounterDelta()
    _ = d.rate(current: 10, at: 5)
    #expect(d.rate(current: 20, at: 5) == 0)
}

@Test func cpuUsageFromTicks() {
    let a = CPUTicks(user: 100, system: 50, idle: 850, nice: 0)
    let b = CPUTicks(user: 130, system: 70, idle: 900, nice: 0)
    #expect(CPUUsage.usage(previous: a, current: b) == 0.5)
    #expect(CPUUsage.usage(previous: b, current: b) == 0)
    #expect(CPUUsage.usage(previous: b, current: a) == 0)
}

@Test func dailyTotalResetsOnNewDay() {
    var t = DailyTotal()
    t.add(500, now: date("2026-10-24T16:59:00Z"), calendar: jakarta())
    #expect(t.day == "2026-10-24" && t.bytes == 500)
    t.add(200, now: date("2026-10-24T17:01:00Z"), calendar: jakarta())
    #expect(t.day == "2026-10-25" && t.bytes == 200)
}

@Test func dailyTotalLoadedFromYesterdayResets() {
    var t = DailyTotal(day: "2026-10-20", bytes: 9_000)
    t.add(1, now: date("2026-10-24T03:00:00Z"), calendar: jakarta())
    #expect(t.bytes == 1)
}

@Test func ringBufferKeepsLatest() {
    var r = RingBuffer<Int>(capacity: 3)
    (1...5).forEach { r.append($0) }
    #expect(r.elements == [3, 4, 5])
}

@Test func throttledReusesValueWithinInterval() {
    var calls = 0
    var t = Throttled<Int>(every: 30)
    #expect(t.value(at: 0) { calls += 1; return calls } == 1)
    #expect(t.value(at: 29) { calls += 1; return calls } == 1)
    #expect(t.value(at: 30) { calls += 1; return calls } == 2)
    #expect(t.value(at: 5) { calls += 1; return calls } == 3)   // clock went backwards
}
