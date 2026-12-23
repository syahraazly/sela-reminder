import AppKit
import SelaCore

@MainActor
final class IslandWindowController: NSObject {
    let panel: IslandPanel
    let contentView = IslandView()
    private let viewModel: IslandViewModel
    private let isOffscreen: Bool
    private let animationsEnabled: Bool
    private var lastExpanded: Bool?
    private var resize: Resize?
    /// From the pointer to the top center of the island.
    private var moveOffset: NSSize?
    private var openedAt = Date.distantPast

    init(viewModel: IslandViewModel, isOffscreen: Bool, animationsEnabled: Bool) {
        self.viewModel = viewModel
        self.isOffscreen = isOffscreen
        self.animationsEnabled = animationsEnabled
        panel = IslandPanel(contentRect: NSRect(x: 0, y: 0, width: 480, height: 170),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        super.init()
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.isReleasedWhenClosed = false
        panel.contentView = contentView
        panel.onEscape = { [weak self] in self?.close() }
        contentView.onResizeBegan = { [weak self] in self?.beginResize($0, at: $1) }
        contentView.onResizeMoved = { [weak self] in self?.continueResize(to: $0) }
        contentView.onResizeEnded = { [weak self] in self?.endResize() }
        panel.canMove = { [weak self] in
            guard let view = self?.contentView else { return false }
            return view.resizeEdges(at: view.convert($0, from: nil)).isEmpty
        }
        panel.onMoveBegan = { [weak self] in self?.beginMove(at: $0) }
        panel.onMoved = { [weak self] in self?.continueMove(to: $0) }
        panel.onMoveEnded = { [weak self] in self?.endMove() }
        for button in [contentView.leftButton, contentView.rightButton] {
            button.target = self
            button.action = #selector(toggle(_:))
        }
        contentView.settingsButton.target = self
        contentView.settingsButton.action = #selector(openSettings(_:))
        contentView.quitButton.target = self
        contentView.quitButton.action = #selector(quit(_:))
        contentView.previousButton.target = self
        contentView.previousButton.action = #selector(previousTrack(_:))
        contentView.nextButton.target = self
        contentView.nextButton.action = #selector(nextTrack(_:))
        contentView.primaryButton.target = self
        contentView.primaryButton.action = #selector(performPrimary(_:))
        contentView.secondaryButton.target = self
        contentView.secondaryButton.action = #selector(performSecondary(_:))
    }

    func render() {
        guard let metrics = metrics() else { panel.orderOut(nil); return }
        let (topBand, state) = (metrics.topBand, viewModel.state)
        let layout = layout(state, metrics: metrics)
        let size = layout.size
        let frame = Self.frame(size: size, position: viewModel.position, metrics: metrics)
        contentView.isFloating = frame.maxY < metrics.screenFrame.maxY
        let shouldAnimate = lastExpanded != nil && lastExpanded != state.isExpanded && animationsEnabled
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if panel.frame != frame {
            if shouldAnimate {
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0.22
                    panel.animator().setFrame(frame, display: true)
                }
            } else { panel.setFrame(frame, display: !isOffscreen) }
        }
        if state.isExpanded && lastExpanded != true { openedAt = Date() }
        lastExpanded = state.isExpanded
        contentView.goldfishView.setAnimating(state.goldfish == .swimming && animationsEnabled
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        contentView.render(state, layout: layout, topBand: topBand)
        if !isOffscreen { panel.orderFrontRegardless() }
    }

    private struct Metrics {
        let screenFrame: NSRect
        let topBand: CGFloat
        let notchWidth: CGFloat
        /// Nil on screens without a camera housing.
        let notch: NSRect?
        var maximumWidth: CGFloat { screenFrame.width - 24 }
    }

    private struct Resize {
        let edges: IslandView.Edges
        let expanded: Bool
        let start: NSPoint
        let startFrame: NSRect
        let startSize: IslandSize
    }

    private func metrics() -> Metrics? {
        let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 })
            ?? NSScreen.main ?? NSScreen.screens.first
        guard screen != nil || isOffscreen else { return nil }
        let left = screen?.auxiliaryTopLeftArea ?? .zero
        let right = screen?.auxiliaryTopRightArea ?? .zero
        let frame = screen?.frame ?? NSRect(x: 0, y: 0, width: 1512, height: 982)
        let inset = screen?.safeAreaInsets.top ?? 0
        let notch = left.isEmpty || right.isEmpty || inset == 0 ? nil
            : NSRect(x: left.maxX, y: frame.maxY - inset, width: right.minX - left.maxX, height: inset)
        return Metrics(screenFrame: frame,
                       topBand: max(34, screen?.safeAreaInsets.top ?? 0),
                       notchWidth: left.isEmpty || right.isEmpty ? 180 : max(180, right.minX - left.maxX),
                       notch: notch)
    }

    /// Keeps the whole island on screen, and off the notch unless it is centered around it.
    private static func frame(size: NSSize, position: IslandPosition, metrics: Metrics) -> NSRect {
        let screen = metrics.screenFrame
        var frame = NSRect(x: screen.midX + position.x - size.width / 2, y: screen.maxY - position.y - size.height,
                           width: size.width, height: size.height)
        frame.origin.x = min(max(frame.minX, screen.minX), screen.maxX - size.width)
        frame.origin.y = min(max(frame.minY, screen.minY), screen.maxY - size.height)
        if position != IslandPosition(), let notch = metrics.notch, frame.intersects(notch) {
            frame.origin.y = notch.minY - size.height
        }
        return frame
    }

    func beginMove(at point: NSPoint) {
        moveOffset = NSSize(width: panel.frame.midX - point.x, height: panel.frame.maxY - point.y)
    }

    func continueMove(to point: NSPoint) {
        guard let moveOffset, let metrics = metrics() else { return }
        let screen = metrics.screenFrame
        // Saving a place that fits means the island follows as soon as the pointer turns back.
        let halfWidth = panel.frame.width / 2
        let x = min(max(point.x + moveOffset.width, screen.minX + halfWidth), screen.maxX - halfWidth)
        let top = min(max(point.y + moveOffset.height, screen.minY + panel.frame.height), screen.maxY)
        viewModel.move(to: IslandPosition(x: x - screen.midX, y: screen.maxY - top))
    }

    func endMove() { moveOffset = nil }

    /// Width and height are free; text and buttons grow only as far as both allow.
    private func layout(_ state: IslandViewState, metrics: Metrics) -> IslandView.Layout {
        let chosen = viewModel.size(expanded: state.isExpanded)
        let (fixed, base) = Self.baseWidth(expanded: state.isExpanded, metrics: metrics)
        let width = min(metrics.maximumWidth, fixed + base * chosen.width)
        let scale = min((width - fixed) / base, chosen.height)
        let content = Self.baseHeight(state, metrics: metrics) * chosen.height
        let lyric = contentView.lyricHeight(state, width: width, scale: scale)
        let height = (state.isExpanded ? metrics.topBand : 0) + content + lyric
        return IslandView.Layout(size: NSSize(width: width, height: height), contentHeight: content,
                                 lyricHeight: lyric, scale: scale)
    }

    /// The notch part of the closed island cannot shrink, so only the space beside it is resizable.
    private static func baseWidth(expanded: Bool, metrics: Metrics) -> (fixed: CGFloat, base: CGFloat) {
        expanded ? (0, 480) : (metrics.notchWidth, 156)
    }

    private static func baseHeight(_ state: IslandViewState, metrics: Metrics) -> CGFloat {
        state.isExpanded ? IslandView.expandedHeight(state) : metrics.topBand + 4
    }

    func beginResize(_ edges: IslandView.Edges, at point: NSPoint) {
        let expanded = viewModel.state.isExpanded
        resize = Resize(edges: edges, expanded: expanded, start: point, startFrame: panel.frame,
                        startSize: viewModel.size(expanded: expanded))
    }

    func continueResize(to point: NSPoint) {
        let state = viewModel.state
        // A reminder or alarm can open the island during a drag; that drag no longer applies.
        guard let resize, resize.expanded == state.isExpanded, let metrics = metrics() else { return }
        var size = resize.startSize
        if resize.edges.contains(.left) || resize.edges.contains(.right) {
            // The island stays centered, so each side moves by the same amount.
            let moved = (point.x - resize.start.x) * (resize.edges.contains(.right) ? 2 : -2)
            let (fixed, base) = Self.baseWidth(expanded: state.isExpanded, metrics: metrics)
            size.width = (min(metrics.maximumWidth, resize.startFrame.width + moved) - fixed) / base
        }
        if resize.edges.contains(.bottom) {
            size.height += (resize.start.y - point.y) / Self.baseHeight(state, metrics: metrics)
        }
        viewModel.resize(size, expanded: state.isExpanded)
    }

    func endResize() { resize = nil }

    /// Buttons need the menu too, because they handle their own right clicks.
    func setMenu(_ menu: NSMenu) {
        contentView.menu = menu
        for button in [contentView.previousButton, contentView.nextButton,
                       contentView.settingsButton, contentView.quitButton] { button.menu = menu }
        for button in [contentView.leftButton, contentView.rightButton,
                       contentView.primaryButton, contentView.secondaryButton] { button.menu = menu }
    }

    func screenChanged() { lastExpanded = nil; render() }

    func open() {
        viewModel.open()
        if !isOffscreen { panel.makeKeyAndOrderFront(nil) }
        panel.makeFirstResponder(contentView.primaryButton)
    }

    private func close() {
        viewModel.close()
        if panel.isKeyWindow { panel.resignKey() }
    }

    @objc private func toggle(_ sender: Any?) {
        viewModel.toggle()
        if viewModel.state.isExpanded {
            if !isOffscreen { panel.makeKey() }
            panel.makeFirstResponder(contentView.primaryButton)
        }
    }

    var acceptsCornerClicks: Bool { Date().timeIntervalSince(openedAt) > NSEvent.doubleClickInterval }

    /// Opening can bring the corner buttons under the pointer, so the second half of a double click must not press them.
    @objc private func quit(_ sender: Any?) {
        if acceptsCornerClicks { NSApp.terminate(nil) }
    }

    @objc private func openSettings(_ sender: Any?) {
        if acceptsCornerClicks { viewModel.openSettings() }
    }

    @objc private func previousTrack(_ sender: Any?) { viewModel.previousTrack() }
    @objc private func nextTrack(_ sender: Any?) { viewModel.nextTrack() }
    @objc private func performPrimary(_ sender: Any?) { viewModel.performPrimaryAction() }
    @objc private func performSecondary(_ sender: Any?) { viewModel.performSecondaryAction() }
}
