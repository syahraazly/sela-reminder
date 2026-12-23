import Foundation

@MainActor
public protocol PomodoroPreferencesStore: AnyObject {
    var focusMinutes: Int { get set }
    var breakMinutes: Int { get set }
    var musicEnabled: Bool { get set }
    var spotifyLink: String { get set }
}

@MainActor
public final class UserDefaultsPomodoroPreferences: PomodoroPreferencesStore {
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    public var focusMinutes: Int {
        get { minutes("pomodoroFocusMinutes", default: 25) }
        set { defaults.set(newValue, forKey: "pomodoroFocusMinutes") }
    }

    public var breakMinutes: Int {
        get { minutes("pomodoroBreakMinutes", default: 5) }
        set { defaults.set(newValue, forKey: "pomodoroBreakMinutes") }
    }

    public var musicEnabled: Bool {
        get { defaults.bool(forKey: "pomodoroMusicEnabled") }
        set { defaults.set(newValue, forKey: "pomodoroMusicEnabled") }
    }

    public var spotifyLink: String {
        get { defaults.string(forKey: "pomodoroSpotifyLink") ?? "" }
        set { defaults.set(newValue, forKey: "pomodoroSpotifyLink") }
    }

    private func minutes(_ key: String, default fallback: Int) -> Int {
        guard let value = defaults.object(forKey: key) as? Int, (1...180).contains(value) else { return fallback }
        return value
    }
}
