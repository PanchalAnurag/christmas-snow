import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum ThemeError: LocalizedError, Equatable {
    case notAnImage(String)
    case noUsableImages(String)

    public var errorDescription: String? {
        switch self {
        case .notAnImage(let file): return "“\(file)” is not an image that can be read."
        case .noUsableImages(let theme): return "“\(theme)” has no usable images."
        }
    }
}

/// Loads themes from the app bundle and the user's theme folder, and imports images.
public struct ThemeStore {
    public static let maxPixels = 256
    public static let importFolder = "My Images"
    public static let importedThemeID = "user:\(importFolder)"

    public let builtInDirectory: URL
    public let userDirectory: URL

    public init(builtInDirectory: URL, userDirectory: URL) {
        self.builtInDirectory = builtInDirectory
        self.userDirectory = userDirectory
    }

    /// All valid themes. Broken theme folders are skipped so they cannot hide the good ones.
    public func loadAll() -> [Theme] {
        load(from: builtInDirectory, prefix: "builtin") + load(from: userDirectory, prefix: "user")
    }

    private func load(from directory: URL, prefix: String) -> [Theme] {
        let folders = (try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
        return folders.sorted { $0.lastPathComponent < $1.lastPathComponent }.compactMap { folder in
            do {
                return try Self.loadTheme(at: folder, id: "\(prefix):\(folder.lastPathComponent)")
            } catch {
                NSLog("Skipping theme %@: %@", folder.path, error.localizedDescription)
                return nil
            }
        }
    }

    public static func loadTheme(at folder: URL, id: String) throws -> Theme {
        let manifest = try readManifest(in: folder)
        let images = manifest.images.compactMap { name -> CGImage? in
            // Only plain file names: a theme must not reach outside its own folder.
            guard !name.contains("/"), name != ".." else { return nil }
            return try? loadImage(at: folder.appendingPathComponent(name))
        }
        guard !images.isEmpty else { throw ThemeError.noUsableImages(manifest.name) }
        return Theme(id: id, manifest: manifest, images: images)
    }

    /// Reads an image, scaling it down so neither side is over `maxPixels`.
    public static func loadImage(at url: URL) throws -> CGImage {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { throw ThemeError.notAnImage(url.lastPathComponent) }
        return image
    }

    /// Copies images into the "My Images" theme as PNGs. If any file is unreadable, nothing is added.
    public func importImages(_ urls: [URL]) throws {
        guard !urls.isEmpty else { return }
        let images = try urls.map(Self.loadImage)
        let folder = userDirectory.appendingPathComponent(Self.importFolder)
        let manifestURL = folder.appendingPathComponent("theme.json")
        var manifest = FileManager.default.fileExists(atPath: manifestURL.path)
            ? try Self.readManifest(in: folder)
            : ThemeManifest(name: Self.importFolder, images: [])

        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for image in images {
            let name = UUID().uuidString + ".png"
            let url = folder.appendingPathComponent(name)
            guard let destination = CGImageDestinationCreateWithURL(
                url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
                throw CocoaError(.fileWriteUnknown)
            }
            CGImageDestinationAddImage(destination, image, nil)
            guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
            manifest.images.append(name)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(manifest).write(to: manifestURL, options: .atomic)
    }

    private static func readManifest(in folder: URL) throws -> ThemeManifest {
        let data = try Data(contentsOf: folder.appendingPathComponent("theme.json"))
        return try JSONDecoder().decode(ThemeManifest.self, from: data)
    }
}
