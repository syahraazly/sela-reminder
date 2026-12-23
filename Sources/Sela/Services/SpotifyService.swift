import AppKit
import SelaCore

/// Controls the local Spotify app with AppleScript, so no Spotify login or API key is needed.
@MainActor
final class SpotifyService: NSObject {
    var onNowPlaying: ((String?) -> Void)?
    /// Receives nil after a command succeeds.
    var onError: ((String?) -> Void)?

    /// Reports the playing track while tracking is on; nil when nothing plays, with a message if reading failed.
    var onPlayback: ((SpotifyPlayback?, _ error: String?) -> Void)?
    private var trackingTimer: Timer?
    private var isReading = false

    private static let bundleIdentifier = "com.spotify.client"
    // Scripts run one at a time, in order, and off the main thread because the permission prompt blocks them.
    private let queue = DispatchQueue(label: "sela.spotify")

    private static let playScript = """
    on run argv
        if application id "com.spotify.client" is not running then
            tell application id "com.spotify.client" to launch
            delay 3
        end if
        tell application id "com.spotify.client"
            if (count of argv) > 0 then
                play track (item 1 of argv)
            else
                play
            end if
        end tell
    end run
    """

    private static let pauseScript = """
    if application id "com.spotify.client" is running then
        tell application id "com.spotify.client" to pause
    end if
    """

    // The position is sent in whole milliseconds because decimals follow the system language.
    private nonisolated static let playbackScript = """
    if application id "com.spotify.client" is not running then return ""
    tell application id "com.spotify.client"
        if player state is not playing then return ""
        set d to character id 31
        set t to current track
        set p to round (player position * 1000)
        return (id of t) & d & (name of t) & d & (artist of t) & d & (album of t) & d & (duration of t) & d & p
    end tell
    """

    /// Reads the position every few seconds, since Spotify does not announce seeking.
    func setTracking(_ enabled: Bool) {
        guard enabled != (trackingTimer != nil) else { return }
        trackingTimer?.invalidate()
        trackingTimer = nil
        guard enabled else { return }
        let timer = Timer(timeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.readPlayback() }
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        trackingTimer = timer
        readPlayback()
    }

    private func readPlayback() {
        guard trackingTimer != nil, !isReading else { return }
        guard isInstalled else { onPlayback?(nil, Self.notInstalled); return }
        isReading = true
        queue.async { [weak self] in
            let result = Self.execute(Self.playbackScript, arguments: [])
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.isReading = false
                    guard self.trackingTimer != nil else { return }
                    self.onPlayback?(Self.parsePlayback(result.output), result.error)
                }
            }
        }
    }

    static func parsePlayback(_ output: String) -> SpotifyPlayback? {
        let fields = output.trimmingCharacters(in: .newlines).components(separatedBy: "\u{1F}")
        guard fields.count == 6, let duration = Double(fields[4]), let position = Double(fields[5]) else { return nil }
        return SpotifyPlayback(trackID: fields[0], title: fields[1], artist: fields[2], album: fields[3],
                               duration: duration / 1000, position: position / 1000)
    }

    private static let nextScript = """
    if application id "com.spotify.client" is running then
        tell application id "com.spotify.client" to next track
    end if
    """

    private static let previousScript = """
    if application id "com.spotify.client" is running then
        tell application id "com.spotify.client" to previous track
    end if
    """

    func start() {
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(playbackChanged),
            name: Notification.Name("com.spotify.client.PlaybackStateChanged"), object: nil)
    }

    func stop() {
        setTracking(false)
        DistributedNotificationCenter.default().removeObserver(self)
    }

    func play(uri: String?) { run(Self.playScript, arguments: uri.map { [$0] } ?? []) }
    func next() { run(Self.nextScript, arguments: []) }
    func previous() { run(Self.previousScript, arguments: []) }
    func pause() { run(Self.pauseScript, arguments: []) }

    private static let notInstalled = "Spotify belum terpasang di Mac ini."
    private var isInstalled: Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.bundleIdentifier) != nil
    }

    private func run(_ script: String, arguments: [String]) {
        guard isInstalled else {
            onError?(Self.notInstalled)
            return
        }
        queue.async { [weak self] in
            let message = Self.execute(script, arguments: arguments).error
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.onError?(message) }
            }
        }
    }

    nonisolated private static func execute(_ script: String, arguments: [String]) -> (output: String, error: String?) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script] + arguments
        let errors = Pipe()
        process.standardError = errors
        let results = Pipe()
        process.standardOutput = results
        do { try process.run() } catch { return ("", "Spotify tidak bisa dikontrol. Coba lagi.") }
        // Both outputs are far smaller than a pipe's buffer, so reading them in turn cannot block.
        let output = String(decoding: results.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        let errorText = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        if process.terminationStatus == 0 { return (output, nil) }
        if errorText.contains("-1743") {
            return ("", "Izinkan Sela mengontrol Spotify di Privacy & Security > Automation.")
        }
        return ("", "Spotify tidak merespons. Buka Spotify, lalu coba lagi.")
    }

    @objc private func playbackChanged(_ notification: Notification) {
        readPlayback()
        let info = notification.userInfo
        guard info?["Player State"] as? String == "Playing", let name = info?["Name"] as? String else {
            onNowPlaying?(nil)
            return
        }
        let artist = info?["Artist"] as? String ?? ""
        onNowPlaying?(artist.isEmpty ? name : "\(name) · \(artist)")
    }
}
