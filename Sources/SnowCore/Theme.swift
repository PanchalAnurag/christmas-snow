import CoreGraphics
import Foundation

/// Contents of a theme folder's `theme.json`. Only `name` and `images` are required.
public struct ThemeManifest: Codable, Equatable {
    public var name: String
    /// File names inside the theme folder.
    public var images: [String]
    /// Size of the nearest flakes, in points.
    public var size: Double
    /// Fall speed of the nearest flakes, in points per second.
    public var speed: Double
    /// Maximum rotation speed, in radians per second.
    public var spin: Double
    /// Relative number of flakes; 1 is normal snowfall.
    public var density: Double

    public init(name: String, images: [String], size: Double = 40, speed: Double = 110,
                spin: Double = 0.8, density: Double = 0.4) {
        self.name = name
        self.images = images
        self.size = Self.clamp(size, 4...256, fallback: 40)
        self.speed = Self.clamp(speed, 20...1000, fallback: 110)
        self.spin = Self.clamp(spin, 0...10, fallback: 0.8)
        self.density = Self.clamp(density, 0.05...3, fallback: 0.4)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(name: try c.decode(String.self, forKey: .name),
                  images: try c.decode([String].self, forKey: .images),
                  size: try c.decodeIfPresent(Double.self, forKey: .size) ?? 40,
                  speed: try c.decodeIfPresent(Double.self, forKey: .speed) ?? 110,
                  spin: try c.decodeIfPresent(Double.self, forKey: .spin) ?? 0.8,
                  density: try c.decodeIfPresent(Double.self, forKey: .density) ?? 0.4)
    }

    private static func clamp(_ v: Double, _ r: ClosedRange<Double>, fallback: Double) -> Double {
        v.isFinite ? min(max(v, r.lowerBound), r.upperBound) : fallback
    }
}

public struct Theme: Identifiable {
    /// "builtin:Folder" or "user:Folder"; stable across launches.
    public let id: String
    public let manifest: ThemeManifest
    public let images: [CGImage]
    public var name: String { manifest.name }
}
