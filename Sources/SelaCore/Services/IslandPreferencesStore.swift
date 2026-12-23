import Foundation

/// Width and height relative to the default island, where 1 is the default.
public struct IslandSize: Equatable, Sendable {
    public var width: Double
    public var height: Double

    public init(width: Double = 1, height: Double = 1) {
        self.width = width
        self.height = height
    }
}

/// Points from the default place at the top center of the screen. `y` grows downwards.
public struct IslandPosition: Equatable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double = 0, y: Double = 0) {
        self.x = x
        self.y = y
    }
}

@MainActor
public protocol IslandPreferencesStore: AnyObject {
    var compactSize: IslandSize { get set }
    var expandedSize: IslandSize { get set }
    var position: IslandPosition { get set }
    var lyricsEnabled: Bool { get set }
}

@MainActor
public final class UserDefaultsIslandPreferences: IslandPreferencesStore {
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    public var compactSize: IslandSize {
        get { size("islandCompact") }
        set { save(newValue, "islandCompact") }
    }

    public var expandedSize: IslandSize {
        get { size("islandExpanded") }
        set { save(newValue, "islandExpanded") }
    }

    public var position: IslandPosition {
        get { IslandPosition(x: defaults.double(forKey: "islandPositionX"), y: defaults.double(forKey: "islandPositionY")) }
        set {
            defaults.set(newValue.x, forKey: "islandPositionX")
            defaults.set(newValue.y, forKey: "islandPositionY")
        }
    }

    public var lyricsEnabled: Bool {
        get { defaults.bool(forKey: "lyricsEnabled") }
        set { defaults.set(newValue, forKey: "lyricsEnabled") }
    }

    private func size(_ key: String) -> IslandSize {
        IslandSize(width: defaults.object(forKey: key + "Width") as? Double ?? 1,
                   height: defaults.object(forKey: key + "Height") as? Double ?? 1)
    }

    private func save(_ size: IslandSize, _ key: String) {
        defaults.set(size.width, forKey: key + "Width")
        defaults.set(size.height, forKey: key + "Height")
    }
}
