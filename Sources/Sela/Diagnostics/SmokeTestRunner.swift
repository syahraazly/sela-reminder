import AppKit
import SelaCore

@MainActor
final class SmokeTestRunner {
    let coordinator: AppCoordinator
    private let preferences: UserDefaults
    private let clock: SmokeTestClock
    private let isOffscreen: Bool

    init(isOffscreen: Bool) {
        self.isOffscreen = isOffscreen
        guard let preferences = UserDefaults(suiteName: "local.dummy.sela.smoke") else {
            preconditionFailure("Could not create isolated smoke-test preferences")
        }
        preferences.removePersistentDomain(forName: "local.dummy.sela.smoke")
        self.preferences = preferences
        let clock = SmokeTestClock()
        self.clock = clock
        let store = UserDefaultsReminderPreferences(defaults: preferences)
        let viewModel = ReminderViewModel(preferences: store, now: { clock.now })
        let pomodoro = PomodoroViewModel(preferences: UserDefaultsPomodoroPreferences(defaults: preferences),
                                         now: { clock.now })
        coordinator = AppCoordinator(viewModel: viewModel, pomodoro: pomodoro,
                                     islandPreferences: UserDefaultsIslandPreferences(defaults: preferences),
                                     isOffscreen: isOffscreen, isTesting: true)
    }

    func run() {
        let viewModel = coordinator.viewModel
        let settings = coordinator.settingsController
        let island = coordinator.islandController
        let settingsWindow = settings.window
        let settingsSurface = settings.contentView
        let islandSurface = island.contentView
        let panel = island.panel
        let intervalField = settingsSurface.intervalField
        let startButton = settingsSurface.startButton
        let previewButton = settingsSurface.previewButton
        let presetButtons = settingsSurface.presetButtons
        let soundButton = settingsSurface.soundButton
        let islandPrimary = islandSurface.primaryButton
        let islandSecondary = islandSurface.secondaryButton
        var log: [String] = []
        if isOffscreen {
            log.append("INFO: Offscreen AppKit run. Physical display, menu bar, Spaces, and fullscreen placement require an interactive desktop check.")
        }
        var failed = false
        func check(_ condition: @autoclosure () -> Bool, _ message: String) {
            let passed = condition()
            log.append("\(passed ? "PASS" : "FAIL"): \(message)")
            if !passed { failed = true }
        }
        func applyInterval() -> Bool { viewModel.commitInterval(intervalField.stringValue) }

        let output: URL
        if let index = CommandLine.arguments.firstIndex(of: "--smoke-output"),
           CommandLine.arguments.indices.contains(index + 1) {
            output = URL(fileURLWithPath: CommandLine.arguments[index + 1], isDirectory: true)
        } else {
            output = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
                .appendingPathComponent("docs/previews", isDirectory: true)
        }
        do {
            try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
            settings.show()
            settingsWindow.displayIfNeeded()
            check(viewModel.state == .idle, "First launch is idle")
            check(viewModel.intervalMinutes == 30, "Default interval is 30 minutes")
            check(settingsWindow.title == "Sela", "Settings window uses the Sela name")
            check(islandSurface.leftButton.title == "Sela", "Island uses the Sela name")
            check(NSApp.mainMenu?.items.first?.submenu?.items.contains(where: { $0.title == "Keluar dari Sela" }) == true,
                  "Application menu uses the Sela name")
            try snapshot(settingsSurface, to: output.appendingPathComponent("settings-idle.png"))
            for button in presetButtons {
                button.performClick(nil)
                check(viewModel.intervalMinutes == button.tag, "Preset \(button.tag) updates interval")
                check(preferences.integer(forKey: "intervalMinutes") == button.tag, "Preset \(button.tag) persists")
            }
            intervalField.stringValue = "abc"
            intervalField.performClick(nil)
            _ = NSApp.sendAction(intervalField.action!, to: intervalField.target, from: intervalField)
            check(settingsSurface.hintLabel.stringValue.contains("Isi angka"), "Invalid input shows useful error")
            check(viewModel.intervalMinutes == 60, "Invalid input preserves interval")
            try snapshot(settingsSurface, to: output.appendingPathComponent("settings-invalid-input.png"))
            for invalid in ["0", "181", "", "1.5", "999999999999999999999"] {
                intervalField.stringValue = invalid
                check(!applyInterval(), "Reject invalid interval '\(invalid)'")
            }
            intervalField.stringValue = "22"
            _ = NSApp.sendAction(intervalField.action!, to: intervalField.target, from: intervalField)
            check(viewModel.intervalMinutes == 22, "Custom interval applies")
            check(preferences.integer(forKey: "intervalMinutes") == 22, "Custom interval persists")
            startButton.performClick(nil)
            check(viewModel.state == .running, "Start button starts timer")
            check(!settings.presentationRequested && !settingsWindow.isVisible, "Starting the timer closes settings")
            settings.show()
            let deadline = viewModel.nextReminderDate
            previewButton.performClick(nil)
            check(viewModel.isPreviewing, "Preview opens reminder")
            check(viewModel.island.subtitle == "Rilekskan bahu dan sesuaikan posisi dudukmu.",
                  "Posture preview shows the actual reminder message")
            check(viewModel.nextReminderDate == deadline, "Preview preserves scheduled deadline")
            check(panel.frame.height > 100, "Island expands for preview")
            panel.displayIfNeeded()
            try snapshot(islandSurface, to: output.appendingPathComponent("island-preview.png"))
            islandSecondary.performClick(nil)
            check(settings.presentationRequested, "Preview settings button requests settings")
            islandPrimary.performClick(nil)
            check(!viewModel.isPreviewing && viewModel.state == .running, "Close preview preserves running timer")
            check(viewModel.nextReminderDate == deadline, "Closing preview preserves deadline")
            try snapshot(islandSurface, to: output.appendingPathComponent("island-compact.png"))
            startButton.performClick(nil)
            check(viewModel.state == .paused, "Pause button pauses timer")
            check(settings.presentationRequested, "Pausing keeps settings open")
            try snapshot(settingsSurface, to: output.appendingPathComponent("settings-paused.png"))
            let remaining = viewModel.remaining
            startButton.performClick(nil)
            check(viewModel.state == .running, "Resume button resumes timer")
            check(abs(viewModel.remaining - remaining) < 1, "Resume preserves remaining seconds")
            soundButton.performClick(nil)
            check(viewModel.soundEnabled, "Sound checkbox enables and persists sound")
            soundButton.performClick(nil)
            check(!viewModel.soundEnabled, "Sound checkbox disables sound")
            islandSurface.leftButton.performClick(nil)
            check(panel.frame.height > 100, "Left island wing opens controls")
            islandPrimary.performClick(nil)
            check(viewModel.state == .paused, "Island primary pauses running timer")
            islandSurface.rightButton.performClick(nil)
            check(panel.frame.height > 100, "Right island wing opens controls")
            islandPrimary.performClick(nil)
            check(viewModel.state == .running, "Island primary resumes paused timer")
            island.open()
            islandSecondary.performClick(nil)
            check(settings.presentationRequested, "Island settings button requests settings")
            panel.cancelOperation(nil)
            check(panel.frame.height < 100, "Escape collapses island")
            viewModel.preview()
            panel.cancelOperation(nil)
            check(!viewModel.isPreviewing, "Escape closes preview")
            check(startButton.acceptsFirstResponder && previewButton.acceptsFirstResponder, "Action buttons accept keyboard focus")
            check(startButton.focusRingType == .exterior, "Action buttons keep visible focus rings")
            check(presetButtons.first?.nextKeyView === presetButtons[1], "Tab order follows preset order")
            check(previewButton.nextKeyView === settings.optionsView.resetButton
                  && settings.optionsView.quitButton.nextKeyView === settings.tabButtons.first
                  && settings.tabButtons.last?.nextKeyView === settingsSurface.reminderKindButtons.first, "Tab order wraps through controls")
            settingsWindow.makeFirstResponder(settingsSurface.reminderKindButtons[0])
            settingsWindow.selectNextKeyView(nil)
            check(settingsWindow.firstResponder === settingsSurface.reminderKindButtons[1], "Tab reaches second reminder kind")
            settingsWindow.selectNextKeyView(nil)
            check(settingsWindow.firstResponder === presetButtons[0], "Tab reaches interval presets after reminder kinds")
            settingsWindow.makeFirstResponder(presetButtons[0])
            settingsWindow.selectNextKeyView(nil)
            check(settingsWindow.firstResponder === presetButtons[1], "Tab moves focus to next preset")
            settingsWindow.makeFirstResponder(intervalField)
            intervalField.currentEditor()?.doCommand(by: #selector(NSResponder.insertTab(_:)))
            check(settingsWindow.firstResponder === soundButton, "Tab reaches sound checkbox after interval input")
            settingsWindow.selectNextKeyView(nil)
            check(settingsWindow.firstResponder === startButton, "Tab reaches primary action after sound checkbox")
            if let enter = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                timestamp: 0, windowNumber: settingsWindow.windowNumber, context: nil,
                characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36) {
                check(startButton.performKeyEquivalent(with: enter), "Enter activates primary action")
                check(viewModel.state == .paused, "Keyboard activation pauses timer")
                startButton.performClick(nil)
            } else { check(false, "Could not create keyboard event") }
            intervalField.stringValue = "30"
            _ = applyInterval()
            settingsWindow.makeFirstResponder(startButton)
            settingsWindow.appearance = NSAppearance(named: .aqua)
            settingsSurface.needsDisplay = true
            settingsWindow.displayIfNeeded()
            try snapshot(settingsSurface, to: output.appendingPathComponent("settings-light.png"))
            settingsWindow.appearance = NSAppearance(named: .darkAqua)
            settingsSurface.needsDisplay = true
            settingsWindow.displayIfNeeded()
            try snapshot(settingsSurface, to: output.appendingPathComponent("settings-dark.png"))
            settingsWindow.appearance = nil
            settingsWindow.cancelOperation(nil)
            check(!settings.presentationRequested, "Escape dismisses settings")
            check(viewModel.state == .running, "Closing settings leaves timer running")
            settings.show()
            check(settings.presentationRequested, "Reopen requests settings")
            log.append(contentsOf: try verifyReminderControls(output: output))
            log.append(contentsOf: try verifyWaterReminder(output: output))
            log.append(contentsOf: try verifyPomodoro(output: output))
            log.append(contentsOf: try verifyIslandSize(output: output))
            log.append(contentsOf: try verifyLyrics(output: output))
            check(!log.contains(where: { $0.hasPrefix("FAIL") }), "All real reminder controls pass")
        } catch {
            failed = true
            log.append("FAIL: \(error)")
        }
        let result = log.joined(separator: "\n") + "\n"
        print(result)
        do { try result.write(to: output.appendingPathComponent("smoke-test.txt"), atomically: true, encoding: .utf8) }
        catch { failed = true; print("FAIL: Could not write smoke-test report: \(error)") }
        preferences.removePersistentDomain(forName: "local.dummy.sela.smoke")
        fflush(nil)
        exit(failed ? 1 : 0)
    }

    private func snapshot(_ view: NSView, to url: URL) throws {
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds),
              let data = render(view, into: bitmap) else {
            throw NSError(domain: "Sela.Smoke", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "Could not render view as PNG"])
        }
        try data.write(to: url)
    }

    private func render(_ view: NSView, into bitmap: NSBitmapImageRep) -> Data? {
        view.cacheDisplay(in: view.bounds, to: bitmap)
        return bitmap.representation(using: .png, properties: [:])
    }

    private func verifyReminderControls(output: URL) throws -> [String] {
        let viewModel = coordinator.viewModel
        let island = coordinator.islandController
        viewModel.commitInterval("1")
        var results: [String] = []
        func check(_ condition: Bool, _ message: String) {
            results.append("\(condition ? "PASS" : "FAIL"): \(message)")
        }
        clock.advance(seconds: 60)
        viewModel.tick()
        check(viewModel.state == .reminding, "Elapsed timer opens real reminder")
        check(island.contentView.primaryButton.title == "Sudah tegak", "Real reminder exposes acknowledgement")
        island.panel.displayIfNeeded()
        try snapshot(island.contentView, to: output.appendingPathComponent("island-reminder.png"))
        island.contentView.secondaryButton.performClick(nil)
        check(viewModel.state == .running && viewModel.remaining == 300, "Snooze button schedules five minutes")
        clock.advance(seconds: 300)
        viewModel.tick()
        island.contentView.primaryButton.performClick(nil)
        check(viewModel.state == .running && viewModel.remaining == 60, "Acknowledgement restarts chosen interval")
        clock.advance(seconds: 60)
        viewModel.tick()
        coordinator.settingsController.contentView.startButton.performClick(nil)
        check(viewModel.state == .running && viewModel.remaining == 60, "Settings acknowledges reminder")
        clock.advance(seconds: 60)
        viewModel.tick()
        island.panel.cancelOperation(nil)
        check(viewModel.state == .running && viewModel.remaining == 300, "Escape snoozes real reminder")
        return results
    }

    private func verifyLyrics(output: URL) throws -> [String] {
        let lyrics = coordinator.lyrics
        let settings = coordinator.settingsController
        let island = coordinator.islandController
        var results: [String] = []
        func check(_ condition: Bool, _ message: String) {
            results.append("\(condition ? "PASS" : "FAIL"): \(message)")
        }
        coordinator.island.resetSize()
        let compactHeight = island.panel.frame.height
        settings.optionsView.lyricsButton.performClick(nil)
        check(lyrics.isEnabled && preferences.bool(forKey: "lyricsEnabled"), "Lyrics checkbox enables and persists lyrics")
        check(island.panel.frame.height == compactHeight, "Island keeps its height without lyrics")
        let parsed = SpotifyService.parsePlayback("spotify:track:a\u{1F}Judul\u{1F}Artis\u{1F}Album\u{1F}200000\u{1F}1500\n")
        check(parsed?.duration == 200 && parsed?.position == 1.5, "Spotify playback is parsed")
        lyrics.updatePlayback(parsed)
        if let sample = SyncedLyrics(lrc: "[00:01.00] Ini contoh baris lirik untuk pengujian") {
            lyrics.receive(.found(sample), trackID: "spotify:track:a")
        }
        check(island.panel.frame.height > compactHeight, "Island grows to show the lyric")
        try snapshot(island.contentView, to: output.appendingPathComponent("island-lyrics-compact.png"))
        let long = "Ini contoh satu baris lirik yang sangat panjang supaya terlihat apakah teksnya turun ke baris berikutnya dan tidak terpotong"
        if let sample = SyncedLyrics(lrc: "[00:01.00] Baris pendek\n[00:02.00] \(long)") {
            lyrics.receive(.found(sample), trackID: "spotify:track:a")
        }
        for percent in [80, 100, 150] {
            let factor = Double(percent) / 100
            coordinator.island.resize(IslandSize(width: factor, height: factor), expanded: false)
            lyrics.updatePlayback(parsed)
            let height = island.panel.frame.height
            try snapshot(island.contentView, to: output.appendingPathComponent("lyrics-\(percent)-short.png"))
            lyrics.updatePlayback(SpotifyService.parsePlayback("spotify:track:a\u{1F}Judul\u{1F}Artis\u{1F}Album\u{1F}200000\u{1F}2500"))
            check(lyrics.currentLine == long && island.panel.frame.height == height,
                  "Island height stays steady between short and long lyrics at \(percent)%")
            try snapshot(island.contentView, to: output.appendingPathComponent("lyrics-\(percent)-long.png"))
            check(showsWholeText(island.contentView.lyricLabel), "Long lyric is not cut off at \(percent)%")
        }
        coordinator.island.resetSize()
        coordinator.pomodoro.startFocus()
        island.open()
        try snapshot(island.contentView, to: output.appendingPathComponent("island-lyrics-pomodoro.png"))
        coordinator.pomodoro.stop()
        try snapshot(settings.rootView, to: output.appendingPathComponent("settings-lyrics.png"))
        settings.optionsView.lyricsButton.performClick(nil)
        check(!lyrics.isEnabled && lyrics.currentLine == nil, "Lyrics can be turned off")
        check(settings.optionsView.quitButton.action == #selector(NSApplication.terminate(_:)), "Settings has a quit button")
        check(island.contentView.menu?.items.contains { $0.title == "Keluar dari Sela" } == true
              && island.contentView.leftButton.menu != nil, "Island right-click menu can quit")
        return results
    }

    /// Draws the text at its real size and again with spare height; cut text would leave fewer drawn rows.
    private func showsWholeText(_ view: WrappedTextView) -> Bool {
        func drawnRows(extraHeight: CGFloat) -> Int {
            let copy = WrappedTextView(color: .black)
            copy.show(view.text, font: view.font)
            copy.frame = NSRect(x: 0, y: 0, width: view.frame.width, height: view.frame.height + extraHeight)
            guard let bitmap = copy.bitmapImageRepForCachingDisplay(in: copy.bounds) else { return -1 }
            copy.cacheDisplay(in: copy.bounds, to: bitmap)
            return (0..<bitmap.pixelsHigh).filter { y in
                (0..<bitmap.pixelsWide).contains { (bitmap.colorAt(x: $0, y: y)?.alphaComponent ?? 0) > 0.3 }
            }.count
        }
        let rows = drawnRows(extraHeight: 0)
        return rows > 0 && rows == drawnRows(extraHeight: 60)
    }

    private func verifyIslandSize(output: URL) throws -> [String] {
        let island = coordinator.islandController
        let view = island.contentView
        let panel = island.panel
        var results: [String] = []
        func check(_ condition: Bool, _ message: String) {
            results.append("\(condition ? "PASS" : "FAIL"): \(message)")
        }
        func drag(_ edges: IslandView.Edges, _ x: CGFloat, _ y: CGFloat) {
            island.beginResize(edges, at: .zero)
            // Several steps, as in a real drag, to catch errors that add up.
            for step in 1...10 { island.continueResize(to: NSPoint(x: x * CGFloat(step) / 10, y: y * CGFloat(step) / 10)) }
            island.endResize()
        }
        func near(_ a: CGFloat, _ b: CGFloat) -> Bool { abs(a - b) < 1.5 }
        func shoot(_ name: String) throws { try snapshot(view, to: output.appendingPathComponent("resize-\(name).png")) }
        let compact = panel.frame
        check(view.resizeEdges(at: NSPoint(x: 2, y: 10)) == .left
              && view.resizeEdges(at: NSPoint(x: view.bounds.midX, y: view.bounds.maxY - 2)) == .bottom
              && view.resizeEdges(at: NSPoint(x: view.bounds.maxX - 4, y: view.bounds.maxY - 4)) == [.right, .bottom]
              && view.resizeEdges(at: NSPoint(x: 40, y: 15)).isEmpty, "Island edges and corners can be grabbed")
        check(view.hitTest(view.convert(NSPoint(x: 2, y: 10), to: view.superview)) === view, "Grabbing an edge does not press a button")
        drag(.right, 60, 0)
        check(near(panel.frame.width, compact.width + 120) && near(panel.frame.midX, compact.midX)
              && near(panel.frame.height, compact.height), "Dragging a side widens the closed island only")
        view.highlight(.right)
        try shoot("compact-wide")
        view.highlight([])
        drag(.bottom, 0, -20)
        check(near(panel.frame.height, compact.height + 20) && panel.frame.maxY == compact.maxY,
              "Dragging the bottom edge makes the closed island taller")
        try shoot("compact-tall")
        coordinator.pomodoro.setMusicEnabled(false)
        coordinator.pomodoro.startFocus()
        island.open()
        let open = panel.frame
        check(near(open.width, 480), "The open island keeps its own size")
        func quitIsUsable() -> Bool {
            let quit = view.quitButton
            let center = view.convert(NSPoint(x: quit.frame.midX, y: quit.frame.midY), to: view.superview)
            return !quit.isHidden && view.hitTest(center) === quit && quit.target === island
                && view.rightButton.isHidden
        }
        func settingsIsUsable() -> Bool {
            let gear = view.settingsButton
            let center = view.convert(NSPoint(x: gear.frame.midX, y: gear.frame.midY), to: view.superview)
            return !gear.isHidden && view.hitTest(center) === gear && gear.frame.maxX < view.quitButton.frame.minX
                && gear.frame.minX >= (view.bounds.width + 200) / 2
        }
        check(settingsIsUsable(), "Open island has a settings button")
        check(quitIsUsable(), "Open island has a quit button")
        check(!island.acceptsCornerClicks, "Corner buttons ignore the double click that opened the island")
        for (name, edges, x, y) in [("wide", IslandView.Edges.left, CGFloat(-150), CGFloat(0)), ("tall", .bottom, 0, -140),
                                    ("large", [.right, .bottom], 160, -160), ("small", [.right, .bottom], -400, 400)] {
            coordinator.island.resetSize()
            drag(edges, x, y)
            if name != "small" {
                check(near(panel.frame.width, open.width + abs(x) * 2) && near(panel.frame.height, open.height - y)
                      && near(panel.frame.midX, open.midX) && panel.frame.maxY == open.maxY, "Open island follows the pointer: \(name)")
            } else { check(panel.frame.width >= 380 && panel.frame.height > 150, "Open island stops at a usable minimum") }
            check(quitIsUsable() && settingsIsUsable(), "Corner buttons fit the open island: \(name)")
            if name == "large" { view.highlight(edges) }
            try shoot(name)
            view.highlight([])
        }
        let settings = coordinator.settingsController
        settings.window.onEscape?()
        settings.select(.reminder)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: NSEvent.doubleClickInterval + 0.1))
        view.settingsButton.performClick(nil)
        check(settings.presentationRequested && !settings.pomodoroController.contentView.isHidden,
              "Island settings button opens the matching tab")
        check(coordinator.pomodoro.state == .focusing && !coordinator.island.state.isExpanded,
              "Opening settings keeps the timer running and closes the island")
        island.open()
        drag(.right, 5_000, 0)
        check(NSScreen.main.map { panel.frame.width <= $0.frame.width } ?? true, "Island never exceeds the screen")
        coordinator.island.resetSize()
        let screen = NSScreen.main?.frame ?? NSRect(x: 0, y: 0, width: 1512, height: 982)
        func move(_ x: CGFloat, _ y: CGFloat) {
            island.beginMove(at: .zero)
            for step in 1...10 { island.continueMove(to: NSPoint(x: x * CGFloat(step) / 10, y: y * CGFloat(step) / 10)) }
            island.endMove()
        }
        let docked = panel.frame
        move(150, -200)
        check(near(panel.frame.midX, docked.midX + 150) && near(panel.frame.maxY, docked.maxY - 200)
              && panel.frame.size == docked.size && view.isFloating, "Open island can be moved")
        try shoot("moved-open")
        coordinator.island.close()
        check(near(panel.frame.midX, docked.midX + 150) && near(panel.frame.maxY, docked.maxY - 200),
              "Closing the island keeps it where it was moved")
        try shoot("moved-compact")
        move(9_000, -9_000)
        check(near(panel.frame.maxX, screen.maxX) && near(panel.frame.minY, screen.minY), "Moved island stays on screen")
        island.open()
        check(screen.insetBy(dx: -1, dy: -1).contains(panel.frame), "Opening near a corner stays on screen")
        coordinator.island.close()
        coordinator.island.move(to: IslandPosition(x: 30, y: 8))
        check(near(panel.frame.midX, docked.midX) && panel.frame.maxY == docked.maxY && !view.isFloating,
              "Island snaps back to the top center")

        // Real events through the panel: a press is a click, unless the pointer moves first.
        func press(at point: NSPoint, pointers: [NSPoint]) {
            func event(_ type: NSEvent.EventType) -> NSEvent? {
                NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                   windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)
            }
            guard let down = event(.leftMouseDown), let dragged = event(.leftMouseDragged), let up = event(.leftMouseUp) else { return }
            var remaining = pointers
            panel.pointerLocation = { remaining.count > 1 ? remaining.removeFirst() : remaining[0] }
            for _ in 0..<max(0, pointers.count - 2) { NSApp.postEvent(dragged, atStart: false) }
            NSApp.postEvent(up, atStart: false)
            panel.sendEvent(down)
            panel.pointerLocation = { NSEvent.mouseLocation }
        }
        let title = view.convert(NSPoint(x: view.leftButton.frame.midX, y: view.leftButton.frame.midY), to: nil)
        press(at: title, pointers: [.zero, NSPoint(x: 0, y: -40), NSPoint(x: 0, y: -90)])
        check(near(panel.frame.maxY, docked.maxY - 90) && !coordinator.island.state.isExpanded,
              "Dragging on a button moves the island without pressing it")
        press(at: title, pointers: [.zero, NSPoint(x: 1, y: 1)])
        check(coordinator.island.state.isExpanded && near(panel.frame.maxY, docked.maxY - 90), "A click still opens the island")
        let primary = view.convert(NSPoint(x: view.primaryButton.frame.midX, y: view.primaryButton.frame.midY), to: nil)
        press(at: primary, pointers: [.zero, .zero])
        check(coordinator.pomodoro.state == .paused, "A click presses the button under the pointer once")
        coordinator.island.close()
        coordinator.pomodoro.stop()
        drag([.right, .bottom], -300, -100)
        check(preferences.object(forKey: "islandExpandedWidth") != nil
              && UserDefaultsIslandPreferences(defaults: preferences).position.y == 90, "Island size and position persist")
        coordinator.settingsController.optionsView.resetButton.performClick(nil)
        check(coordinator.island.state.isExpanded == !view.quitButton.isHidden, "Quit button shows only when open")
        check(!coordinator.island.hasCustomLayout && near(panel.frame.width, compact.width)
              && panel.frame.maxY == compact.maxY, "Reset restores the default size and position")
        return results
    }

    private func verifyPomodoro(output: URL) throws -> [String] {
        let pomodoro = coordinator.pomodoro
        let settings = coordinator.settingsController
        let island = coordinator.islandController
        let view = settings.pomodoroController.contentView
        var results: [String] = []
        func check(_ condition: Bool, _ message: String) {
            results.append("\(condition ? "PASS" : "FAIL"): \(message)")
        }
        settings.tabButtons[1].performClick(nil)
        check(!view.isHidden && settings.contentView.isHidden, "Pomodoro tab replaces reminder settings")
        view.linkField.stringValue = "https://example.com"
        pomodoro.updateLinkInput(view.linkField.stringValue)
        view.startButton.performClick(nil)
        check(pomodoro.state == .idle && pomodoro.settings.hasError, "Invalid Spotify link shows an error")
        check(settings.presentationRequested, "An invalid link keeps settings open")
        try snapshot(settings.rootView, to: output.appendingPathComponent("pomodoro-invalid-link.png"))
        pomodoro.updateLinkInput("https://open.spotify.com/playlist/37i9dQZF1DX8Uebhn9wzrS?si=abc")
        view.startButton.performClick(nil)
        check(pomodoro.state == .focusing, "Pomodoro start button starts focus")
        check(!settings.presentationRequested, "Starting focus closes settings")
        check(pomodoro.settings.musicEnabled, "Adding a Spotify link enables music")
        pomodoro.updateNowPlaying("Judul lagu contoh · Nama artis")
        check(island.contentView.rightButton.title == "25:00", "Island shows the focus countdown")
        try snapshot(island.contentView, to: output.appendingPathComponent("island-pomodoro-compact.png"))
        let previousButton = island.contentView.previousButton
        let nextButton = island.contentView.nextButton
        var changes: [String] = []
        coordinator.island.onNextTrack = { changes.append("next") }
        coordinator.island.onPreviousTrack = { changes.append("previous") }
        func trackButtonsAreClickable() -> Bool {
            [previousButton, nextButton].allSatisfy { button in
                let center = NSPoint(x: button.frame.midX, y: button.frame.midY)
                let hit = island.contentView.hitTest(island.contentView.convert(center, to: island.contentView.superview))
                return !button.isHidden && hit === button
            } && previousButton.frame.midX < island.contentView.bounds.midX && nextButton.frame.midX > island.contentView.bounds.midX
        }
        for width in [0.75, 1, 2] {
            coordinator.island.resize(IslandSize(width: width), expanded: false)
            check(trackButtonsAreClickable(), "Closed island has clickable track buttons at width \(width)")
        }
        coordinator.island.resetSize()
        previousButton.performClick(nil)
        nextButton.performClick(nil)
        check(changes == ["previous", "next"] && island.panel.frame.height < 100, "Track buttons work without opening the island")
        for title in ["Lagu berikutnya", "Lagu sebelumnya"] {
            if let menu = island.contentView.menu, let index = menu.items.firstIndex(where: { $0.title == title }) {
                menu.performActionForItem(at: index)
            }
        }
        check(changes == ["previous", "next", "next", "previous"], "Track menu items work")
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            settings.window.appearance = NSAppearance(named: appearance)
            try snapshot(settings.rootView, to: output.appendingPathComponent("pomodoro-\(name).png"))
        }
        settings.window.appearance = nil
        island.contentView.leftButton.performClick(nil)
        check(island.panel.frame.height > 100, "Island opens pomodoro controls")
        let fish = island.contentView.goldfishView
        check(!fish.isHidden && !fish.isAnimating, "Goldfish appears, and stays still when animations are off")
        for index in 0..<6 {
            try snapshot(fish, to: output.appendingPathComponent("goldfish-\(index).png"))
            for _ in 0..<20 { fish.advance() }
        }
        try snapshot(island.contentView, to: output.appendingPathComponent("island-pomodoro-focus.png"))
        check(trackButtonsAreClickable(), "Open island has clickable track buttons")
        nextButton.performClick(nil)
        check(changes.count == 5 && pomodoro.state == .focusing, "Next track keeps the focus session running")
        clock.advance(seconds: 1_500)
        pomodoro.updateNowPlaying(nil)
        pomodoro.tick()
        check(previousButton.isHidden && nextButton.isHidden, "Track buttons hide when music stops")
        check(pomodoro.state == .onBreak && pomodoro.alarm == .focusEnded, "Finished focus starts break and alarm")
        try snapshot(island.contentView, to: output.appendingPathComponent("island-pomodoro-break.png"))
        island.contentView.primaryButton.performClick(nil)
        check(pomodoro.alarm == nil && pomodoro.state == .onBreak, "Island button silences the alarm")
        check(island.panel.frame.height < 100, "Silencing the alarm collapses the island")
        check(fish.isHidden, "Goldfish hides with the collapsed island")
        clock.advance(seconds: 300)
        pomodoro.tick()
        check(pomodoro.alarm == .breakEnded, "Finished break sounds the alarm")
        try snapshot(island.contentView, to: output.appendingPathComponent("island-pomodoro-done.png"))
        island.contentView.secondaryButton.performClick(nil)
        check(!pomodoro.isActive, "Finishing returns the island to reminders")
        settings.tabButtons[0].performClick(nil)
        check(view.isHidden && !settings.contentView.isHidden, "Reminder tab restores reminder settings")
        return results
    }

    private func verifyWaterReminder(output: URL) throws -> [String] {
        let viewModel = coordinator.viewModel
        let settings = coordinator.settingsController
        let island = coordinator.islandController
        var results: [String] = []
        func check(_ condition: Bool, _ message: String) {
            results.append("\(condition ? "PASS" : "FAIL"): \(message)")
        }
        let deadline = viewModel.nextReminderDate
        settings.contentView.reminderKindButtons[1].performClick(nil)
        check(viewModel.reminderKind == .water, "Water selector changes active reminder kind")
        check(preferences.string(forKey: "reminderKind") == "water", "Water reminder choice persists")
        check(viewModel.nextReminderDate == deadline, "Changing reminder kind preserves timer deadline")
        check(viewModel.menuBar.symbolName == "drop", "Water reminder selects a relevant menu bar symbol")
        check(settings.contentView.reminderKindButtons[1].style == .selected, "Water selector shows selected state")
        settings.window.appearance = NSAppearance(named: .aqua)
        try snapshot(settings.contentView, to: output.appendingPathComponent("settings-water-light.png"))
        settings.window.appearance = NSAppearance(named: .darkAqua)
        try snapshot(settings.contentView, to: output.appendingPathComponent("settings-water-dark.png"))
        settings.window.appearance = nil
        settings.contentView.previewButton.performClick(nil)
        check(viewModel.isPreviewing && viewModel.island.heading == "Yuk, minum air putih.", "Water preview uses selected message")
        check(viewModel.island.subtitle == "Ambil jeda sebentar untuk minum air putih.", "Water preview shows the actual reminder message")
        check(island.contentView.primaryButton.title == "Tutup contoh", "Preview closes with a clear Indonesian label")
        try snapshot(island.contentView, to: output.appendingPathComponent("island-water-preview.png"))
        island.contentView.primaryButton.performClick(nil)
        check(viewModel.nextReminderDate == deadline, "Closing water preview preserves deadline")
        clock.advance(seconds: viewModel.remaining)
        viewModel.tick()
        check(viewModel.state == .reminding, "Elapsed timer opens real water reminder")
        check(island.contentView.primaryButton.title == "Sudah minum", "Water reminder offers matching acknowledgement")
        try snapshot(island.contentView, to: output.appendingPathComponent("island-water-reminder.png"))
        island.contentView.primaryButton.performClick(nil)
        check(viewModel.state == .running && viewModel.remaining == 60, "Water acknowledgement starts next interval")
        settings.contentView.reminderKindButtons[0].performClick(nil)
        check(viewModel.reminderKind == .posture, "Posture selector restores posture reminder")
        check(preferences.string(forKey: "reminderKind") == "posture", "Posture reminder choice persists")
        return results
    }
}

@MainActor
private final class SmokeTestClock {
    var now = Date(timeIntervalSince1970: 1_000)
    func advance(seconds: TimeInterval) { now = now.addingTimeInterval(seconds) }
}
