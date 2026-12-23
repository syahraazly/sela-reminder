import AppKit

@MainActor
enum Palette {
    static func color(_ hex: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 255) / 255,
                green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: 1)
    }

    static func adaptive(_ light: UInt32, _ dark: UInt32) -> NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return NSColor(srgbRed: CGFloat(((isDark ? dark : light) >> 16) & 255) / 255,
                           green: CGFloat(((isDark ? dark : light) >> 8) & 255) / 255,
                           blue: CGFloat((isDark ? dark : light) & 255) / 255, alpha: 1)
        }
    }

    static let background = adaptive(0xF7F5F0, 0x20201E)
    static let surface = adaptive(0xEAE7E0, 0x2C2B28)
    static let text = adaptive(0x252421, 0xF7F5F0)
    static let secondary = adaptive(0x625E57, 0xBDB8AF)
    static let border = adaptive(0x878078, 0x88847C)
    static let accent = color(0xA63E17)
    static let islandAccent = color(0xF1A379)
    static let onBlackSecondary = color(0xBDB8AF)
}

@MainActor
class SurfaceView: NSView {
    var fill: NSColor
    var radius: CGFloat
    override var isFlipped: Bool { true }

    init(fill: NSColor, radius: CGFloat = 0) {
        self.fill = fill
        self.radius = radius
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        fill.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
    }
}

@MainActor
final class ActionButton: NSButton {
    enum Style { case primary, secondary, selected, islandPrimary, islandSecondary, bare, segment }
    var style: Style = .secondary { didSet { needsDisplay = true } }
    var isLeadingAligned = false { didSet { needsDisplay = true } }
    /// SF Symbol drawn before the title.
    var symbolName: String? { didSet { needsDisplay = true } }

    init(_ title: String, style: Style = .secondary, target: AnyObject? = nil, action: Selector? = nil) {
        super.init(frame: .zero)
        self.title = title
        self.style = style
        self.target = target
        self.action = action
        isBordered = false
        setButtonType(.momentaryPushIn)
        font = .systemFont(ofSize: 13, weight: .semibold)
        focusRingType = .exterior
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }
    override var acceptsFirstResponder: Bool { true }
    override var canBecomeKeyView: Bool { isEnabled && !isHiddenOrHasHiddenAncestor }
    override var allowsVibrancy: Bool { false }
    override var focusRingMaskBounds: NSRect { bounds.insetBy(dx: -2, dy: -2) }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func drawFocusRingMask() {
        NSBezierPath(roundedRect: focusRingMaskBounds, xRadius: 9, yRadius: 9).fill()
    }

    override func draw(_ dirtyRect: NSRect) {
        let background: NSColor
        let foreground: NSColor
        switch style {
        case .primary: background = Palette.accent; foreground = .white
        case .selected: background = Palette.text; foreground = Palette.background
        case .secondary: background = Palette.background; foreground = Palette.text
        case .islandPrimary: background = Palette.islandAccent; foreground = .black
        case .islandSecondary: background = Palette.color(0x202020); foreground = .white
        case .segment: background = Palette.surface; foreground = Palette.text
        case .bare: background = .black; foreground = .white
        }
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 8, yRadius: 8)
        (isHighlighted ? background.blended(withFraction: 0.15, of: foreground) ?? background : background).setFill()
        path.fill()
        if style == .secondary || style == .islandSecondary {
            Palette.border.setStroke()
            path.lineWidth = 1
            path.stroke()
        }
        let text = title as NSString
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font ?? NSFont.systemFont(ofSize: 13), .foregroundColor: foreground
        ]
        let size = text.size(withAttributes: attributes)
        var textX = isLeadingAligned ? 0 : (bounds.width - size.width) / 2
        if let icon = icon(color: foreground) {
            let gap: CGFloat = title.isEmpty ? 0 : 3
            let iconX = isLeadingAligned ? 0 : (bounds.width - icon.size.width - gap - size.width) / 2
            textX = iconX + icon.size.width + gap
            icon.draw(in: NSRect(x: iconX, y: (bounds.height - icon.size.height) / 2,
                                 width: icon.size.width, height: icon.size.height),
                      from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
        text.draw(at: NSPoint(x: textX,
                             y: (bounds.height - size.height) / 2), withAttributes: attributes)
    }

    private func icon(color: NSColor) -> NSImage? {
        guard let symbolName else { return nil }
        let configuration = NSImage.SymbolConfiguration(pointSize: font?.pointSize ?? 13, weight: .semibold)
        guard let symbol = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration) else { return nil }
        // Coloring only the drawn shape keeps cut-out details, such as the eyes of a face.
        return NSImage(size: symbol.size, flipped: false) { rect in
            symbol.draw(in: rect)
            color.set()
            rect.fill(using: .sourceAtop)
            return true
        }
    }
}

/// Settings share one grid: names on the left, controls in a column on the right.
@MainActor
enum SettingsGrid {
    static let width: CGFloat = 520
    static let margin: CGFloat = 32
    static let controlX: CGFloat = 200
    static let controlWidth: CGFloat = 288
    static let rowsY: CGFloat = 300
    static let contentHeight: CGFloat = 516
}

@MainActor
func placeRowLabel(_ text: String, in parent: NSView, y: CGFloat) {
    place(label(text, weight: .medium), in: parent, SettingsGrid.margin, y + 9, 160, 20)
}

/// A row of joined choices. The caller marks the chosen one with the `selected` style.
@MainActor
func placeSegments(_ titles: [String], in parent: NSView, x: CGFloat, y: CGFloat, width: CGFloat) -> [ActionButton] {
    let height: CGFloat = 34
    let track = SurfaceView(fill: Palette.surface, radius: 9)
    place(track, in: parent, x, y, width, height)
    let segment = (width - 4) / CGFloat(titles.count)
    return titles.enumerated().map { index, title in
        let button = ActionButton(title, style: .segment)
        place(button, in: track, 2 + CGFloat(index) * segment, 2, segment, height - 4)
        return button
    }
}

/// The countdown and its two actions, the first thing to see and use on both tabs.
@MainActor
func placeTimerPanel(caption: NSTextField, countdown: NSTextField, status: NSTextField,
                     primary: ActionButton, secondary: ActionButton, in parent: NSView) {
    let panel = SurfaceView(fill: Palette.surface, radius: 16)
    place(panel, in: parent, SettingsGrid.margin, 72, 456, 208)
    countdown.font = .monospacedDigitSystemFont(ofSize: 56, weight: .medium)
    for text in [caption, countdown, status] { text.alignment = .center }
    status.maximumNumberOfLines = 1
    status.lineBreakMode = .byTruncatingTail
    place(caption, in: panel, 20, 16, 416, 20)
    place(countdown, in: panel, 20, 36, 416, 70)
    place(status, in: panel, 20, 108, 416, 18)
    place(primary, in: panel, 20, 144, 256, 44)
    place(secondary, in: panel, 288, 144, 148, 44)
}

@MainActor
final class IconButton: NSButton {
    init(symbol: String, label: String) {
        super.init(frame: .zero)
        image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        imagePosition = .imageOnly
        isBordered = false
        contentTintColor = .white
        toolTip = label
        focusRingType = .exterior
        setAccessibilityLabel(label)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }
    override var acceptsFirstResponder: Bool { true }
    override var canBecomeKeyView: Bool { isEnabled && !isHiddenOrHasHiddenAncestor }
}

@MainActor
final class KeyboardCheckbox: NSButton {
    override var acceptsFirstResponder: Bool { true }
    override var canBecomeKeyView: Bool { isEnabled && !isHiddenOrHasHiddenAncestor }
}

@MainActor
func label(_ text: String, size: CGFloat = 13, weight: NSFont.Weight = .regular,
           color: NSColor = Palette.text) -> NSTextField {
    let field = NSTextField(labelWithString: text)
    field.font = .systemFont(ofSize: size, weight: weight)
    field.textColor = color
    field.lineBreakMode = .byWordWrapping
    field.maximumNumberOfLines = 0
    return field
}

@MainActor
func place(_ child: NSView, in parent: NSView, _ x: CGFloat, _ y: CGFloat,
           _ width: CGFloat, _ height: CGFloat) {
    child.frame = NSRect(x: x, y: y, width: width, height: height)
    parent.addSubview(child)
}

/// Centered, wrapped text that measures and draws with the same layout, so a measured height always fits.
@MainActor
final class WrappedTextView: NSView {
    private static let options: NSString.DrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]
    private let color: NSColor
    private(set) var text = ""
    private(set) var font = NSFont.systemFont(ofSize: 12)
    override var isFlipped: Bool { true }

    init(color: NSColor) {
        self.color = color
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    static func height(of text: String, font: NSFont, width: CGFloat) -> CGFloat {
        ceil((text as NSString).boundingRect(with: NSSize(width: width, height: 10_000), options: options,
                                             attributes: attributes(font)).height)
    }

    func show(_ text: String, font: NSFont) {
        guard text != self.text || font != self.font else { return }
        self.text = text
        self.font = font
        setAccessibilityValue(text)
        needsDisplay = true
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        needsDisplay = true
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        var attributes = Self.attributes(font)
        attributes[.foregroundColor] = color
        (text as NSString).draw(with: bounds, options: Self.options, attributes: attributes)
    }

    private static func attributes(_ font: NSFont) -> [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        return [.font: font, .paragraphStyle: paragraph]
    }
}

@MainActor
final class SettingsWindow: NSWindow {
    var onEscape: (() -> Void)?
    override func cancelOperation(_ sender: Any?) { onEscape?() }
}

@MainActor
final class IslandPanel: NSPanel {
    var onEscape: (() -> Void)?
    /// Points are in screen coordinates, because the panel itself moves.
    var canMove: ((NSPoint) -> Bool)?
    var onMoveBegan: ((NSPoint) -> Void)?
    var onMoved: ((NSPoint) -> Void)?
    var onMoveEnded: (() -> Void)?
    var pointerLocation: () -> NSPoint = { NSEvent.mouseLocation }
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { onEscape?() }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown, !event.modifierFlags.contains(.control),
           canMove?(event.locationInWindow) == true {
            if !trackMove() { click(at: event.locationInWindow) }
            return
        }
        super.sendEvent(event)
    }

    /// Buttons cover most of the island, so a press waits here until it turns out to be a click or a drag.
    private func trackMove() -> Bool {
        let start = pointerLocation()
        var isMoving = false
        while let event = nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
            let point = pointerLocation()
            if !isMoving && hypot(point.x - start.x, point.y - start.y) > 4 {
                isMoving = true
                onMoveBegan?(start)
            }
            if isMoving { onMoved?(point) }
            guard event.type == .leftMouseUp else { continue }
            if isMoving { onMoveEnded?() }
            return isMoving
        }
        return false
    }

    /// The press was already consumed, and events put back in the queue do not reliably reach a button.
    private func click(at point: NSPoint) {
        guard let contentView else { return }
        makeKey()
        let target = contentView.hitTest(contentView.superview?.convert(point, from: nil) ?? point)
        (target as? NSButton)?.performClick(nil)
    }
}

@MainActor
class IslandSurface: NSView {
    /// Away from the top edge of the screen, all corners are round.
    var isFloating = false { didSet { if isFloating != oldValue { needsDisplay = true } } }
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        let w = bounds.width
        let h = bounds.height
        let r: CGFloat = min(24, h / 2)
        NSColor.black.setFill()
        if isFloating {
            NSBezierPath(roundedRect: bounds, xRadius: r, yRadius: r).fill()
            return
        }
        let path = NSBezierPath()
        path.move(to: .zero)
        path.line(to: NSPoint(x: w, y: 0))
        path.line(to: NSPoint(x: w, y: h - r))
        path.curve(to: NSPoint(x: w - r, y: h),
                   controlPoint1: NSPoint(x: w, y: h - r * 0.45),
                   controlPoint2: NSPoint(x: w - r * 0.45, y: h))
        path.line(to: NSPoint(x: r, y: h))
        path.curve(to: NSPoint(x: 0, y: h - r),
                   controlPoint1: NSPoint(x: r * 0.45, y: h),
                   controlPoint2: NSPoint(x: 0, y: h - r * 0.45))
        path.close()
        path.fill()
    }
}
