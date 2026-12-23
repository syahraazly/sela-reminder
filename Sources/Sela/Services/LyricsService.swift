import Foundation
import SelaCore

/// Finds time-synced lyrics on LRCLIB, a free public database. Only the song details are sent.
@MainActor
final class LyricsService {
    private struct Entry: Decodable, Sendable {
        let duration: Double?
        let syncedLyrics: String?
    }

    var onResult: ((LyricsResult, _ trackID: String) -> Void)?
    private var task: Task<Void, Never>?

    func fetch(_ playback: SpotifyPlayback) {
        task?.cancel()
        task = Task { [weak self] in
            let result = await Self.lookUp(playback)
            guard !Task.isCancelled else { return }
            self?.onResult?(result, playback.trackID)
        }
    }

    func cancel() { task?.cancel() }

    private nonisolated static func lookUp(_ playback: SpotifyPlayback) async -> LyricsResult {
        let song = [URLQueryItem(name: "track_name", value: playback.title),
                    URLQueryItem(name: "artist_name", value: playback.artist)]
        let details = [URLQueryItem(name: "album_name", value: playback.album),
                       URLQueryItem(name: "duration", value: String(Int(playback.duration.rounded())))]
        do {
            if let data = try await request("get", song + details),
               let lyrics = lyrics(try JSONDecoder().decode(Entry.self, from: data)) { return .found(lyrics) }
            // The exact match depends on the album; other releases are fine if the length agrees.
            guard let data = try await request("search", song) else { return .unavailable }
            let match = try JSONDecoder().decode([Entry].self, from: data).lazy
                .filter { abs(($0.duration ?? 0) - playback.duration) <= 3 }
                .compactMap(lyrics).first
            return match.map { .found($0) } ?? .unavailable
        } catch { return .failed }
    }

    private nonisolated static func lyrics(_ entry: Entry) -> SyncedLyrics? {
        entry.syncedLyrics.flatMap { SyncedLyrics(lrc: $0) }
    }

    /// Returns nil when LRCLIB does not have the song.
    private nonisolated static func request(_ path: String, _ query: [URLQueryItem]) async throws -> Data? {
        guard var components = URLComponents(string: "https://lrclib.net/api/\(path)") else { return nil }
        components.queryItems = query
        // URLComponents leaves "+" as is, but servers read it as a space.
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        guard let url = components.url else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("Sela", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        switch (response as? HTTPURLResponse)?.statusCode {
        case 200: return data
        case 404: return nil
        default: throw URLError(.badServerResponse)
        }
    }
}
