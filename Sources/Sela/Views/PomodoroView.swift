import AppKit
import SelaCore

@MainActor
final class PomodoroView: SurfaceView {
    let countdownLabel = label("25:00", size: 56, weight: .medium)
    let captionLabel = label("Sesi fokus", color: Palette.secondary)
    let statusLabel = label("", size: 12, color: Palette.secondary)
    let musicButton = KeyboardCheckbox(frame: .zero)
    let linkField = NSTextField(string: "")
    let hintLabel = label("", size: 12, color: Palette.secondary)
    let startButton = ActionButton("Mulai fokus", style: .primary)
    let stopButton = ActionButton("Hentikan")
    private(set) var focusButtons: [ActionButton] = []
    private(set) var breakButtons: [ActionButton] = []

    var keyControls: [NSView] {
        focusButtons + breakButtons + [musicButton, linkField, startButton, stopButton]
    }

    init() {
        super.init(fill: Palette.background)
        placeTimerPanel(caption: captionLabel, countdown: countdownLabel, status: statusLabel,
                        primary: startButton, secondary: stopButton, in: self)
        countdownLabel.setAccessibilityLabel("Sisa waktu pomodoro")
        focusButtons = buildPresets("Fokus", PomodoroViewState.focusPresets, y: SettingsGrid.rowsY)
        breakButtons = buildPresets("Break", PomodoroViewState.breakPresets, y: SettingsGrid.rowsY + 48)
        buildMusicControls(y: SettingsGrid.rowsY + 96)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    func render(_ state: PomodoroViewState) {
        countdownLabel.stringValue = state.countdown
        captionLabel.stringValue = state.caption
        statusLabel.stringValue = state.status
        startButton.title = state.primaryTitle
        startButton.needsDisplay = true
        stopButton.isEnabled = state.canStop
        stopButton.alphaValue = state.canStop ? 1 : 0.45
        musicButton.state = state.musicEnabled ? .on : .off
        if linkField.currentEditor() == nil { linkField.stringValue = state.linkInput }
        hintLabel.stringValue = state.hint
        hintLabel.textColor = state.hasError ? Palette.adaptive(0xA63E17, 0xF1A379) : Palette.secondary
        render(focusButtons, selected: state.focusMinutes, name: "Fokus")
        render(breakButtons, selected: state.breakMinutes, name: "Break")
    }

    private func render(_ buttons: [ActionButton], selected minutes: Int, name: String) {
        for button in buttons {
            let selected = button.tag == minutes
            button.style = selected ? .selected : .segment
            button.setAccessibilityLabel("\(name) \(button.tag) menit\(selected ? ", dipilih" : "")")
        }
    }

    private func buildPresets(_ title: String, _ presets: [Int], y: CGFloat) -> [ActionButton] {
        placeRowLabel(title, in: self, y: y)
        place(label("menit", color: Palette.secondary), in: self, SettingsGrid.controlX + 250, y + 9, 38, 20)
        let buttons = placeSegments(presets.map(String.init), in: self, x: SettingsGrid.controlX, y: y, width: 240)
        for (button, minutes) in zip(buttons, presets) { button.tag = minutes }
        return buttons
    }

    private func buildMusicControls(y: CGFloat) {
        let x = SettingsGrid.controlX
        placeRowLabel("Musik", in: self, y: y)
        musicButton.setButtonType(.switch)
        musicButton.title = "Putar Spotify saat fokus"
        musicButton.font = .systemFont(ofSize: 13)
        place(musicButton, in: self, x, y + 5, SettingsGrid.controlWidth, 26)
        linkField.placeholderString = "Link lagu, album, atau playlist"
        linkField.font = .systemFont(ofSize: 13)
        linkField.isBezeled = true
        linkField.bezelStyle = .roundedBezel
        linkField.focusRingType = .exterior
        linkField.cell?.isScrollable = true
        linkField.cell?.wraps = false
        linkField.setAccessibilityLabel("Link Spotify untuk sesi fokus")
        place(linkField, in: self, x, y + 38, SettingsGrid.controlWidth, 28)
        place(hintLabel, in: self, x, y + 74, SettingsGrid.controlWidth, 32)
    }
}
