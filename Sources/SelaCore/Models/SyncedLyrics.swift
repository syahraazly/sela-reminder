import Foundation

public struct SyncedLyrics: Equatable, Sendable {
    struct Line: Equatable, Sendable {
        let time: TimeInterval
        let text: String
    }

    let lines: [Line]

    /// Parses LRC text such as `[01:23.45] words`. Returns nil when no line has a timestamp.
    public init?(lrc: String) {
        var lines: [Line] = []
        for row in lrc.split(whereSeparator: \.isNewline) {
            var rest = row.trimmingPrefix(while: \.isWhitespace)
            var times: [TimeInterval] = []
            while rest.first == "[", let end = rest.firstIndex(of: "]"),
                  let time = Self.seconds(rest[rest.index(after: rest.startIndex)..<end]) {
                times.append(time)
                rest = rest[rest.index(after: end)...]
            }
            let text = rest.trimmingCharacters(in: .whitespaces)
            lines += times.map { Line(time: $0, text: text) }
        }
        guard !lines.isEmpty else { return nil }
        self.lines = lines.sorted { $0.time < $1.time }
    }

    var longestText: String { lines.map(\.text).max { $0.count < $1.count } ?? "" }

    func text(at position: TimeInterval) -> String {
        lines.last { $0.time <= position }?.text ?? ""
    }

    func nextChange(after position: TimeInterval) -> TimeInterval? {
        lines.first { $0.time > position }?.time
    }

    private static func seconds(_ tag: Substring) -> TimeInterval? {
        let parts = tag.split(separator: ":")
        guard parts.count == 2, let minutes = Int(parts[0]), let seconds = Double(parts[1]),
              minutes >= 0, seconds >= 0 else { return nil }
        return TimeInterval(minutes * 60) + seconds
    }
}
