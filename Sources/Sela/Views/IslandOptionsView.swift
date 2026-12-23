import AppKit

/// Island options and the quit button, shared by both settings tabs.
@MainActor
final class IslandOptionsView: SurfaceView {
    static let height: CGFloat = 168
    let resetButton = ActionButton("Reset")
    let lyricsButton = KeyboardCheckbox(frame: .zero)
    let lyricsStatusLabel = label("", size: 11, color: Palette.secondary)
    let quitButton = ActionButton("Keluar dari Sela")

    var keyControls: [NSView] { [resetButton, lyricsButton, quitButton] }

    init() {
        super.init(fill: Palette.background)
        let x = SettingsGrid.controlX
        place(SurfaceView(fill: Palette.surface), in: self, SettingsGrid.margin, 0, 456, 1)
        placeRowLabel("Letak dan ukuran", in: self, y: 12)
        place(label("Seret island atau tepinya", color: Palette.secondary), in: self, x, 21, 180, 20)
        resetButton.setAccessibilityLabel("Reset letak dan ukuran island")
        place(resetButton, in: self, 408, 14, 80, 30)
        placeRowLabel("Lirik lagu", in: self, y: 54)
        lyricsButton.setButtonType(.switch)
        lyricsButton.title = "Tampilkan di island"
        lyricsButton.font = .systemFont(ofSize: 13)
        lyricsButton.toolTip = "Judul lagu dan nama artis dikirim ke lrclib.net untuk mencari lirik."
        place(lyricsButton, in: self, x, 60, SettingsGrid.controlWidth, 24)
        place(lyricsStatusLabel, in: self, x + 20, 84, SettingsGrid.controlWidth - 20, 28)
        place(label("Tetap berjalan saat jendela ditutup.", size: 12, color: Palette.secondary),
              in: self, SettingsGrid.margin, 127, 290, 18)
        place(quitButton, in: self, 348, 120, 140, 32)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    func render(hasCustomLayout: Bool, lyricsEnabled: Bool, lyricsStatus: String) {
        resetButton.isEnabled = hasCustomLayout
        resetButton.alphaValue = hasCustomLayout ? 1 : 0.45
        lyricsButton.state = lyricsEnabled ? .on : .off
        lyricsStatusLabel.stringValue = lyricsEnabled ? lyricsStatus : "Judul lagu dikirim ke lrclib.net"
    }
}
