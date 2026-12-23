import Foundation

@MainActor
public final class PomodoroEngine {
    public enum State: Equatable { case idle, focusing, paused, onBreak }
    public enum Alarm: Equatable { case focusEnded, breakEnded }

    public private(set) var state: State = .idle
    public private(set) var alarm: Alarm?
    public private(set) var deadline: Date?
    /// New durations apply from the next session, so changing them never cuts a running one short.
    public var focusMinutes: Int
    public var breakMinutes: Int

    private var pausedSeconds: TimeInterval = 0
    private let now: () -> Date

    public init(focusMinutes: Int, breakMinutes: Int, now: @escaping () -> Date = Date.init) {
        self.focusMinutes = focusMinutes
        self.breakMinutes = breakMinutes
        self.now = now
    }

    public var remaining: TimeInterval {
        switch state {
        case .idle: return TimeInterval(focusMinutes * 60)
        case .paused: return pausedSeconds
        case .focusing, .onBreak: return max(0, (deadline ?? now()).timeIntervalSince(now()))
        }
    }

    /// Starts a new focus session, ending a break early if one is running.
    public func startFocus() {
        alarm = nil
        state = .focusing
        deadline = now().addingTimeInterval(TimeInterval(focusMinutes * 60))
    }

    public func pause() {
        guard state == .focusing else { return }
        pausedSeconds = remaining
        state = .paused
        deadline = nil
    }

    public func resume() {
        guard state == .paused else { return }
        state = .focusing
        deadline = now().addingTimeInterval(pausedSeconds)
    }

    public func stop() {
        alarm = nil
        state = .idle
        deadline = nil
    }

    public func dismissAlarm() { alarm = nil }

    public func tick() {
        guard let deadline, now() >= deadline else { return }
        if state == .focusing {
            state = .onBreak
            alarm = .focusEnded
            self.deadline = now().addingTimeInterval(TimeInterval(breakMinutes * 60))
        } else if state == .onBreak {
            state = .idle
            alarm = .breakEnded
            self.deadline = nil
        }
    }
}
