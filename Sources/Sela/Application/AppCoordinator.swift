import AppKit
import SelaCore

@MainActor
final class AppCoordinator {
    let viewModel: ReminderViewModel
    let pomodoro: PomodoroViewModel
    let lyrics: LyricsViewModel
    let island: IslandViewModel
    let settingsController: SettingsWindowController
    let islandController: IslandWindowController
    let menuBarController: MenuBarController
    private let macOSService = MacOSReminderService()
    private let spotify = SpotifyService()
    private let alarm = AlarmService()
    private let lyricsService = LyricsService()
    private var lyricTimer: Timer?
    private let isTesting: Bool

    init(viewModel: ReminderViewModel, pomodoro: PomodoroViewModel,
         islandPreferences: any IslandPreferencesStore, isOffscreen: Bool, isTesting: Bool) {
        self.viewModel = viewModel
        self.pomodoro = pomodoro
        lyrics = LyricsViewModel(preferences: islandPreferences)
        island = IslandViewModel(reminder: viewModel, pomodoro: pomodoro, lyrics: lyrics, preferences: islandPreferences)
        self.isTesting = isTesting
        settingsController = SettingsWindowController(viewModel: viewModel, pomodoro: pomodoro, island: island,
                                                      lyrics: lyrics, isOffscreen: isOffscreen)
        islandController = IslandWindowController(viewModel: island, isOffscreen: isOffscreen,
                                                  animationsEnabled: !isTesting)
        menuBarController = MenuBarController(viewModel: viewModel, pomodoro: pomodoro, lyrics: lyrics, island: island,
                                              isOffscreen: isOffscreen)
        // The status item can end up behind the island, so the island offers the same menu.
        islandController.setMenu(menuBarController.menu)
        bindViewModel()
        bindPlatformEvents()
    }

    func start() {
        render()
        if !isTesting {
            macOSService.start()
            spotify.start()
            spotify.setTracking(lyrics.isEnabled)
            settingsController.show()
        }
    }

    func stop() {
        macOSService.stop()
        spotify.stop()
        alarm.stop()
        lyricsService.cancel()
        lyricTimer?.invalidate()
    }

    /// Redraws when the next line is due, which is more exact than the one-second tick.
    private func scheduleNextLyric() {
        lyricTimer?.invalidate()
        lyricTimer = nil
        guard !isTesting, let delay = lyrics.secondsUntilNextLine else { return }
        let timer = Timer(timeInterval: max(0.05, delay + 0.02), repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.islandController.render()
                self?.scheduleNextLyric()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        lyricTimer = timer
    }

    private func render() {
        settingsController.render()
        islandController.render()
        menuBarController.render()
    }

    private func bindViewModel() {
        viewModel.onChange = { [weak self] in self?.render() }
        pomodoro.onChange = { [weak self] in self?.render() }
        island.onChange = { [weak self] in self?.render() }
        lyrics.onChange = { [weak self] in
            guard let self else { return }
            render()
            scheduleNextLyric()
            if !isTesting { spotify.setTracking(lyrics.isEnabled) }
        }
        island.onOpenSettings = { [weak self] in self?.settingsController.show(tab: $0 ? .pomodoro : .reminder) }
        pomodoro.onRequestSettings = { [weak self] in self?.settingsController.show(tab: .pomodoro) }
        viewModel.onRequestSettings = { [weak self] focusInterval in
            self?.settingsController.show(focusInterval: focusInterval)
        }
        if !isTesting {
            viewModel.onPlayReminderSound = { [weak self] in self?.macOSService.playReminderSound() }
            pomodoro.onPlayMusic = { [weak self] uri in self?.spotify.play(uri: uri) }
            island.onNextTrack = { [weak self] in self?.spotify.next() }
            island.onPreviousTrack = { [weak self] in self?.spotify.previous() }
            pomodoro.onPauseMusic = { [weak self] in self?.spotify.pause() }
            pomodoro.onStartAlarm = { [weak self] in self?.alarm.start() }
            pomodoro.onStopAlarm = { [weak self] in self?.alarm.stop() }
            lyrics.onFetch = { [weak self] in self?.lyricsService.fetch($0) }
            lyricsService.onResult = { [weak self] in self?.lyrics.receive($0, trackID: $1) }
            spotify.onPlayback = { [weak self] in self?.lyrics.updatePlayback($0, error: $1) }
            spotify.onNowPlaying = { [weak self] in self?.pomodoro.updateNowPlaying($0) }
            spotify.onError = { [weak self] in self?.pomodoro.updateMusicError($0) }
        }
        menuBarController.onOpenSettings = { [weak self] in self?.settingsController.show() }
        menuBarController.onOpenIsland = { [weak self] in self?.islandController.open() }
    }

    private func bindPlatformEvents() {
        macOSService.onTick = { [weak self] in
            self?.viewModel.tick()
            self?.pomodoro.tick()
        }
        macOSService.onSleep = { [weak self] in
            self?.viewModel.prepareForSleep()
            self?.pomodoro.prepareForSleep()
        }
        macOSService.onWake = { [weak self] in self?.viewModel.restartAfterWake() }
        macOSService.onScreenChange = { [weak self] in self?.islandController.screenChanged() }
    }
}
