/// Decides whether the island shows the pomodoro or the reminder, and sends its actions to the right one.
/// A pomodoro alarm comes first, then a due reminder, then a running pomodoro.
@MainActor
public final class IslandViewModel {
    public var onChange: (() -> Void)?
    public var onNextTrack: (() -> Void)?
    public var onPreviousTrack: (() -> Void)?
    /// Passes whether the pomodoro settings are the relevant ones.
    public var onOpenSettings: ((Bool) -> Void)?

    private let reminder: ReminderViewModel
    private let pomodoro: PomodoroViewModel
    private let lyrics: LyricsViewModel
    private let preferences: any IslandPreferencesStore
    private var isPomodoroExpanded = false

    public init(reminder: ReminderViewModel, pomodoro: PomodoroViewModel, lyrics: LyricsViewModel,
                preferences: any IslandPreferencesStore) {
        self.reminder = reminder
        self.pomodoro = pomodoro
        self.lyrics = lyrics
        self.preferences = preferences
    }

    /// The open and closed island are sized separately.
    public func size(expanded: Bool) -> IslandSize {
        Self.clamp(expanded ? preferences.expandedSize : preferences.compactSize, expanded: expanded)
    }

    public func resize(_ size: IslandSize, expanded: Bool) {
        let size = Self.clamp(size, expanded: expanded)
        if expanded { preferences.expandedSize = size } else { preferences.compactSize = size }
        onChange?()
    }

    public var hasCustomSize: Bool {
        size(expanded: true) != IslandSize() || size(expanded: false) != IslandSize()
    }

    public var position: IslandPosition { preferences.position }

    /// Close to its default place the island snaps back, so it lines up with the notch again.
    public func move(to position: IslandPosition) {
        var position = position
        if position.y < 12 { position.y = 0 }
        if position.y == 0 && abs(position.x) < 40 { position.x = 0 }
        guard position != preferences.position else { return }
        preferences.position = position
        onChange?()
    }

    public var hasCustomLayout: Bool { hasCustomSize || position != IslandPosition() }

    public func resetLayout() {
        preferences.position = IslandPosition()
        resetSize()
    }

    public func resetSize() {
        preferences.expandedSize = IslandSize()
        preferences.compactSize = IslandSize()
        onChange?()
    }

    private static func clamp(_ size: IslandSize, expanded: Bool) -> IslandSize {
        // Narrower than this, the corner buttons would slide under the notch.
        let width = expanded ? 0.85...2.5 : 0.75...6
        let height = expanded ? 0.8...2.5 : 1...2
        return IslandSize(width: min(width.upperBound, max(width.lowerBound, size.width)),
                          height: min(height.upperBound, max(height.lowerBound, size.height)))
    }

    public var showsPomodoro: Bool {
        if pomodoro.alarm != nil { return true }
        return pomodoro.isActive && !reminder.isShowingReminder
    }

    public var state: IslandViewState {
        let lyric = lyrics.currentLine
        var state = showsPomodoro ? pomodoro.island(isExpanded: isPomodoroExpanded, showsTitle: lyric != nil)
            : reminder.island
        // Alarms and reminders get the island to themselves.
        if pomodoro.alarm == nil && !reminder.isShowingReminder && canChangeTrack {
            // Settings may be closed by now, so playback problems are shown here too.
            let title = pomodoro.musicError ?? pomodoro.nowPlaying ?? lyrics.trackTitle ?? "Spotify"
            state.musicText = lyric ?? title
            state.longestMusicText = lyric == nil ? title : lyrics.longestLine
        }
        return state
    }

    /// Changing tracks also starts playback, so it is only offered while music plays.
    public var canChangeTrack: Bool { pomodoro.isMusicPlaying || lyrics.isMusicPlaying }

    public func nextTrack() {
        if canChangeTrack { onNextTrack?() }
    }

    public func previousTrack() {
        if canChangeTrack { onPreviousTrack?() }
    }

    public func toggle() {
        guard showsPomodoro else { reminder.toggleIsland(); return }
        setPomodoroExpanded(!isPomodoroExpanded && pomodoro.alarm == nil)
    }

    public func open() {
        guard showsPomodoro else { reminder.openIsland(); return }
        setPomodoroExpanded(true)
    }

    public func close() {
        guard showsPomodoro else { reminder.closeIsland(); return }
        isPomodoroExpanded = false
        if pomodoro.alarm != nil { pomodoro.dismissAlarm() } else { onChange?() }
    }

    /// Timers keep running. An alarm or reminder stays open, because closing it would answer it.
    public func openSettings() {
        let showsPomodoro = showsPomodoro
        if pomodoro.alarm == nil && !reminder.isShowingReminder { close() }
        onOpenSettings?(showsPomodoro)
    }

    public func performPrimaryAction() {
        guard showsPomodoro else { reminder.performIslandPrimaryAction(); return }
        isPomodoroExpanded = false
        if pomodoro.alarm == .focusEnded { pomodoro.dismissAlarm() } else { pomodoro.performPrimaryAction() }
    }

    public func performSecondaryAction() {
        guard showsPomodoro else { reminder.performIslandSecondaryAction(); return }
        isPomodoroExpanded = false
        if pomodoro.alarm == .focusEnded { pomodoro.startFocus() } else { pomodoro.stop() }
    }

    private func setPomodoroExpanded(_ expanded: Bool) {
        isPomodoroExpanded = expanded
        onChange?()
    }
}
