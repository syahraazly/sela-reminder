import AppKit
import SelaCore

@MainActor
final class IslandView: IslandSurface {
    let leftButton = ActionButton(AppIdentity.name, style: .bare)
    let rightButton = ActionButton("30:00", style: .bare)
    let settingsButton = ActionButton("", style: .islandSecondary)
    let quitButton = ActionButton("Keluar", style: .islandSecondary)
    let primaryButton = ActionButton("Sudah tegak", style: .islandPrimary)
    let secondaryButton = ActionButton("Tunda 5 menit", style: .islandSecondary)
    let previousButton = IconButton(symbol: "backward.end.fill", label: "Lagu sebelumnya")
    let nextButton = IconButton(symbol: "forward.end.fill", label: "Lagu berikutnya")
    let goldfishView = GoldfishView()
    private let headingLabel = label("Yuk, duduk lebih tegak.", size: 21, weight: .semibold, color: .white)
    private let subtitleLabel = label("Rilekskan bahu dan sesuaikan posisi dudukmu.", size: 12, color: Palette.onBlackSecondary)

    let lyricLabel = WrappedTextView(color: Palette.islandAccent)
    private var fontScale: CGFloat = 0

    struct Layout {
        let size: NSSize
        let contentHeight: CGFloat
        let lyricHeight: CGFloat
        let scale: CGFloat
    }

    struct Edges: OptionSet {
        let rawValue: Int
        static let left = Edges(rawValue: 1)
        static let right = Edges(rawValue: 2)
        static let bottom = Edges(rawValue: 4)
    }

    /// Points are in screen coordinates, because the window itself moves during a resize.
    var onResizeBegan: ((Edges, NSPoint) -> Void)?
    var onResizeMoved: ((NSPoint) -> Void)?
    var onResizeEnded: (() -> Void)?
    private(set) var highlightedEdges: Edges = []
    private var isResizing = false

    init() {
        super.init(frame: .zero)
        leftButton.symbolName = AppIdentity.symbolName
        leftButton.setAccessibilityLabel("Buka atau tutup island \(AppIdentity.name)")
        rightButton.setAccessibilityLabel("Buka status pengingat")
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
        addSubview(goldfishView)
        addSubview(settingsButton)
        settingsButton.symbolName = "gearshape.fill"
        settingsButton.setAccessibilityLabel("Buka pengaturan")
        settingsButton.toolTip = "Pengaturan"
        addSubview(quitButton)
        quitButton.setAccessibilityLabel("Keluar dari \(AppIdentity.name)")
        quitButton.toolTip = "Keluar dari \(AppIdentity.name)"
        for child in [leftButton, rightButton, headingLabel, subtitleLabel, primaryButton, secondaryButton] {
            addSubview(child)
        }
        for child in [lyricLabel, previousButton, nextButton] { addSubview(child) }
        applyFonts(scale: 1)
        subtitleLabel.cell?.truncatesLastVisibleLine = true
        leftButton.nextKeyView = rightButton
        rightButton.nextKeyView = primaryButton
        primaryButton.nextKeyView = secondaryButton
        secondaryButton.nextKeyView = previousButton
        previousButton.nextKeyView = nextButton
        nextButton.nextKeyView = settingsButton
        settingsButton.nextKeyView = quitButton
        quitButton.nextKeyView = leftButton
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    /// The top band follows the notch when open. Content scales, and any spare room goes to spacing and the goldfish.
    func render(_ state: IslandViewState, layout: Layout, topBand: CGFloat) {
        let size = layout.size
        let scale = layout.scale
        frame.size = size
        needsDisplay = true
        applyFonts(scale: scale)
        let width = size.width
        let wingHeight = (state.isExpanded ? topBand : layout.contentHeight - 4) - 2
        leftButton.frame = NSRect(x: 8 * scale, y: 2, width: 66 * scale, height: wingHeight)
        rightButton.frame = NSRect(x: width - 76 * scale, y: 2, width: 68 * scale, height: wingHeight)
        let margin = 24 * scale
        // Open, the heading already tells the time, so the right corner holds settings and quit instead.
        rightButton.isHidden = state.isExpanded
        settingsButton.isHidden = !state.isExpanded
        quitButton.isHidden = !state.isExpanded
        leftButton.isLeadingAligned = state.isExpanded
        if state.isExpanded {
            leftButton.frame.origin.x = margin
            let quitSize = NSSize(width: max(48, 58 * scale), height: min(wingHeight, 24 * scale))
            quitButton.frame = NSRect(x: width - margin - quitSize.width, y: 2 + (wingHeight - quitSize.height) / 2,
                                      width: quitSize.width, height: quitSize.height)
            let settingsWidth = max(28, 30 * scale)
            settingsButton.frame = NSRect(x: quitButton.frame.minX - 6 * scale - settingsWidth, y: quitButton.frame.minY,
                                          width: settingsWidth, height: quitSize.height)
        }
        headingLabel.font = state.isCountdownHeading
            ? .monospacedDigitSystemFont(ofSize: 38 * scale, weight: .medium)
            : .systemFont(ofSize: 21 * scale, weight: .semibold)
        headingLabel.stringValue = state.heading
        subtitleLabel.stringValue = state.subtitle
        goldfishView.isHidden = state.goldfish == .hidden
        let textHeight = layout.contentHeight - 66 * scale
        var textWidth = width - margin * 2
        if state.goldfish != .hidden {
            placeGoldfish(width: width, height: textHeight, topBand: topBand, scale: scale)
            textWidth = goldfishView.frame.minX - margin
        }
        layoutText(x: margin, y: topBand, width: textWidth, height: textHeight, scale: scale)
        let buttonY = topBand + layout.contentHeight - 60 * scale
        let buttonWidth = width - 60 * scale
        primaryButton.frame = NSRect(x: margin, y: buttonY, width: buttonWidth * 0.56, height: 36 * scale)
        secondaryButton.frame = NSRect(x: primaryButton.frame.maxX + 12 * scale, y: buttonY,
                                       width: buttonWidth * 0.44, height: 36 * scale)
        for child in [headingLabel, subtitleLabel, primaryButton, secondaryButton] {
            child.isHidden = !state.isExpanded
        }
        layoutLyric(state.musicText, size: size, stripHeight: layout.lyricHeight, scale: scale)
        rightButton.title = state.compactTitle
        primaryButton.title = state.primaryTitle
        secondaryButton.title = state.secondaryTitle
        for button in [leftButton, rightButton, primaryButton, secondaryButton] { button.needsDisplay = true }
    }

    /// Height below the top band at the default size.
    static func expandedHeight(_ state: IslandViewState) -> CGFloat {
        state.goldfish == .hidden ? 144 : GoldfishView.size.height + 66
    }

    func resizeEdges(at point: NSPoint) -> Edges {
        guard bounds.contains(point) else { return [] }
        var edges: Edges = []
        if point.y > bounds.maxY - 8 { edges.insert(.bottom) }
        // Corners reach further in, because the rounded shape leaves little to grab.
        let side: CGFloat = point.y > bounds.maxY - 16 ? 16 : 8
        if point.x < side { edges.insert(.left) }
        if point.x > bounds.maxX - side { edges.insert(.right) }
        if !edges.isEmpty, side == 16 { edges.insert(.bottom) }
        return edges
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = superview.map { convert(point, from: $0) } ?? point
        return resizeEdges(at: local).isEmpty ? super.hitTest(point) : self
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        let edges = resizeEdges(at: convert(event.locationInWindow, from: nil))
        guard !edges.isEmpty else { super.mouseDown(with: event); return }
        isResizing = true
        highlight(edges)
        onResizeBegan?(edges, NSEvent.mouseLocation)
    }

    override func mouseDragged(with event: NSEvent) {
        if isResizing { onResizeMoved?(NSEvent.mouseLocation) }
    }

    override func mouseUp(with event: NSEvent) {
        guard isResizing else { return }
        isResizing = false
        onResizeEnded?()
        highlight(resizeEdges(at: convert(event.locationInWindow, from: nil)))
    }

    override func mouseMoved(with event: NSEvent) {
        if !isResizing { highlight(resizeEdges(at: convert(event.locationInWindow, from: nil))) }
    }

    override func mouseExited(with event: NSEvent) {
        if !isResizing { highlight([]) }
    }

    /// Lights up the edge under the pointer. macOS may ignore the cursor while another app is active.
    func highlight(_ edges: Edges) {
        guard edges != highlightedEdges else { return }
        highlightedEdges = edges
        needsDisplay = true
        if edges.isEmpty { NSCursor.arrow.set() }
        else if edges == .bottom { NSCursor.resizeUpDown.set() }
        else if edges.contains(.bottom) { NSCursor.crosshair.set() }
        else { NSCursor.resizeLeftRight.set() }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        Palette.islandAccent.setFill()
        let length = min(44, bounds.height * 0.4)
        var grips: [NSRect] = []
        if highlightedEdges.contains(.bottom) {
            grips.append(NSRect(x: bounds.midX - 22, y: bounds.maxY - 5, width: 44, height: 3))
        }
        // Both sides light up because they move together.
        if highlightedEdges.contains(.left) || highlightedEdges.contains(.right) {
            let y = (bounds.height - length) / 2
            grips.append(NSRect(x: 2, y: y, width: 3, height: length))
            grips.append(NSRect(x: bounds.maxX - 5, y: y, width: 3, height: length))
        }
        for grip in grips { NSBezierPath(roundedRect: grip, xRadius: 1.5, yRadius: 1.5).fill() }
    }

    private func applyFonts(scale: CGFloat) {
        guard scale != fontScale else { return }
        fontScale = scale
        // Small text stops shrinking at 11 pt to stay readable.
        func size(_ base: CGFloat) -> CGFloat { max(11, base * scale) }
        leftButton.font = .systemFont(ofSize: size(11), weight: .semibold)
        settingsButton.font = .systemFont(ofSize: size(12), weight: .semibold)
        quitButton.font = .systemFont(ofSize: size(11), weight: .semibold)
        rightButton.font = .monospacedDigitSystemFont(ofSize: size(11), weight: .medium)
        for button in [previousButton, nextButton] {
            button.symbolConfiguration = .init(pointSize: size(12), weight: .semibold)
        }
        subtitleLabel.font = .systemFont(ofSize: size(12))
        for button in [primaryButton, secondaryButton] {
            button.font = .systemFont(ofSize: size(13), weight: .semibold)
        }
    }

    /// Height of the lyric strip, tall enough for the song's longest line so it stays the same between lines.
    func lyricHeight(_ state: IslandViewState, width: CGFloat, scale: CGFloat) -> CGFloat {
        guard let text = state.musicText else { return 0 }
        let height = max(lyricSize(text, width: width, scale: scale).height,
                       lyricSize(state.longestMusicText, width: width, scale: scale).height)
        return height + 11 * scale
    }

    /// Wraps up to three lines, and shrinks the text only if that is still not enough.
    private func lyricSize(_ lyric: String, width: CGFloat, scale: CGFloat) -> (font: NSFont, height: CGFloat) {
        var size = max(11, 12 * scale)
        while true {
            let font = NSFont.systemFont(ofSize: size, weight: .medium)
            let lineHeight = WrappedTextView.height(of: "♪", font: font, width: width - 88 * scale)
            let height = WrappedTextView.height(of: lyric, font: font, width: width - 88 * scale)
            if height <= lineHeight * 3 + 1 || size <= 8 { return (font, height) }
            size -= 0.5
        }
    }

    private func layoutLyric(_ lyric: String?, size: NSSize, stripHeight: CGFloat, scale: CGFloat) {
        for child in [lyricLabel, previousButton, nextButton] { child.isHidden = lyric == nil }
        guard let lyric else { return }
        let text = lyricSize(lyric, width: size.width, scale: scale)
        lyricLabel.show(lyric, font: text.font)
        let top = size.height - stripHeight + (stripHeight - 9 * scale - text.height) / 2
        lyricLabel.frame = NSRect(x: 44 * scale, y: top, width: size.width - 88 * scale, height: text.height)
        let button = NSRect(x: 12 * scale, y: top + (text.height - 24 * scale) / 2, width: 28 * scale, height: 24 * scale)
        previousButton.frame = button
        nextButton.frame = button.offsetBy(dx: size.width - button.width - 24 * scale, dy: 0)
    }

    private func placeGoldfish(width: CGFloat, height: CGFloat, topBand: CGFloat, scale: CGFloat) {
        let fishScale = min(height / GoldfishView.size.height, (width - 216 * scale) / GoldfishView.size.width)
        let fish = NSSize(width: GoldfishView.size.width * fishScale, height: GoldfishView.size.height * fishScale)
        goldfishView.frame = NSRect(x: width - fish.width - 8 * scale, y: topBand + (height - fish.height) / 2,
                                    width: fish.width, height: fish.height)
    }

    /// Centers the heading and subtitle as one block in the space above the buttons.
    private func layoutText(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat, scale: CGFloat) {
        let bounds = NSRect(x: 0, y: 0, width: width, height: 1_000)
        let gap = 4 * scale
        let headingHeight = min(54 * scale, headingLabel.cell?.cellSize(forBounds: bounds).height ?? 27 * scale)
        let subtitleHeight = min(48 * scale, subtitleLabel.cell?.cellSize(forBounds: bounds).height ?? 16 * scale)
        let top = y + (height - headingHeight - gap - subtitleHeight) / 2
        headingLabel.frame = NSRect(x: x, y: top, width: width, height: headingHeight)
        subtitleLabel.frame = NSRect(x: x, y: top + headingHeight + gap, width: width, height: subtitleHeight)
    }
}
