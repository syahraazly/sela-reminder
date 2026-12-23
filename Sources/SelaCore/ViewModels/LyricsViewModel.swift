import Foundation

public struct SpotifyPlayback: Equatable, Sendable {
    public let trackID: String
    public let title: String
    public let artist: String
    public let album: String
    public let duration: TimeInterval
    public let position: TimeInterval

    public init(trackID: String, title: String, artist: String, album: String,
                duration: TimeInterval, position: TimeInterval) {
        self.trackID = trackID
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
        self.position = position
    }
}

public enum LyricsResult: Sendable {
    case found(SyncedLyrics)
    case unavailable
    case failed
}

@MainActor
public final class LyricsViewModel {
    public var onChange: (() -> Void)?
    public var onFetch: ((SpotifyPlayback) -> Void)?

    private let preferences: any IslandPreferencesStore
    private let now: () -> Date
    private var playback: SpotifyPlayback?
    private var receivedAt = Date.distantPast
    /// The track that `result` belongs to; a nil result means it is still loading.
    private var requestedTrackID: String?
    private var result: LyricsResult?
    private var playbackError: String?

    public init(preferences: any IslandPreferencesStore, now: @escaping () -> Date = Date.init) {
        self.preferences = preferences
        self.now = now
    }

    public var isEnabled: Bool { preferences.lyricsEnabled }

    var isMusicPlaying: Bool { playback != nil }
    var trackTitle: String? { playback.map { "\($0.title) · \($0.artist)" } }

    /// The line being sung, "♪" between lines, or nil when there is nothing to show.
    public var currentLine: String? {
        guard isEnabled, playback != nil, case .found(let lyrics) = result else { return nil }
        let text = lyrics.text(at: position)
        return text.isEmpty ? "♪" : text
    }

    public var longestLine: String {
        guard case .found(let lyrics) = result else { return "" }
        return lyrics.longestText
    }

    public var secondsUntilNextLine: TimeInterval? {
        guard isEnabled, playback != nil, case .found(let lyrics) = result else { return nil }
        let position = position
        return lyrics.nextChange(after: position).map { $0 - position }
    }

    public var status: String {
        guard isEnabled else { return "" }
        if let playbackError { return playbackError }
        guard playback != nil else { return "Putar lagu di Spotify" }
        switch result {
        case nil: return "Mencari lirik…"
        case .found: return "Lirik ditemukan"
        case .unavailable: return "Lirik tidak tersedia"
        case .failed: return "Lirik gagal dimuat"
        }
    }

    public func setEnabled(_ enabled: Bool) {
        guard enabled != preferences.lyricsEnabled else { return }
        preferences.lyricsEnabled = enabled
        playback = nil
        playbackError = nil
        requestedTrackID = nil
        result = nil
        onChange?()
    }

    /// Nil means Spotify is closed, paused, or could not be read.
    public func updatePlayback(_ playback: SpotifyPlayback?, error: String? = nil) {
        guard isEnabled else { return }
        self.playback = playback
        playbackError = error
        receivedAt = now()
        if let playback, playback.trackID != requestedTrackID {
            requestedTrackID = playback.trackID
            if playback.trackID.hasPrefix("spotify:track:") {
                result = nil
                onFetch?(playback)
            } else { result = .unavailable }
        }
        onChange?()
    }

    public func receive(_ result: LyricsResult, trackID: String) {
        guard isEnabled, trackID == requestedTrackID else { return }
        self.result = result
        onChange?()
    }

    private var position: TimeInterval {
        (playback?.position ?? 0) + now().timeIntervalSince(receivedAt)
    }
}
