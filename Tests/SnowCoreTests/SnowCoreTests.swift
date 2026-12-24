import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import SnowCore

private extension SnowStateMachine {
    mutating func tick(_ now: Double, idle: Double, enabled: Bool = true, blocked: Bool = false) {
        update(now: now, idle: idle, threshold: 10, enabled: enabled, blocked: blocked, drainDuration: 20)
    }
}

@Suite struct StateMachineTests {
    @Test func startsOnlyAtThreshold() {
        var m = SnowStateMachine()
        m.tick(0, idle: 9.9)
        #expect(m.state == .waiting)
        m.tick(1, idle: 10)
        #expect(m.state == .snowing(manual: false))
        m.tick(2, idle: 11)
        #expect(m.state == .snowing(manual: false))
    }

    @Test func activityDrainsThenWaits() {
        var m = SnowStateMachine()
        m.tick(0, idle: 10)
        m.tick(1, idle: 0.1)
        #expect(m.state == .draining(until: 21))
        m.tick(20, idle: 0)
        #expect(m.state == .draining(until: 21))
        m.tick(21, idle: 1)
        #expect(m.state == .waiting)
    }

    @Test func idleAgainWhileDrainingResumes() {
        var m = SnowStateMachine()
        m.tick(0, idle: 10)
        m.tick(1, idle: 0)
        m.tick(11, idle: 10)
        #expect(m.state == .snowing(manual: false))
    }

    @Test func blockedPreventsStartButDoesNotStop() {
        var m = SnowStateMachine()
        m.tick(0, idle: 50, blocked: true)
        #expect(m.state == .waiting)
        m.tick(1, idle: 51)
        m.tick(2, idle: 52, blocked: true)
        #expect(m.state == .snowing(manual: false))
    }

    @Test func pausingDrainsAutomaticSnow() {
        var m = SnowStateMachine()
        m.tick(0, idle: 10)
        m.tick(1, idle: 11, enabled: false)
        #expect(m.state == .draining(until: 21))
        m.tick(2, idle: 12, enabled: false)
        #expect(m.state == .draining(until: 21))
    }

    @Test func manualSnowIgnoresActivityUntilStopped() {
        var m = SnowStateMachine()
        m.startManually()
        m.tick(0, idle: 5)
        m.tick(1, idle: 0, enabled: false)
        #expect(m.state == .snowing(manual: true))
        m.stop(now: 2, drainDuration: 20)
        #expect(m.state == .draining(until: 22))
    }

    @Test func resetReturnsToWaiting() {
        var m = SnowStateMachine()
        m.startManually()
        m.reset()
        #expect(m.state == .waiting)
    }
}

@Suite final class ThemeTests {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    var store: ThemeStore {
        ThemeStore(builtInDirectory: root.appendingPathComponent("builtin"),
                   userDirectory: root.appendingPathComponent("user"))
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    func write(_ json: String, folder: String) throws -> URL {
        let url = root.appendingPathComponent("builtin/\(folder)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try Data(json.utf8).write(to: url.appendingPathComponent("theme.json"))
        return url
    }

    func writePNG(_ url: URL, width: Int, height: Int) throws {
        let ctx = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 0.5))
        ctx.fill(CGRect(x: 0, y: 0, width: width / 2, height: height))
        let image = try #require(ctx.makeImage())
        let dest = try #require(CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(dest, image, nil)
        #expect(CGImageDestinationFinalize(dest))
    }

    @Test func badThemesAreSkippedAndGoodOnesLoad() throws {
        _ = try write("{ not json", folder: "Broken")
        _ = try write(#"{"name":"Empty","images":["missing.png"]}"#, folder: "Empty")
        let good = try write(#"{"name":"Good","images":["a.png","missing.png"]}"#, folder: "Good")
        try writePNG(good.appendingPathComponent("a.png"), width: 20, height: 20)
        let themes = store.loadAll()
        #expect(themes.map(\.id) == ["builtin:Good"])
        #expect(themes.first?.images.count == 1)
    }

    @Test func themeCannotReachOutsideItsFolder() throws {
        let folder = try write(#"{"name":"Escape","images":["../a.png"]}"#, folder: "Escape")
        try writePNG(root.appendingPathComponent("builtin/a.png"), width: 20, height: 20)
        #expect(throws: ThemeError.noUsableImages("Escape")) {
            try ThemeStore.loadTheme(at: folder, id: "x")
        }
    }

    @Test func extremeManifestValuesAreClamped() throws {
        let json = #"{"name":"X","images":[],"size":99999,"speed":-5,"density":0}"#
        let m = try JSONDecoder().decode(ThemeManifest.self, from: Data(json.utf8))
        #expect(m.size == 256 && m.speed == 20 && m.density == 0.05)
    }

    @Test func importShrinksKeepsTransparencyAndAppends() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let big = root.appendingPathComponent("big.png")
        try writePNG(big, width: 2000, height: 1000)
        try store.importImages([big])
        try store.importImages([big])
        let theme = try #require(store.loadAll().first)
        #expect(theme.id == ThemeStore.importedThemeID)
        #expect(theme.images.count == 2)
        #expect(theme.images[0].width == 256 && theme.images[0].height == 128)
        #expect(![.none, .noneSkipLast, .noneSkipFirst].contains(theme.images[0].alphaInfo))
    }

    @Test func importRejectsNonImagesWithoutAddingAnything() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let good = root.appendingPathComponent("good.png")
        try writePNG(good, width: 20, height: 20)
        let bad = root.appendingPathComponent("bad.png")
        try Data("hello".utf8).write(to: bad)
        #expect(throws: ThemeError.notAnImage("bad.png")) { try store.importImages([good, bad]) }
        #expect(store.loadAll().isEmpty)
    }
}

@Suite struct WindowLedgeTests {
    let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)

    func window(_ id: Int, _ x: Double, _ y: Double, _ w: Double, _ h: Double) -> WindowInfo {
        WindowInfo(id: id, frame: CGRect(x: x, y: y, width: w, height: h))
    }
    func spans(_ windows: [WindowInfo], id: Int) -> [[CGFloat]] {
        WindowLedges.find(in: windows, screen: screen).filter { $0.windowID == id }.map { [$0.minX, $0.maxX] }
    }

    @Test func uncoveredWindowHasOneLedge() {
        #expect(spans([window(1, 100, 100, 400, 300)], id: 1) == [[106, 494]])
    }

    @Test func frontWindowSplitsTheEdgeBehindIt() {
        let windows = [window(1, 200, 50, 100, 300), window(2, 100, 100, 400, 300)]
        #expect(spans(windows, id: 2) == [[106, 200], [300, 494]])
        #expect(spans(windows, id: 1) == [[206, 294]])
    }

    @Test func windowsBehindOrBelowDoNotHideTheEdge() {
        #expect(spans([window(1, 100, 100, 400, 300), window(2, 0, 50, 900, 600)], id: 1) == [[106, 494]])
        #expect(spans([window(2, 0, 200, 900, 300), window(1, 100, 100, 400, 300)], id: 1) == [[106, 494]])
    }

    @Test func fullyCoveredFullScreenAndTinyEdgesAreSkipped() {
        #expect(spans([window(1, 0, 50, 900, 600), window(2, 100, 100, 400, 300)], id: 2).isEmpty)
        #expect(spans([window(1, 0, 0, 1000, 800)], id: 1).isEmpty)
        #expect(spans([window(1, 100, 100, 45, 300)], id: 1).isEmpty)
    }

    @Test func ledgesAreClippedToTheScreen() {
        #expect(spans([window(1, 900, 100, 400, 300)], id: 1) == [[906, 1000]])
        #expect(spans([window(1, 1200, 100, 400, 300)], id: 1).isEmpty)
    }
}

@Suite struct DockGeometryTests {
    let screen = CGRect(x: 0, y: 0, width: 2560, height: 1440)

    @Test func matchesAMeasuredDock() throws {
        let f = try #require(DockGeometry.frame(screen: screen, inset: 92, tileSize: 66, tiles: 18, separators: 1))
        #expect(abs(f.minX - 626) < 1 && abs(f.width - 1308) < 1 && f.minY == 1344)
    }

    @Test func hiddenDockHasNoFrame() {
        #expect(DockGeometry.frame(screen: screen, inset: 4, tileSize: 66, tiles: 18, separators: 1) == nil)
    }

    @Test func crowdedDockShrinksAndStaysOnScreen() throws {
        let f = try #require(DockGeometry.frame(screen: screen, inset: 62, tileSize: 66, tiles: 80, separators: 1))
        #expect(f.width == 2560 && f.minX == 0)
    }

    @Test func dockHidesWindowEdgesBehindIt() {
        let dock = WindowInfo(id: -1, frame: CGRect(x: 600, y: 1344, width: 1300, height: 96), cornerInset: 20)
        let window = WindowInfo(id: 1, frame: CGRect(x: 700, y: 1380, width: 400, height: 300))
        let ledges = WindowLedges.find(in: [dock, window], screen: screen)
        #expect(ledges.map(\.windowID) == [-1])
        #expect(ledges.first?.minX == 620 && ledges.first?.maxX == 1880)
    }
}
