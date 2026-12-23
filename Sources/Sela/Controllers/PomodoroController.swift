import AppKit
import SelaCore

@MainActor
final class PomodoroController: NSObject, NSTextFieldDelegate {
    let contentView = PomodoroView()
    var onStarted: (() -> Void)?
    private let viewModel: PomodoroViewModel

    init(viewModel: PomodoroViewModel) {
        self.viewModel = viewModel
        super.init()
        for button in contentView.focusButtons { bind(button, #selector(selectFocus(_:))) }
        for button in contentView.breakButtons { bind(button, #selector(selectBreak(_:))) }
        bind(contentView.musicButton, #selector(toggleMusic(_:)))
        bind(contentView.startButton, #selector(performPrimary(_:)))
        bind(contentView.stopButton, #selector(stop(_:)))
        contentView.linkField.delegate = self
        render()
    }

    func render() { contentView.render(viewModel.settings) }

    private func bind(_ control: NSControl, _ action: Selector) {
        control.target = self
        control.action = action
    }

    @objc private func selectFocus(_ sender: ActionButton) { viewModel.selectFocus(minutes: sender.tag) }
    @objc private func selectBreak(_ sender: ActionButton) { viewModel.selectBreak(minutes: sender.tag) }
    @objc private func toggleMusic(_ sender: NSButton) { viewModel.setMusicEnabled(sender.state == .on) }
    @objc private func performPrimary(_ sender: Any?) {
        viewModel.performPrimaryAction()
        if viewModel.state == .focusing { onStarted?() }
    }
    @objc private func stop(_ sender: Any?) { viewModel.stop() }

    func controlTextDidChange(_ obj: Notification) { viewModel.updateLinkInput(contentView.linkField.stringValue) }
    func controlTextDidEndEditing(_ obj: Notification) {
        viewModel.updateLinkInput(contentView.linkField.stringValue)
        viewModel.commitLink()
    }
}
