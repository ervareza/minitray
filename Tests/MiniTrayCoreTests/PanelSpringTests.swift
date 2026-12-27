import Testing
@testable import MiniTrayCore

@Test func openCurveMatchesControlCenterTimingWithoutOvershoot() {
    var spring = PanelSpring(value: 0, velocity: 0, target: 1)
    var previous = 0.0
    var elapsed = 0.0
    let dt = 1.0 / 60.0
    var at150ms = 0.0
    var at190ms = 0.0

    while spring.advance(by: dt) {
        elapsed += dt
        #expect(spring.value >= previous - 1e-9)
        #expect(spring.value <= 1.0 + 1e-9)
        previous = spring.value
        if abs(elapsed - 0.15) < dt * 0.6 { at150ms = spring.value }
        if abs(elapsed - 0.19) < dt * 0.6 { at190ms = spring.value }
        if elapsed > 2.0 { break }
    }

    #expect(spring.value == 1.0)
    #expect(spring.velocity == 0.0)
    // Control Center macOS 27 measured: ~89% at 0.15 s, ~95% at 0.19 s, settled ~0.35-0.40 s.
    #expect(abs(at150ms - 0.89) < 0.04)
    #expect(abs(at190ms - 0.95) < 0.03)
    #expect(elapsed > 0.25 && elapsed < 0.45)
}

@Test func closeCurveReachesVisualZeroQuickly() {
    var spring = PanelSpring(value: 1, velocity: 0, target: 0)
    for _ in 0..<12 { // 200 ms
        spring.advance(by: 1.0 / 60.0)
    }
    // Control Center macOS 27 close fades out in ~0.17-0.20 s (< 5% remaining).
    #expect(spring.opacity < 0.05)
    #expect(spring.scale(reduceMotion: false) > 1.009)
}

@Test func scaleAndReduceMotionMapping() {
    let hidden = PanelSpring(value: 0, velocity: 0, target: 1)
    #expect(abs(hidden.opacity - 0.0) < 1e-9)
    #expect(abs(hidden.scale(reduceMotion: false) - 1.01) < 1e-9)
    #expect(abs(hidden.scale(reduceMotion: true) - 1.0) < 1e-9)

    let open = PanelSpring(value: 1, velocity: 0, target: 1)
    #expect(abs(open.opacity - 1.0) < 1e-9)
    #expect(abs(open.scale(reduceMotion: false) - 1.0) < 1e-9)
    #expect(abs(open.scale(reduceMotion: true) - 1.0) < 1e-9)
}

@Test func interruptibleMidFlightReversalIsContinuous() {
    var spring = PanelSpring(value: 0, velocity: 0, target: 1)
    for _ in 0..<5 { // ~83 ms into open
        spring.advance(by: 1.0 / 60.0)
    }
    let valueBeforeReverse = spring.value
    let velocityBeforeReverse = spring.velocity
    #expect(valueBeforeReverse > 0.3)
    #expect(velocityBeforeReverse > 0)

    spring.setTarget(0)
    #expect(spring.value == valueBeforeReverse)
    #expect(spring.velocity == velocityBeforeReverse)

    var steps = 0
    while spring.advance(by: 1.0 / 60.0) {
        steps += 1
        if steps > 120 { break }
    }
    #expect(steps <= 120)
    #expect(spring.value == 0.0)
    #expect(spring.velocity == 0.0)
}

@Test func reduceMotionSettlesWithin220ms() {
    var spring = PanelSpring(value: 0, velocity: 0, target: 1, response: PanelSpring.reduceMotionResponse)
    var elapsed = 0.0
    while spring.advance(by: 1.0 / 60.0) {
        elapsed += 1.0 / 60.0
        #expect(spring.scale(reduceMotion: true) == 1.0)
    }
    #expect(elapsed <= 0.22)
    #expect(spring.value == 1.0)
}
