import AppKit
import SnowCore

/// The Dock's settings and icon count.
struct DockInfo {
    var tileSize: CGFloat
    var tiles: Int
    var separators: Int

    private static var cache: (info: DockInfo?, time: TimeInterval) = (nil, -.infinity)

    /// Nil when the Dock is on the left or right. Refreshed at most every two seconds.
    static func current() -> DockInfo? {
        let now = ProcessInfo.processInfo.systemUptime
        if now - cache.time > 2 { cache = (read(), now) }
        return cache.info
    }

    private static func read() -> DockInfo? {
        guard let dock = UserDefaults(suiteName: "com.apple.dock"),
              (dock.string(forKey: "orientation") ?? "bottom") == "bottom" else { return nil }

        func tiles(_ key: String) -> [[String: Any]] { dock.array(forKey: key) as? [[String: Any]] ?? [] }
        func bundleID(_ tile: [String: Any]) -> String? {
            (tile["tile-data"] as? [String: Any])?["bundle-identifier"] as? String
        }
        let running = Set(NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }.compactMap(\.bundleIdentifier))
        let size = dock.double(forKey: "tilesize")
        let tileSize = size > 0 ? size : 64

        // Finder and Trash are always there; Trash has a separator before it.
        if dock.bool(forKey: "static-only") {
            return DockInfo(tileSize: tileSize, tiles: running.union(["com.apple.finder"]).count + 1, separators: 1)
        }
        let pinned = tiles("persistent-apps")
        let showsRecents = dock.object(forKey: "show-recents") as? Bool ?? true
        let recent = showsRecents ? Set(tiles("recent-apps").compactMap(bundleID)) : []
        let extra = running.union(recent).subtracting(pinned.compactMap(bundleID)).subtracting(["com.apple.finder"])
        return DockInfo(tileSize: tileSize,
                        tiles: 2 + pinned.count + extra.count + tiles("persistent-others").count,
                        separators: showsRecents && !extra.isEmpty ? 2 : 1)
    }
}
