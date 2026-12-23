import AppKit
import SelaCore

@MainActor
final class SettingsView: SurfaceView {
    let countdownLabel = label("30:00", size: 60, weight: .medium)
    let captionLabel = label("Pengingat berikutnya", color: Palette.secondary)
    let statusLabel = label("Belum dimulai", size: 12, color: Palette.secondary)
    let intervalField = NSTextField(string: "30")
    let hintLabel = label("", size: 12, color: Palette.secondary)
    let soundButton = KeyboardCheckbox(frame: .zero)
    let startButton = ActionButton("Mulai pengingat", style: .primary)
    let previewButton = ActionButton("Coba pengingat")
    private(set) var presetButtons: [ActionButton] = []
    private(set) var reminderKindButtons: [ActionButton] = []

    var keyControls: [NSView] {
        reminderKindButtons + presetButtons + [intervalField, soundButton, startButton, previewButton]
    }

    init() {
        super.init(fill: Palette.background)
        placeTimerPanel(caption: captionLabel, countdown: countdownLabel, status: statusLabel,
                        primary: startButton, secondary: previewButton, in: self)
        countdownLabel.setAccessibilityLabel("Waktu menuju pengingat berikutnya")
        buildRows()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    func render(_ state: SettingsViewState) {
        countdownLabel.stringValue = state.countdown
        captionLabel.stringValue = state.caption
        statusLabel.stringValue = state.status
        startButton.title = state.primaryTitle
        startButton.needsDisplay = true
        hintLabel.stringValue = state.hint
        hintLabel.textColor = state.hasInputError ? Palette.adaptive(0xA63E17, 0xF1A379) : Palette.secondary
        soundButton.state = state.soundEnabled ? .on : .off
        if !state.isEditingInterval { intervalField.stringValue = state.intervalInput }
        for (button, option) in zip(reminderKindButtons, SettingsViewState.reminderOptions) {
            let selected = option.kind == state.selectedReminderKind
            button.style = selected ? .selected : .segment
            button.setAccessibilityLabel("\(option.title)\(selected ? ", dipilih" : "")")
        }
        for button in presetButtons {
            let selected = button.tag == state.selectedInterval
            button.style = selected ? .selected : .segment
            button.setAccessibilityLabel("\(button.tag) menit\(selected ? ", dipilih" : "")")
        }
    }

    private func buildRows() {
        let x = SettingsGrid.controlX
        var y = SettingsGrid.rowsY
        placeRowLabel("Ingatkan untuk", in: self, y: y)
        let options = SettingsViewState.reminderOptions
        reminderKindButtons = placeSegments(options.map(\.title), in: self, x: x, y: y, width: SettingsGrid.controlWidth)
        for (button, option) in zip(reminderKindButtons, options) {
            button.identifier = NSUserInterfaceItemIdentifier(option.kind.rawValue)
        }

        y += 48
        placeRowLabel("Setiap", in: self, y: y)
        let presets = SettingsViewState.presetMinutes
        presetButtons = placeSegments(presets.map(String.init), in: self, x: x, y: y, width: 176)
        for (button, minutes) in zip(presetButtons, presets) { button.tag = minutes }
        intervalField.font = .systemFont(ofSize: 14, weight: .medium)
        intervalField.alignment = .center
        intervalField.isBezeled = true
        intervalField.bezelStyle = .roundedBezel
        intervalField.focusRingType = .exterior
        intervalField.setAccessibilityLabel("Interval pengingat dalam menit, 1 sampai 180")
        place(intervalField, in: self, x + 186, y + 3, 58, 28)
        place(label("menit", color: Palette.secondary), in: self, x + 250, y + 9, 38, 20)
        place(hintLabel, in: self, x, y + 40, SettingsGrid.controlWidth, 32)

        y += 84
        placeRowLabel("Suara", in: self, y: y)
        soundButton.setButtonType(.switch)
        soundButton.title = "Bunyikan saat mengingatkan"
        soundButton.font = .systemFont(ofSize: 13)
        place(soundButton, in: self, x, y + 5, SettingsGrid.controlWidth, 26)
    }
}
