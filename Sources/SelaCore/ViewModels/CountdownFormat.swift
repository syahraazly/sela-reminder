import Foundation

func formatCountdown(_ remaining: TimeInterval) -> String {
    let seconds = Int(ceil(remaining))
    return String(format: "%02d:%02d", seconds / 60, seconds % 60)
}
