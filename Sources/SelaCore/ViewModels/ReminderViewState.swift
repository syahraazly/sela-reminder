public struct SettingsViewState {
    public static let presetMinutes = [15, 30, 45, 60]
    public static let reminderOptions = ReminderKind.allCases.map {
        ReminderKindOption(kind: $0, title: ReminderContent(kind: $0).name)
    }

    public let countdown: String
    public let caption: String
    public let status: String
    public let primaryTitle: String
    public let selectedInterval: Int
    public let intervalInput: String
    public let isEditingInterval: Bool
    public let hint: String
    public let hasInputError: Bool
    public let soundEnabled: Bool
    public let selectedReminderKind: ReminderKind
}

public struct ReminderKindOption: Sendable {
    public let kind: ReminderKind
    public let title: String
}

public struct IslandViewState {
    public enum Goldfish { case hidden, still, swimming }

    public var isExpanded: Bool
    public let compactTitle: String
    public let heading: String
    public let subtitle: String
    public let primaryTitle: String
    public let secondaryTitle: String
    /// The heading is only a countdown, so it can be shown large with fixed-width digits.
    public var isCountdownHeading = false
    public var goldfish = Goldfish.hidden
    /// Text between the track buttons: the current lyric or the song title. Nil hides the music strip.
    public var musicText: String?
    /// The song's longest line, used to keep the island height steady for the whole song.
    public var longestMusicText = ""
}

public struct MenuBarViewState {
    public let status: String
    public let primaryTitle: String
    public let toolTip: String
    public let symbolName: String
    public let accessibilityLabel: String
}
