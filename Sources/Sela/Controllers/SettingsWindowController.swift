import AppKit
import SelaCore

@MainActor
final class SettingsWindowController: NSObject, NSTextFieldDelegate {
    let window: SettingsWindow
    enum Tab: Int, CaseIterable {
        case reminder, pomodoro
        var title: String { self == .reminder ? "Pengingat" : "Pomodoro" }
    }

    let contentView = SettingsView()
    let pomodoroController: PomodoroController
    private(set) var tabButtons: [ActionButton] = []
    let rootView = SurfaceView(fill: Palette.background)
    let optionsView = IslandOptionsView()
    private(set) var presentationRequested = false
    private let viewModel: ReminderViewModel
    private let island: IslandViewModel
    private let lyrics: LyricsViewModel
    private let isOffscreen: Bool

    init(viewModel: ReminderViewModel, pomodoro: PomodoroViewModel, island: IslandViewModel,
         lyrics: LyricsViewModel, isOffscreen: Bool) {
        self.viewModel = viewModel
        self.island = island
        self.lyrics = lyrics
        pomodoroController = PomodoroController(viewModel: pomodoro)
        self.isOffscreen = isOffscreen
        window = SettingsWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: SettingsGrid.contentHeight + IslandOptionsView.height),
            styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        super.init()
        window.title = AppIdentity.name
        window.titlebarAppearsTransparent = true
        window.backgroundColor = Palette.background
        window.isReleasedWhenClosed = false
        window.center()
        window.contentView = rootView
        buildTabs()
        window.initialFirstResponder = contentView.startButton
        window.onEscape = { [weak self] in self?.hide() }
        pomodoroController.onStarted = { [weak self] in self?.closeAfterStart() }
        bindActions()
        render()
    }

    func render() {
        contentView.render(viewModel.settings)
        pomodoroController.render()
        optionsView.render(hasCustomSize: island.hasCustomSize, lyricsEnabled: lyrics.isEnabled, lyricsStatus: lyrics.status)
    }

    func select(_ tab: Tab) {
        let pomodoroView = pomodoroController.contentView
        let showsPomodoro = tab == .pomodoro
        window.makeFirstResponder(nil)
        contentView.isHidden = showsPomodoro
        pomodoroView.isHidden = !showsPomodoro
        // Only the visible tab may own the Return key.
        contentView.startButton.keyEquivalent = showsPomodoro ? "" : "\r"
        pomodoroView.startButton.keyEquivalent = showsPomodoro ? "\r" : ""
        for (button, item) in zip(tabButtons, Tab.allCases) {
            let selected = item == tab
            button.style = selected ? .selected : .segment
            button.setAccessibilityLabel("\(item.title)\(selected ? ", dipilih" : "")")
        }
        let controls = tabButtons + (showsPomodoro ? pomodoroView.keyControls : contentView.keyControls)
            + optionsView.keyControls
        for (index, control) in controls.enumerated() {
            control.nextKeyView = controls[(index + 1) % controls.count]
        }
    }

    private func buildTabs() {
        place(contentView, in: rootView, 0, 0, SettingsGrid.width, SettingsGrid.contentHeight)
        place(pomodoroController.contentView, in: rootView, 0, 0, SettingsGrid.width, SettingsGrid.contentHeight)
        place(label(AppIdentity.name, size: 26, weight: .semibold), in: rootView, SettingsGrid.margin, 18, 150, 36)
        tabButtons = placeSegments(Tab.allCases.map(\.title), in: rootView, x: 280, y: 20, width: 208)
        place(optionsView, in: rootView, 0, SettingsGrid.contentHeight, SettingsGrid.width, IslandOptionsView.height)
        optionsView.resetButton.target = self
        optionsView.resetButton.action = #selector(resetIslandSize(_:))
        optionsView.lyricsButton.target = self
        optionsView.lyricsButton.action = #selector(toggleLyrics(_:))
        optionsView.quitButton.target = NSApp
        optionsView.quitButton.action = #selector(NSApplication.terminate(_:))
        for (index, button) in tabButtons.enumerated() {
            button.tag = index
            button.target = self
            button.action = #selector(selectTab(_:))
        }
        select(.reminder)
    }

    func show(focusInterval: Bool = false, tab: Tab? = nil) {
        if let tab = focusInterval ? .reminder : tab { select(tab) }
        presentationRequested = true
        if !isOffscreen {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
        }
        if focusInterval { window.makeFirstResponder(contentView.intervalField) }
    }

    /// Gets out of the way and gives the keyboard back to the previous app. The island stays.
    private func closeAfterStart() {
        hide()
        if !isOffscreen { NSApp.deactivate() }
    }

    private func hide() {
        presentationRequested = false
        window.orderOut(nil)
    }

    private func bindActions() {
        for button in contentView.reminderKindButtons {
            button.target = self
            button.action = #selector(selectReminderKind(_:))
        }
        for button in contentView.presetButtons {
            button.target = self
            button.action = #selector(selectPreset(_:))
        }
        let actions: [(NSControl, Selector)] = [
            (contentView.intervalField, #selector(applyCustomInterval(_:))),
            (contentView.soundButton, #selector(toggleSound(_:))),
            (contentView.startButton, #selector(toggleTimer(_:))),
            (contentView.previewButton, #selector(preview(_:)))
        ]
        for (control, action) in actions { control.target = self; control.action = action }
        contentView.intervalField.delegate = self
    }

    @objc private func selectTab(_ sender: ActionButton) {
        guard let tab = Tab(rawValue: sender.tag) else { return }
        select(tab)
        window.makeFirstResponder(sender)
    }

    @objc private func toggleLyrics(_ sender: NSButton) { lyrics.setEnabled(sender.state == .on) }

    @objc private func resetIslandSize(_ sender: Any?) { island.resetSize() }

    @objc private func selectPreset(_ sender: ActionButton) {
        window.makeFirstResponder(sender)
        viewModel.selectPreset(sender.tag)
    }

    @objc private func selectReminderKind(_ sender: ActionButton) {
        guard let identifier = sender.identifier?.rawValue, let kind = ReminderKind(rawValue: identifier) else { return }
        window.makeFirstResponder(sender)
        viewModel.selectReminderKind(kind)
    }

    @objc private func applyCustomInterval(_ sender: NSTextField) { viewModel.commitInterval(sender.stringValue) }
    @objc private func toggleSound(_ sender: NSButton) { viewModel.setSoundEnabled(sender.state == .on) }
    @objc private func preview(_ sender: Any?) { viewModel.preview() }
    @objc private func toggleTimer(_ sender: Any?) {
        viewModel.updateIntervalInput(contentView.intervalField.stringValue)
        let wasWaiting = viewModel.state == .idle || viewModel.state == .paused
        viewModel.toggleTimer()
        if wasWaiting && viewModel.state == .running { closeAfterStart() }
    }

    func controlTextDidBeginEditing(_ obj: Notification) { viewModel.beginEditingInterval() }
    func controlTextDidChange(_ obj: Notification) {
        viewModel.updateIntervalInput(contentView.intervalField.stringValue)
    }
    func controlTextDidEndEditing(_ obj: Notification) {
        viewModel.endEditingInterval(contentView.intervalField.stringValue)
    }
}
