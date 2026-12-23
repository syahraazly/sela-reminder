import Foundation

public struct PomodoroViewState {
    public static let focusPresets = [15, 25, 45, 60]
    public static let breakPresets = [5, 10, 15, 20]

    public let countdown: String
    public let caption: String
    public let status: String
    public let primaryTitle: String
    public let canStop: Bool
    public let focusMinutes: Int
    public let breakMinutes: Int
    public let musicEnabled: Bool
    public let linkInput: String
    public let hint: String
    public let hasError: Bool
}

@MainActor
public final class PomodoroViewModel {
    public var onChange: (() -> Void)?
    public var onRequestSettings: (() -> Void)?
    /// Receives the URI to start, or nil to resume whatever Spotify last played.
    public var onPlayMusic: ((_ uri: String?) -> Void)?
    public var onPauseMusic: (() -> Void)?
    public var onStartAlarm: (() -> Void)?
    public var onStopAlarm: (() -> Void)?

    private let engine: PomodoroEngine
    private let preferences: any PomodoroPreferencesStore
    private var linkInput: String
    private var linkError: String?
    private(set) var musicError: String?
    private(set) var nowPlaying: String?
    private var startedURI: String?

    public init(preferences: any PomodoroPreferencesStore, now: @escaping () -> Date = Date.init) {
        self.preferences = preferences
        engine = PomodoroEngine(focusMinutes: preferences.focusMinutes, breakMinutes: preferences.breakMinutes, now: now)
        linkInput = preferences.spotifyLink
    }

    public var state: PomodoroEngine.State { engine.state }
    public var alarm: PomodoroEngine.Alarm? { engine.alarm }
    public var remaining: TimeInterval { engine.remaining }
    public var isActive: Bool { engine.state != .idle || engine.alarm != nil }

    var isMusicPlaying: Bool {
        nowPlaying != nil || (preferences.musicEnabled && engine.state == .focusing)
    }

    public var primaryTitle: String {
        switch engine.state {
        case .idle: return "Mulai fokus"
        case .focusing: return "Jeda fokus"
        case .paused: return "Lanjutkan fokus"
        case .onBreak: return "Lewati break"
        }
    }

    public var settings: PomodoroViewState {
        let caption: String
        let status: String
        switch engine.state {
        case .idle:
            caption = engine.alarm == .breakEnded ? "Break selesai" : "Sesi fokus"
            status = "Fokus \(engine.focusMinutes) menit, lalu break \(engine.breakMinutes) menit"
        case .focusing:
            caption = "Fokus"
            status = musicStatus ?? "Break \(engine.breakMinutes) menit setelah ini"
        case .paused:
            caption = "Fokus dijeda"
            status = "Lanjutkan saat kamu kembali"
        case .onBreak:
            caption = "Break"
            status = "Istirahat dulu sebentar"
        }
        return PomodoroViewState(
            countdown: formatCountdown(engine.remaining), caption: caption, status: status,
            primaryTitle: primaryTitle, canStop: isActive,
            focusMinutes: engine.focusMinutes, breakMinutes: engine.breakMinutes,
            musicEnabled: preferences.musicEnabled, linkInput: linkInput,
            hint: linkError ?? musicError ?? "Kosongkan untuk memutar lagu terakhir.",
            hasError: linkError != nil || musicError != nil
        )
    }

    /// The song title is left out when the music strip already shows it.
    func island(isExpanded: Bool, showsTitle: Bool) -> IslandViewState {
        var state = islandText(isExpanded: isExpanded, showsTitle: showsTitle)
        state.isCountdownHeading = engine.alarm == nil
        if state.isExpanded { state.goldfish = engine.state == .paused ? .still : .swimming }
        return state
    }

    private func islandText(isExpanded: Bool, showsTitle: Bool) -> IslandViewState {
        let countdown = formatCountdown(engine.remaining)
        switch (engine.alarm, engine.state) {
        case (.focusEnded, _):
            return IslandViewState(isExpanded: true, compactTitle: "Break", heading: "Waktunya break.",
                                   subtitle: musicError ?? "Sisa break \(countdown).",
                                   primaryTitle: "Matikan alarm", secondaryTitle: "Lewati break")
        case (.breakEnded, _):
            return IslandViewState(isExpanded: true, compactTitle: "Selesai", heading: "Break selesai.",
                                   subtitle: "Fokus lagi \(engine.focusMinutes) menit?",
                                   primaryTitle: "Mulai fokus", secondaryTitle: "Selesai")
        case (nil, .onBreak):
            return IslandViewState(isExpanded: isExpanded, compactTitle: countdown, heading: countdown,
                                   subtitle: "Break. Istirahat dulu sebentar.",
                                   primaryTitle: primaryTitle, secondaryTitle: "Hentikan")
        case (nil, .paused):
            return IslandViewState(isExpanded: isExpanded, compactTitle: "Dijeda", heading: countdown,
                                   subtitle: "Fokus dijeda. Lanjutkan saat kamu kembali.",
                                   primaryTitle: primaryTitle, secondaryTitle: "Hentikan")
        case (nil, .focusing), (nil, .idle):
            return IslandViewState(isExpanded: isExpanded, compactTitle: countdown, heading: countdown,
                                   subtitle: (showsTitle ? musicStatus : musicError) ?? "Fokus, lalu break \(engine.breakMinutes) menit.",
                                   primaryTitle: primaryTitle, secondaryTitle: "Hentikan")
        }
    }

    private var musicStatus: String? {
        guard preferences.musicEnabled else { return nil }
        return musicError ?? nowPlaying.map { "♪ \($0)" }
    }

    public func performPrimaryAction() {
        switch engine.state {
        case .focusing: apply { engine.pause() }
        case .paused: apply { engine.resume() }
        case .idle, .onBreak: startFocus()
        }
    }

    public func startFocus() {
        guard commitLink() else { onRequestSettings?(); return }
        apply { engine.startFocus() }
    }

    public func stop() {
        apply { engine.stop() }
        startedURI = nil
    }

    public func dismissAlarm() {
        if engine.alarm == .breakEnded { stop() } else { apply { engine.dismissAlarm() } }
    }

    public func tick() {
        guard isActive else { return }
        apply { engine.tick() }
    }

    /// Time asleep is not focus time, so the session waits for the user to resume it.
    public func prepareForSleep() { apply { engine.pause() } }

    public func selectFocus(minutes: Int) {
        preferences.focusMinutes = minutes
        engine.focusMinutes = minutes
        onChange?()
    }

    public func selectBreak(minutes: Int) {
        preferences.breakMinutes = minutes
        engine.breakMinutes = minutes
        onChange?()
    }

    public func setMusicEnabled(_ enabled: Bool) {
        guard enabled != preferences.musicEnabled else { return }
        preferences.musicEnabled = enabled
        musicError = nil
        if engine.state == .focusing {
            if enabled { playMusic() } else { onPauseMusic?() }
        }
        onChange?()
    }

    public func updateLinkInput(_ text: String) { linkInput = text }

    @discardableResult
    public func commitLink() -> Bool {
        let text = linkInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.isEmpty || SpotifyLink.uri(from: text) != nil else {
            linkError = "Link belum dikenali. Salin dari Spotify lewat Share, lalu Copy link."
            onChange?()
            return false
        }
        linkError = nil
        linkInput = text
        if text != preferences.spotifyLink {
            preferences.spotifyLink = text
            if !text.isEmpty {
                let wasEnabled = preferences.musicEnabled
                preferences.musicEnabled = true
                if engine.state == .focusing, !wasEnabled || SpotifyLink.uri(from: text) != startedURI { playMusic() }
            }
        }
        onChange?()
        return true
    }

    public func updateNowPlaying(_ track: String?) {
        nowPlaying = track
        onChange?()
    }

    public func updateMusicError(_ message: String?) {
        musicError = message
        if message != nil { startedURI = nil }
        onChange?()
    }

    /// Runs an engine change, then moves music and alarm to match the resulting state.
    private func apply(_ change: () -> Void) {
        let wasFocusing = engine.state == .focusing
        let previousAlarm = engine.alarm
        change()
        let isFocusing = engine.state == .focusing
        if isFocusing != wasFocusing, preferences.musicEnabled {
            if isFocusing { playMusic() } else { onPauseMusic?() }
        }
        if engine.alarm != previousAlarm {
            if engine.alarm == nil { onStopAlarm?() } else { onStartAlarm?() }
        }
        onChange?()
    }

    /// Resumes a link that is already playing this session, so a playlist does not restart after every break.
    private func playMusic() {
        let uri = SpotifyLink.uri(from: preferences.spotifyLink)
        onPlayMusic?(uri == startedURI ? nil : uri)
        startedURI = uri
    }
}
