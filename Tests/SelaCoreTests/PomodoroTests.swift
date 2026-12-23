import Foundation
import Testing
@testable import SelaCore

@Suite @MainActor
struct PomodoroTests {
    private static let link = "https://open.spotify.com/playlist/37i9dQZF1DX8Uebhn9wzrS?si=abc"
    private static let uri = "spotify:playlist:37i9dQZF1DX8Uebhn9wzrS"

    @Test func parsesSpotifyLinks() {
        #expect(SpotifyLink.uri(from: " \(Self.link) ") == Self.uri)
        #expect(SpotifyLink.uri(from: Self.uri) == Self.uri)
        #expect(SpotifyLink.uri(from: "open.spotify.com/intl-id/track/4uLU6hMCjMI75M1A2tKUQC") == "spotify:track:4uLU6hMCjMI75M1A2tKUQC")
        for invalid in ["", "abc", "https://example.com/track/abc", "https://open.spotify.com/user/abc",
                        "https://open.spotify.com/track/", "spotify:track:", "spotify:track:a\"b", "file://open.spotify.com/track/abc"] {
            #expect(SpotifyLink.uri(from: invalid) == nil, "\(invalid)")
        }
    }

    @Test func focusEndPausesMusicAndSoundsAlarmThenBreakEndWaitsForUser() {
        let test = Fixture(link: Self.link)
        test.pomodoro.performPrimaryAction()
        #expect(test.events == ["play \(Self.uri)"])
        test.advance(1_500)
        #expect(test.pomodoro.state == .onBreak)
        #expect(test.pomodoro.remaining == 300)
        #expect(test.events.suffix(2) == ["pause", "alarm"])
        test.pomodoro.dismissAlarm()
        #expect(test.events.last == "silence")
        #expect(test.pomodoro.state == .onBreak)
        test.advance(300)
        #expect(test.pomodoro.state == .idle)
        #expect(test.pomodoro.alarm == .breakEnded)
        #expect(test.events.last == "alarm")
        test.advance(600)
        #expect(test.events.filter { $0 == "alarm" }.count == 2)
        test.pomodoro.startFocus()
        #expect(test.events.suffix(2) == ["play last", "silence"])
        #expect(test.pomodoro.remaining == 1_500)
    }

    @Test func pauseAndResumeKeepTimeAndFollowMusic() {
        let test = Fixture(link: Self.link)
        test.pomodoro.performPrimaryAction()
        test.advance(100)
        test.pomodoro.performPrimaryAction()
        test.advance(5_000)
        #expect(test.pomodoro.state == .paused)
        #expect(test.pomodoro.remaining == 1_400)
        test.pomodoro.performPrimaryAction()
        #expect(test.pomodoro.remaining == 1_400)
        #expect(test.events == ["play \(Self.uri)", "pause", "play last"])
        test.pomodoro.stop()
        #expect(test.events.last == "pause")
        test.pomodoro.startFocus()
        #expect(test.events.last == "play \(Self.uri)")
    }

    @Test func musicIsUntouchedWhenDisabledButAlarmStillSounds() {
        let test = Fixture()
        test.pomodoro.startFocus()
        test.advance(1_500)
        #expect(test.events == ["alarm"])
    }

    @Test func togglingMusicOrChangingLinkDuringFocusAppliesImmediately() {
        let test = Fixture()
        test.pomodoro.startFocus()
        test.pomodoro.setMusicEnabled(true)
        test.pomodoro.setMusicEnabled(false)
        test.pomodoro.updateLinkInput(Self.link)
        #expect(test.pomodoro.commitLink())
        test.pomodoro.commitLink()
        #expect(test.events == ["play last", "pause", "play \(Self.uri)"])
        #expect(test.preferences.musicEnabled)
    }

    @Test func invalidLinkBlocksStartButNotPause() {
        let test = Fixture()
        var requests = 0
        test.pomodoro.onRequestSettings = { requests += 1 }
        test.pomodoro.updateLinkInput("abc")
        test.pomodoro.startFocus()
        #expect(test.pomodoro.state == .idle)
        #expect(requests == 1)
        #expect(test.pomodoro.settings.hasError)
        #expect(test.preferences.spotifyLink.isEmpty)
        test.pomodoro.updateLinkInput("")
        test.pomodoro.startFocus()
        test.pomodoro.updateLinkInput("abc")
        test.pomodoro.performPrimaryAction()
        #expect(test.pomodoro.state == .paused)
    }

    @Test func failedPlaybackRetriesTheLinkAndShowsError() {
        let test = Fixture(link: Self.link)
        test.pomodoro.startFocus()
        test.pomodoro.updateMusicError("Gagal")
        #expect(test.pomodoro.settings.hint == "Gagal")
        #expect(test.island.state.musicText == "Gagal")
        #expect(test.island.state.subtitle == "Gagal")
        test.pomodoro.performPrimaryAction()
        test.pomodoro.performPrimaryAction()
        #expect(test.events.last == "play \(Self.uri)")
    }

    @Test func sleepPausesFocusButNotBreak() {
        let test = Fixture()
        test.pomodoro.startFocus()
        test.advance(60)
        test.pomodoro.prepareForSleep()
        #expect(test.pomodoro.state == .paused)
        #expect(test.pomodoro.remaining == 1_440)
        test.pomodoro.performPrimaryAction()
        test.advance(1_440)
        test.pomodoro.prepareForSleep()
        #expect(test.pomodoro.state == .onBreak)
    }

    @Test func newDurationsApplyToTheNextSession() {
        let test = Fixture()
        test.pomodoro.startFocus()
        test.pomodoro.selectFocus(minutes: 45)
        #expect(test.pomodoro.remaining == 1_500)
        test.pomodoro.stop()
        #expect(test.pomodoro.remaining == 2_700)
        #expect(test.preferences.focusMinutes == 45)
    }

    @Test func islandPrefersAlarmThenReminderThenPomodoro() {
        let test = Fixture()
        #expect(test.island.state.compactTitle == "Siap")
        test.pomodoro.startFocus()
        #expect(test.island.state.compactTitle == "25:00")
        test.island.open()
        #expect(test.island.state.isExpanded)
        test.reminder.preview()
        #expect(!test.island.showsPomodoro)
        test.advance(1_500)
        #expect(test.island.state.heading == "Waktunya break.")
        test.island.performPrimaryAction()
        #expect(!test.island.showsPomodoro)
        #expect(test.reminder.isPreviewing)
        test.island.close()
        #expect(test.island.showsPomodoro)
        #expect(!test.island.state.isExpanded)
    }

    @Test func goldfishSwimsOnlyInAnOpenPomodoroIsland() {
        let test = Fixture()
        test.island.open()
        #expect(test.island.state.goldfish == .hidden)
        test.pomodoro.startFocus()
        #expect(test.island.state.goldfish == .hidden)
        test.island.open()
        #expect(test.island.state.goldfish == .swimming)
        test.pomodoro.performPrimaryAction()
        #expect(test.island.state.goldfish == .still)
        test.reminder.preview()
        #expect(test.island.state.goldfish == .hidden)
    }

    @Test func openAndClosedIslandAreResizedSeparately() {
        let test = Fixture()
        test.island.resize(IslandSize(width: 1.4, height: 1.2), expanded: true)
        #expect(test.islandPreferences.expandedSize == IslandSize(width: 1.4, height: 1.2))
        #expect(test.island.size(expanded: false) == IslandSize())
        #expect(test.island.hasCustomSize)
        test.island.resize(IslandSize(width: -5, height: 99), expanded: true)
        #expect(test.island.size(expanded: true) == IslandSize(width: 0.85, height: 2.5))
        test.islandPreferences.compactSize = IslandSize(width: 0, height: 0)
        #expect(test.island.size(expanded: false) == IslandSize(width: 0.75, height: 1))
        test.island.resetSize()
        #expect(!test.island.hasCustomSize)
    }

    @Test func movedIslandSnapsBackNearTheTopCenter() {
        let test = Fixture()
        test.island.move(to: IslandPosition(x: 200, y: 90))
        #expect(test.islandPreferences.position == IslandPosition(x: 200, y: 90))
        #expect(test.island.hasCustomLayout)
        test.island.move(to: IslandPosition(x: 200, y: 5))
        #expect(test.island.position == IslandPosition(x: 200, y: 0))
        test.island.move(to: IslandPosition(x: 20, y: 60))
        #expect(test.island.position == IslandPosition(x: 20, y: 60))
        test.island.move(to: IslandPosition(x: 20, y: 5))
        #expect(!test.island.hasCustomLayout)
        test.island.move(to: IslandPosition(x: -300, y: 40))
        test.island.resetLayout()
        #expect(test.island.position == IslandPosition())
    }

    @Test func trackButtonsAppearOnlyWhileMusicPlays() {
        let test = Fixture(link: Self.link)
        var changes: [String] = []
        test.island.onNextTrack = { changes.append("next") }
        test.island.onPreviousTrack = { changes.append("previous") }
        test.island.nextTrack()
        #expect(changes.isEmpty)
        #expect(test.island.state.musicText == nil)
        test.pomodoro.startFocus()
        #expect(test.island.state.musicText == "Spotify")
        test.island.nextTrack()
        test.island.previousTrack()
        #expect(changes == ["next", "previous"])
        test.advance(1_500)
        test.pomodoro.dismissAlarm()
        #expect(test.island.state.musicText == nil)
        test.pomodoro.stop()
        test.pomodoro.updateNowPlaying("Judul · Artis")
        #expect(test.island.state.musicText == "Judul · Artis")
    }

    @Test func parsesSyncedLyrics() throws {
        let lyrics = try #require(SyncedLyrics(lrc: "[ar:Artis]\r\n[00:10.50] satu\r\n[00:20.00][01:00] ulang\n[00:30.00]\n"))
        #expect(lyrics.text(at: 5) == "")
        #expect(lyrics.text(at: 10.5) == "satu")
        #expect(lyrics.text(at: 25) == "ulang")
        #expect(lyrics.text(at: 40) == "")
        #expect(lyrics.text(at: 99) == "ulang")
        #expect(lyrics.nextChange(after: 10.5) == 20)
        #expect(lyrics.nextChange(after: 60) == nil)
        #expect(SyncedLyrics(lrc: "tanpa waktu\n[ar:Artis]") == nil)
    }

    @Test func lyricsAreOptionalAndFollowPlayback() throws {
        let test = Fixture()
        let sample = try #require(SyncedLyrics(lrc: "[00:10.00] satu\n[00:20.00] dua"))
        var fetches: [String] = []
        test.lyrics.onFetch = { fetches.append($0.trackID) }
        test.lyrics.updatePlayback(Self.playback("spotify:track:a", at: 12))
        #expect(fetches.isEmpty)
        test.lyrics.setEnabled(true)
        test.lyrics.updatePlayback(Self.playback("spotify:track:a", at: 12))
        test.lyrics.updatePlayback(Self.playback("spotify:track:a", at: 12))
        #expect(fetches == ["spotify:track:a"])
        test.lyrics.receive(.found(sample), trackID: "spotify:track:lama")
        #expect(test.island.state.musicText == "Judul · Artis")
        test.lyrics.receive(.found(sample), trackID: "spotify:track:a")
        #expect(test.island.state.musicText == "satu")
        #expect(test.lyrics.secondsUntilNextLine == 8)
        test.advance(8)
        #expect(test.island.state.musicText == "dua")
        test.lyrics.updatePlayback(Self.playback("spotify:track:a", at: 2))
        #expect(test.island.state.musicText == "♪")
        test.lyrics.updatePlayback(nil)
        #expect(test.island.state.musicText == nil)
        test.lyrics.updatePlayback(Self.playback("spotify:ad:b", at: 0))
        #expect(fetches.count == 1)
        #expect(test.lyrics.status == "Lirik tidak tersedia")
        test.lyrics.setEnabled(false)
        #expect(test.lyrics.status.isEmpty)
    }

    @Test func alarmsAndRemindersHideLyrics() throws {
        let test = Fixture()
        test.lyrics.setEnabled(true)
        test.lyrics.updatePlayback(Self.playback("spotify:track:a", at: 0))
        test.lyrics.receive(.found(try #require(SyncedLyrics(lrc: "[00:00.00] satu"))), trackID: "spotify:track:a")
        test.pomodoro.startFocus()
        #expect(test.island.state.musicText == "satu")
        test.reminder.preview()
        #expect(test.island.state.musicText == nil)
        test.island.close()
        test.advance(1_500)
        #expect(test.pomodoro.alarm != nil)
        #expect(test.island.state.musicText == nil)
    }

    private static func playback(_ id: String, at position: TimeInterval) -> SpotifyPlayback {
        SpotifyPlayback(trackID: id, title: "Judul", artist: "Artis", album: "Album", duration: 200, position: position)
    }

    @Test func islandButtonsMatchTheirLabels() {
        let test = Fixture()
        test.pomodoro.startFocus()
        test.advance(1_500)
        #expect(test.island.state.secondaryTitle == "Lewati break")
        test.island.performSecondaryAction()
        #expect(test.pomodoro.state == .focusing)
        test.advance(1_500)
        test.island.close()
        #expect(test.pomodoro.state == .onBreak)
        test.advance(300)
        #expect(test.island.state.primaryTitle == "Mulai fokus")
        test.island.close()
        #expect(!test.pomodoro.isActive)
        #expect(test.events.last == "silence")
    }

    @Test func openingSettingsNeverStopsATimerOrAnswersAnAlarm() {
        let test = Fixture()
        var opened: [Bool] = []
        test.island.onOpenSettings = { opened.append($0) }
        test.pomodoro.startFocus()
        test.island.open()
        test.island.openSettings()
        #expect(test.pomodoro.state == .focusing)
        #expect(!test.island.state.isExpanded)
        test.advance(1_500)
        test.island.openSettings()
        #expect(test.pomodoro.alarm == .focusEnded)
        #expect(test.island.state.isExpanded)
        test.pomodoro.stop()
        test.reminder.preview()
        test.island.openSettings()
        #expect(test.reminder.isShowingReminder)
        #expect(opened == [true, true, false])
    }

    @Test func preferencesPersistAndRejectBadDurations() throws {
        let suite = "local.dummy.sela.pomodoro-test.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = UserDefaultsPomodoroPreferences(defaults: defaults)
        #expect(preferences.focusMinutes == 25)
        #expect(preferences.breakMinutes == 5)
        #expect(!preferences.musicEnabled)
        preferences.spotifyLink = Self.link
        preferences.breakMinutes = 10
        let restored = UserDefaultsPomodoroPreferences(defaults: defaults)
        #expect(restored.spotifyLink == Self.link)
        #expect(restored.breakMinutes == 10)
        defaults.set(0, forKey: "pomodoroFocusMinutes")
        #expect(restored.focusMinutes == 25)
    }
}

@MainActor
private final class Fixture {
    let preferences = MemoryPomodoroPreferences()
    let islandPreferences = MemoryIslandPreferences()
    let pomodoro: PomodoroViewModel
    let reminder: ReminderViewModel
    let island: IslandViewModel
    let lyrics: LyricsViewModel
    var events: [String] = []
    private let clock = Clock()

    init(link: String = "") {
        preferences.spotifyLink = link
        preferences.musicEnabled = !link.isEmpty
        let clock = clock
        pomodoro = PomodoroViewModel(preferences: preferences, now: { clock.now })
        reminder = ReminderViewModel(preferences: IdleReminderPreferences(), now: { clock.now })
        lyrics = LyricsViewModel(preferences: islandPreferences, now: { clock.now })
        island = IslandViewModel(reminder: reminder, pomodoro: pomodoro, lyrics: lyrics, preferences: islandPreferences)
        pomodoro.onPlayMusic = { [unowned self] in events.append("play \($0 ?? "last")") }
        pomodoro.onPauseMusic = { [unowned self] in events.append("pause") }
        pomodoro.onStartAlarm = { [unowned self] in events.append("alarm") }
        pomodoro.onStopAlarm = { [unowned self] in events.append("silence") }
    }

    func advance(_ seconds: TimeInterval) {
        clock.now += seconds
        pomodoro.tick()
    }
}

@MainActor
private final class Clock { var now = Date(timeIntervalSince1970: 1_000) }

@MainActor
private final class MemoryPomodoroPreferences: PomodoroPreferencesStore {
    var focusMinutes = 25
    var breakMinutes = 5
    var musicEnabled = false
    var spotifyLink = ""
}

@MainActor
private final class MemoryIslandPreferences: IslandPreferencesStore {
    var compactSize = IslandSize()
    var expandedSize = IslandSize()
    var position = IslandPosition()
    var lyricsEnabled = false
}

@MainActor
private final class IdleReminderPreferences: ReminderPreferencesStore {
    var intervalMinutes = 30
    var soundEnabled = false
    var reminderKind = ReminderKind.posture
}
