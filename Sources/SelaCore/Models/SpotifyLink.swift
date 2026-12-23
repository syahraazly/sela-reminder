import Foundation

public enum SpotifyLink {
    private static let kinds: Set<String> = ["track", "album", "playlist", "artist", "show", "episode"]

    /// Converts a share link or `spotify:` URI to a URI. Returns nil for anything else.
    public static func uri(from text: String) -> String? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var parts: [String]
        if text.hasPrefix("spotify:") {
            parts = text.split(separator: ":", omittingEmptySubsequences: false).dropFirst().map(String.init)
        } else {
            guard let url = URLComponents(string: text.contains("://") ? text : "https://\(text)"),
                  ["https", "http"].contains(url.scheme), url.host == "open.spotify.com" else { return nil }
            parts = url.path.split(separator: "/").map(String.init)
            if parts.first?.hasPrefix("intl-") == true { parts.removeFirst() }
        }
        guard parts.count == 2, kinds.contains(parts[0]), !parts[1].isEmpty,
              parts[1].allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { return nil }
        return "spotify:\(parts[0]):\(parts[1])"
    }
}
