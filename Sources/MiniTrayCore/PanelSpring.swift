import Foundation

/// Critically damped spring matching macOS 27 Control Center's open/close transition
/// (`Spring(duration: 0.25, bounce: -0.027)`, clamped to critical damping: response 0.25 s,
/// `opacity = progress`, `scale = 1.01 - 0.01 * progress`).
public struct PanelSpring: Sendable, Equatable {
    public static let controlCenterResponse: Double = 0.25
    public static let reduceMotionResponse: Double = 0.12
    public static let hiddenScaleOffset: Double = 0.01

    public let response: Double
    public private(set) var value: Double
    public private(set) var velocity: Double
    public private(set) var target: Double

    public init(
        value: Double = 0,
        velocity: Double = 0,
        target: Double = 0,
        response: Double = controlCenterResponse
    ) {
        self.response = max(response, 0.01)
        self.value = value
        self.velocity = velocity
        self.target = target
    }

    public var isSettled: Bool {
        abs(value - target) < 0.002 && abs(velocity) < 0.02
    }

    public mutating func setTarget(_ newTarget: Double) {
        target = newTarget
    }

    /// Advances the spring by `dt` seconds using the exact closed-form critically damped solution:
    /// `x(t) = target + (x0 + (v0 + ω x0) t) e^(-ω t)`.
    /// Returns `true` while still animating, `false` once snapped to `target`.
    @discardableResult
    public mutating func advance(by dt: Double) -> Bool {
        guard dt > 0 else { return !isSettled }
        let step = min(dt, 0.1)
        let omega = (2.0 * Double.pi) / response
        let x0 = value - target
        let v0 = velocity
        let c = v0 + omega * x0
        let decay = exp(-omega * step)
        value = target + (x0 + c * step) * decay
        velocity = (v0 - omega * c * step) * decay

        if isSettled {
            value = target
            velocity = 0
            return false
        }
        return true
    }

    /// Clamped window opacity `[0, 1]` for the current transition progress.
    public var opacity: Double {
        min(max(value, 0), 1)
    }

    /// Scale factor (`1.01 → 1.0` on open, `1.0 → 1.01` on close), or `1.0` with Reduce Motion.
    public func scale(reduceMotion: Bool) -> Double {
        if reduceMotion { return 1.0 }
        return 1.0 + Self.hiddenScaleOffset * (1.0 - opacity)
    }
}
