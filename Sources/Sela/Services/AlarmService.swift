import AppKit

@MainActor
final class AlarmService {
    private static let maximumDuration: TimeInterval = 30
    private let sound = NSSound(named: "Glass")
    private var timeout: Timer?

    /// Repeats until `stop()`, or until the time limit if nobody is at the Mac.
    func start() {
        stop()
        sound?.loops = true
        sound?.play()
        let timer = Timer(timeInterval: Self.maximumDuration, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.stop() }
        }
        RunLoop.main.add(timer, forMode: .common)
        timeout = timer
    }

    func stop() {
        timeout?.invalidate()
        timeout = nil
        sound?.stop()
    }
}
