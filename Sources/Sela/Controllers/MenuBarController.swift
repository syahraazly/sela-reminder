import AppKit
import SelaCore

@MainActor
final class MenuBarController: NSObject {
    var onOpenSettings: (() -> Void)?
    var onOpenIsland: (() -> Void)?

    private let viewModel: ReminderViewModel
    private let pomodoro: PomodoroViewModel
    private let lyrics: LyricsViewModel
    private let island: IslandViewModel
    private var nextItem: NSMenuItem!
    private var previousItem: NSMenuItem!
    let menu = NSMenu()
    private var lyricsItem: NSMenuItem!
    private let statusLabel = NSMenuItem(title: "\(AppIdentity.name) · Belum dimulai", action: nil, keyEquivalent: "")
    private var toggleItem: NSMenuItem!
    private(set) var pomodoroItem: NSMenuItem!
    private(set) var stopPomodoroItem: NSMenuItem!
    private var statusItem: NSStatusItem?
    private var symbolName: String?

    init(viewModel: ReminderViewModel, pomodoro: PomodoroViewModel, lyrics: LyricsViewModel, island: IslandViewModel,
         isOffscreen: Bool) {
        self.viewModel = viewModel
        self.pomodoro = pomodoro
        self.lyrics = lyrics
        self.island = island
        super.init()
        if !isOffscreen { createStatusItem() }
        menu.addItem(statusLabel)
        menu.addItem(.separator())
        toggleItem = item("Mulai pengingat", #selector(toggleTimer(_:)), "s")
        menu.addItem(toggleItem)
        menu.addItem(item("Coba pengingat", #selector(preview(_:)), "p"))
        menu.addItem(.separator())
        pomodoroItem = item("Mulai fokus", #selector(performPomodoro(_:)), "f")
        menu.addItem(pomodoroItem)
        stopPomodoroItem = item("Hentikan pomodoro", #selector(stopPomodoro(_:)), "")
        menu.addItem(stopPomodoroItem)
        menu.addItem(.separator())
        menu.addItem(item("Buka island", #selector(openIsland(_:)), "i"))
        nextItem = item("Lagu berikutnya", #selector(nextTrack(_:)), "n")
        menu.addItem(nextItem)
        previousItem = item("Lagu sebelumnya", #selector(previousTrack(_:)), "b")
        menu.addItem(previousItem)
        lyricsItem = item("Tampilkan lirik lagu", #selector(toggleLyrics(_:)), "l")
        menu.addItem(lyricsItem)
        menu.addItem(item("Pengaturan…", #selector(openSettings(_:)), ","))
        menu.addItem(item("Keluar dari \(AppIdentity.name)", #selector(quit(_:)), "q"))
        statusItem?.menu = menu
        createMainMenu()
    }

    func render() {
        let state = viewModel.menuBar
        statusLabel.title = state.status
        toggleItem.title = state.primaryTitle
        pomodoroItem.title = pomodoro.isActive ? "\(pomodoro.primaryTitle) · \(pomodoro.settings.countdown)" : pomodoro.primaryTitle
        nextItem.isHidden = !island.canChangeTrack
        previousItem.isHidden = !island.canChangeTrack
        lyricsItem.state = lyrics.isEnabled ? .on : .off
        stopPomodoroItem.isHidden = !pomodoro.isActive
        statusItem?.button?.toolTip = state.toolTip
        statusItem?.button?.setAccessibilityLabel(state.accessibilityLabel)
        if symbolName != state.symbolName {
            symbolName = state.symbolName
            if let image = NSImage(systemSymbolName: state.symbolName, accessibilityDescription: state.accessibilityLabel) {
                image.isTemplate = true
                statusItem?.button?.image = image
            } else { statusItem?.button?.title = "T" }
        }
    }

    private func createStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem = item
    }

    private func createMainMenu() {
        let mainMenu = NSMenu()
        let appRoot = NSMenuItem()
        let commands = NSMenu()
        commands.addItem(item("Pengaturan…", #selector(openSettings(_:)), ","))
        commands.addItem(item("Buka island", #selector(openIsland(_:)), "i"))
        commands.addItem(item("Keluar dari \(AppIdentity.name)", #selector(quit(_:)), "q"))
        appRoot.submenu = commands
        mainMenu.addItem(appRoot)
        let editRoot = NSMenuItem(title: "Edit", action: nil, keyEquivalent: "")
        let editMenu = NSMenu(title: "Edit")
        for (title, action, key) in [
            ("Potong", #selector(NSText.cut(_:)), "x"),
            ("Salin", #selector(NSText.copy(_:)), "c"),
            ("Tempel", #selector(NSText.paste(_:)), "v"),
            ("Pilih semua", #selector(NSText.selectAll(_:)), "a")
        ] { editMenu.addItem(NSMenuItem(title: title, action: action, keyEquivalent: key)) }
        editRoot.submenu = editMenu
        mainMenu.addItem(editRoot)
        NSApp.mainMenu = mainMenu
    }

    private func item(_ title: String, _ action: Selector, _ key: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    @objc private func toggleTimer(_ sender: Any?) { viewModel.toggleTimer() }
    @objc private func performPomodoro(_ sender: Any?) { pomodoro.performPrimaryAction() }
    @objc private func stopPomodoro(_ sender: Any?) { pomodoro.stop() }
    @objc private func nextTrack(_ sender: Any?) { island.nextTrack() }
    @objc private func previousTrack(_ sender: Any?) { island.previousTrack() }
    @objc private func toggleLyrics(_ sender: Any?) { lyrics.setEnabled(!lyrics.isEnabled) }
    @objc private func preview(_ sender: Any?) { viewModel.preview() }
    @objc private func openSettings(_ sender: Any?) { onOpenSettings?() }
    @objc private func openIsland(_ sender: Any?) { onOpenIsland?() }
    @objc private func quit(_ sender: Any?) { NSApp.terminate(nil) }
}
