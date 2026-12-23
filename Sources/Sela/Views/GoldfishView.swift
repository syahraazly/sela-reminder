import AppKit

/// Describes a swimming goldfish as a grid of character tiles, computed from the time alone.
struct GoldfishScene {
    enum Part { case scale, belly, fin, ray, eye, bubble }

    static let columns = 48
    static let rows = 27
    private static let unit = 9.6
    private static let turnSpeed = 0.42

    let time: Double
    private let centerX: Double
    private let centerY: Double
    /// 1 faces left, -1 faces right, and values between are the fish turning around.
    private let facing: Double

    init(time: Double) {
        self.time = time
        let phase = time * Self.turnSpeed + 0.9
        centerX = 21 + 8 * cos(phase)
        centerY = 13.5 + 0.8 * sin(time * 1.3)
        let turn = max(-1, min(1, sin(phase) * 3))
        facing = abs(turn) < 0.18 ? (turn < 0 ? -0.18 : 0.18) : turn
    }

    func part(column: Int, row: Int) -> Part? {
        let x = (Double(column) + 0.5 - centerX) / (Self.unit * facing) - 0.45
        let y = (Double(row) + 0.5 - centerY) / Self.unit
        return body(x + 0.9, y) ?? fins(x + 0.9, y) ?? bubble(column: column, row: row)
    }

    private func body(_ x: Double, _ y: Double) -> Part? {
        let height = 0.56 * (x > 0 ? 1 - 0.6 * x : 1)
        guard abs(x) < 1, pow(x, 2) + pow(y / height, 2) < 1 else { return nil }
        if hypot(x + 0.62, y + 0.06) < 0.13 { return .eye }
        return y < 0.08 + 0.12 * sin(x * 4 + 1) ? .scale : .belly
    }

    private func fins(_ x: Double, _ y: Double) -> Part? {
        let sway = sin(time * 3.2)
        return fan(x, y, from: (0.82, 0), angle: 0.16 * sway, spread: 1.25, length: 1.4, rays: 13)
            ?? fan(x, y, from: (0, -0.35), angle: -1.25 + 0.1 * sway, spread: 0.55, length: 1.0, rays: 12)
            ?? fan(x, y, from: (-0.1, 0.38), angle: 1.15 + 0.16 * sway, spread: 0.34, length: 0.88, rays: 0)
            ?? fan(x, y, from: (0.4, 0.25), angle: 1.0 - 0.14 * sway, spread: 0.32, length: 0.95, rays: 0)
    }

    private func fan(_ x: Double, _ y: Double, from base: (x: Double, y: Double),
                     angle: Double, spread: Double, length: Double, rays: Double) -> Part? {
        let radius = hypot(x - base.x, y - base.y)
        // The tip trails behind the base, which makes the fin ripple.
        let offset = atan2(y - base.y, x - base.x) - angle - 0.12 * sin(time * 3.2 - radius * 3)
        let ragged = length * (0.88 + 0.12 * sin(offset * 11 + time * 1.7))
        guard abs(offset) < spread, radius < ragged else { return nil }
        return rays > 0 && radius < length * 0.72 && cos(offset * rays) > 0.55 ? .ray : .fin
    }

    private func bubble(column: Int, row: Int) -> Part? {
        for index in 0..<4 {
            let seed = Double(index)
            let rise = (time * (1.6 + seed * 0.35) + seed * 9).truncatingRemainder(dividingBy: Double(Self.rows))
            let bubbleColumn = Int(9 + seed * 10 + 1.5 * sin(time + seed * 2))
            if row == Self.rows - 1 - Int(rise), column == bubbleColumn { return .bubble }
        }
        return nil
    }
}

@MainActor
final class GoldfishView: NSView {
    static let tileSize: CGFloat = 5.5
    static let size = NSSize(width: CGFloat(GoldfishScene.columns) * tileSize,
                             height: CGFloat(GoldfishScene.rows) * tileSize)
    private static let framesPerSecond = 12.0
    private static let glyphs: [CGGlyph] = {
        var characters = Array("$%#@&8xo+=:s".utf16)
        var glyphs = [CGGlyph](repeating: 0, count: characters.count)
        CTFontGetGlyphsForCharacters(font, &characters, &glyphs, characters.count)
        return glyphs
    }()
    private static let font = NSFont.monospacedSystemFont(ofSize: 5.5, weight: .bold) as CTFont

    private(set) var time = 0.0
    private var timer: Timer?
    override var isFlipped: Bool { true }

    var isAnimating: Bool { timer != nil }

    func setAnimating(_ animating: Bool) {
        guard animating != isAnimating else { return }
        timer?.invalidate()
        timer = nil
        guard animating else { return }
        let timer = Timer(timeInterval: 1 / Self.framesPerSecond, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.advance() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func advance() {
        time += 1 / Self.framesPerSecond
        needsDisplay = true
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func isAccessibilityElement() -> Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let scene = GoldfishScene(time: time)
        let tile = Self.tileSize
        context.scaleBy(x: bounds.width / Self.size.width, y: bounds.height / Self.size.height)
        context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        for row in 0..<GoldfishScene.rows {
            for column in 0..<GoldfishScene.columns {
                guard let part = scene.part(column: column, row: row) else { continue }
                let noise = Self.noise(column, row, Int(time * 3))
                let origin = CGPoint(x: CGFloat(column) * tile, y: CGFloat(row) * tile)
                let colors = Self.colors(part, noise: noise)
                if let fill = colors.fill {
                    context.setFillColor(fill)
                    context.fill(CGRect(x: origin.x, y: origin.y, width: tile - 0.5, height: tile - 0.5))
                }
                context.setFillColor(colors.glyph)
                var glyph = Self.glyphs[noise % Self.glyphs.count]
                // Positions pass through the flipped text matrix too, so y is negated.
                var position = CGPoint(x: origin.x + 0.9, y: -(origin.y + tile - 1.1))
                CTFontDrawGlyphs(Self.font, &glyph, &position, 1, context)
            }
        }
    }

    private static func colors(_ part: GoldfishScene.Part, noise: Int) -> (fill: CGColor?, glyph: CGColor) {
        let sparkle = noise % 29 == 0
        switch part {
        case .scale: return (rgb(noise % 3 == 0 ? 0xE8541C : 0xF06A28), rgb(sparkle ? 0xFFE3B0 : 0xB23A0C))
        case .ray: return (rgb(0xF6B183), rgb(0xD9733A))
        case .belly: return (rgb(0xF4F1EA), rgb(sparkle ? 0x4C7FD6 : 0xC9C3B6))
        case .fin: return (rgb(noise % 4 == 0 ? 0xD6D2C9 : 0xE7E3DA), rgb(sparkle ? 0x8A5BD0 : 0xA9A397))
        case .eye: return (rgb(0x141210), rgb(0x4A443C))
        case .bubble: return (nil, rgb(0x8FB7C9))
        }
    }

    private static func rgb(_ hex: UInt32) -> CGColor {
        CGColor(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: 1)
    }

    /// Stable per tile and step, so characters shimmer slowly instead of flickering on every frame.
    private static func noise(_ column: Int, _ row: Int, _ step: Int) -> Int {
        let phase = (column &* 7 &+ row &* 13) % 9
        var value = UInt32(truncatingIfNeeded: column &* 374_761_393 &+ row &* 668_265_263
                           &+ ((step &+ phase) / 9) &* 982_451_653)
        value = (value ^ (value >> 13)) &* 1_274_126_177
        return Int((value ^ (value >> 16)) & 0xFFFF)
    }
}
