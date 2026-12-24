// Draws the starter artwork. Usage: swift scripts/make-art.swift Resources/Themes
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Resources/Themes")
func rgb(_ hex: Int, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: a)
}
let red = rgb(0xD9202E), darkRed = rgb(0xA81420), cream = rgb(0xFFFDF8), green = rgb(0x1F9D55)

/// Draws on a 256x256 transparent canvas with a soft shadow, so light art shows on light windows.
func png(_ draw: () -> Void) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 256, pixelsHigh: 256, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = ctx
    ctx.cgContext.setShadow(offset: .zero, blur: 12, color: rgb(0x24507A, 0.75).cgColor)
    ctx.cgContext.beginTransparencyLayer(auxiliaryInfo: nil)
    draw()
    ctx.cgContext.endTransparencyLayer()
    ctx.flushGraphics()
    return rep.representation(using: .png, properties: [:])!
}
func p(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: x, y: y) }
func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> NSBezierPath {
    NSBezierPath(ovalIn: NSRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
}
func clipped(_ path: NSBezierPath, _ draw: () -> Void) {
    NSGraphicsContext.saveGraphicsState(); path.addClip(); draw(); NSGraphicsContext.restoreGraphicsState()
}

/// Six arms, each with side branches at the given distances and lengths.
func flake(branches: [(at: CGFloat, length: CGFloat)], width: CGFloat, hub: CGFloat) {
    NSColor.white.set()
    for i in 0..<6 {
        NSGraphicsContext.saveGraphicsState()
        let t = NSAffineTransform()
        t.translateX(by: 128, yBy: 128); t.rotate(byDegrees: CGFloat(i) * 60); t.concat()
        let path = NSBezierPath()
        path.lineWidth = width; path.lineCapStyle = .round
        path.move(to: .zero); path.line(to: p(0, 104))
        for b in branches { for side in [-1.0, 1.0] as [CGFloat] {
            path.move(to: p(0, b.at)); path.line(to: p(side * b.length * 0.8, b.at + b.length * 0.6))
        } }
        path.stroke()
        NSGraphicsContext.restoreGraphicsState()
    }
    if hub > 0 { circle(128, 128, hub).fill() }
}

func santaHat() {
    let body = NSBezierPath()
    body.move(to: p(44, 78))
    body.curve(to: p(150, 222), controlPoint1: p(56, 150), controlPoint2: p(96, 220))
    body.curve(to: p(224, 112), controlPoint1: p(196, 222), controlPoint2: p(222, 170))
    body.curve(to: p(180, 150), controlPoint1: p(212, 132), controlPoint2: p(196, 146))
    body.curve(to: p(204, 78), controlPoint1: p(192, 128), controlPoint2: p(200, 104))
    body.close()
    red.setFill(); body.fill()
    let fold = NSBezierPath()
    fold.move(to: p(180, 150)); fold.curve(to: p(140, 178), controlPoint1: p(168, 166), controlPoint2: p(154, 174))
    fold.lineWidth = 7; fold.lineCapStyle = .round; darkRed.setStroke(); fold.stroke()
    cream.setFill()
    NSBezierPath(roundedRect: NSRect(x: 26, y: 40, width: 196, height: 50), xRadius: 25, yRadius: 25).fill()
    circle(222, 106, 24).fill()
}

func candyCane() {
    let cane = NSBezierPath()
    cane.move(to: p(160, 34)); cane.line(to: p(160, 164))
    cane.appendArc(withCenter: p(118, 164), radius: 42, startAngle: 0, endAngle: 180)
    cane.line(to: p(76, 146))
    let outline = NSBezierPath(cgPath: cane.cgPath.copy(strokingWithWidth: 36, lineCap: .round, lineJoin: .round, miterLimit: 1))
    cream.setFill(); outline.fill()
    clipped(outline) {
        red.setStroke()
        for i in 0..<9 {
            let s = NSBezierPath(); s.lineWidth = 15
            let y = CGFloat(i) * 38 - 50
            s.move(to: p(20, y)); s.line(to: p(236, y + 125)); s.stroke()
        }
    }
}

/// Peppermint swirl disc, optionally with wrapper ends.
func candy(_ color: NSColor, wrapped: Bool) {
    let r: CGFloat = wrapped ? 60 : 96
    if wrapped {
        for side in [-1.0, 1.0] as [CGFloat] {
            let w = NSBezierPath()
            w.move(to: p(128 + side * 48, 128)); w.line(to: p(128 + side * 112, 176))
            w.line(to: p(128 + side * 98, 128)); w.line(to: p(128 + side * 112, 80)); w.close()
            w.lineJoinStyle = .round; w.lineWidth = 8
            color.set(); w.fill(); w.stroke()
        }
    }
    let disc = circle(128, 128, r)
    cream.setFill(); disc.fill()
    clipped(disc) {
        color.setFill()
        for i in 0..<6 {
            let a = CGFloat(i) * .pi / 3
            func at(_ d: CGFloat, _ t: CGFloat) -> NSPoint { p(128 + cos(a + t) * d, 128 + sin(a + t) * d) }
            let s = NSBezierPath()
            s.move(to: p(128, 128))
            s.curve(to: at(r * 1.1, 0.9), controlPoint1: at(r * 0.4, 0), controlPoint2: at(r * 0.8, 0.3))
            s.line(to: at(r * 1.3, 1.2))
            s.line(to: at(r * 1.1, 1.42))
            s.curve(to: p(128, 128), controlPoint1: at(r * 0.8, 0.82), controlPoint2: at(r * 0.4, 0.52))
            s.fill()
        }
    }
}

let art: [String: Data] = [
    "flake-1.png": png { flake(branches: [(44, 34), (72, 26)], width: 11, hub: 0) },
    "flake-2.png": png { flake(branches: [(62, 40)], width: 13, hub: 22) },
    "flake-3.png": png { flake(branches: [(30, 22), (54, 30), (80, 18)], width: 9, hub: 12) },
    "santa-hat.png": png(santaHat),
    "candy-cane.png": png(candyCane),
    "peppermint.png": png { candy(red, wrapped: false) },
    "candy-red.png": png { candy(red, wrapped: true) },
    "candy-green.png": png { candy(green, wrapped: true) },
]
let flakes = ["flake-1.png", "flake-2.png", "flake-3.png"]
let sweets = ["candy-cane.png", "peppermint.png", "candy-red.png", "candy-green.png"]
let themes: [(String, [String], [String: Double])] = [
    ("Snowflakes", flakes, ["size": 26, "speed": 85, "spin": 0.6, "density": 1]),
    ("Santa Hats", ["santa-hat.png"], ["size": 52, "speed": 110, "spin": 0.5, "density": 0.4]),
    ("Candy", sweets, ["size": 46, "speed": 120, "spin": 1.0, "density": 0.4]),
    ("Christmas Mix", flakes + ["santa-hat.png"] + sweets, ["size": 40, "speed": 100, "spin": 0.7, "density": 0.6]),
]
for (name, images, numbers) in themes {
    let dir = out.appendingPathComponent(name)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    for i in images { try art[i]!.write(to: dir.appendingPathComponent(i)) }
    var json: [String: Any] = numbers
    json["name"] = name; json["images"] = images
    try JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys])
        .write(to: dir.appendingPathComponent("theme.json"))
}
