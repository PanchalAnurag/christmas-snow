import Foundation

/// Decides when snow falls. Holds no clocks or timers: callers pass in the time and idle seconds.
public struct SnowStateMachine {
    public enum State: Equatable {
        case waiting
        /// `manual` snow was started from the menu and ignores user activity.
        case snowing(manual: Bool)
        /// No new flakes; the ones on screen are finishing their fall.
        case draining(until: TimeInterval)
    }

    public private(set) var state: State = .waiting
    private var lastIdle: TimeInterval = 0

    public init() {}

    /// - Parameters:
    ///   - enabled: false while automatic snow is paused; also ends automatic snow in progress.
    ///   - blocked: prevents automatic snow from starting, but does not end it.
    ///   - drainDuration: how long the slowest flake needs to leave the screen.
    public mutating func update(now: TimeInterval, idle: TimeInterval, threshold: TimeInterval,
                                enabled: Bool, blocked: Bool, drainDuration: TimeInterval) {
        defer { lastIdle = idle }
        let shouldStart = enabled && !blocked && idle >= threshold

        switch state {
        case .waiting:
            if shouldStart { state = .snowing(manual: false) }
        case .snowing(manual: true):
            break
        case .snowing(manual: false):
            // Idle time only ever goes down when there has been input.
            if !enabled || idle < lastIdle { state = .draining(until: now + drainDuration) }
        case .draining(let until):
            if shouldStart {
                state = .snowing(manual: false)
            } else if now >= until {
                state = .waiting
            }
        }
    }

    public mutating func startManually() { state = .snowing(manual: true) }

    public mutating func stop(now: TimeInterval, drainDuration: TimeInterval) {
        if case .snowing = state { state = .draining(until: now + drainDuration) }
    }

    /// Drops straight to waiting, for when nobody can see the screen.
    public mutating func reset() { state = .waiting }
}
