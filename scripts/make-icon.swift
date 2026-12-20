import AppKit
import Foundation

// Renders the DrunkDeer Control Dock icon: a dark rounded tile with two keycaps and an amber "D" key.
// Run from the repository root: `swift scripts/make-icon.swift`

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let iconset = root.appendingPathComponent("Resources/AppIcon.iconset", isDirectory: true)
let icns = root.appendingPathComponent("Resources/AppIcon.icns")

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(
        calibratedRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

func renderIcon(pixelSize: Int) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    let graphics = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = graphics
    let scale = CGFloat(pixelSize) / 1024.0
    graphics.cgContext.scaleBy(x: scale, y: scale)
    graphics.cgContext.setAllowsAntialiasing(true)
    graphics.cgContext.setShouldAntialias(true)

    // Tile
    let tileRect = NSRect(x: 100, y: 100, width: 824, height: 824)
    let tile = NSBezierPath(roundedRect: tileRect, xRadius: 186, yRadius: 186)
    NSGradient(starting: color(0x20242E), ending: color(0x0C0F16))!.draw(in: tile, angle: -90)
    color(0xFFFFFF, 0.10).setStroke()
    tile.lineWidth = 5
    tile.stroke()

    // Small grey keycaps
    for originX in [CGFloat(252), CGFloat(398)] {
        let rect = NSRect(x: originX, y: 434, width: 124, height: 124)
        let path = NSBezierPath(roundedRect: rect, xRadius: 30, yRadius: 30)
        NSGradient(starting: color(0x333A48), ending: color(0x232833))!.draw(in: path, angle: -90)
        color(0x5B657A, 0.9).setStroke()
        path.lineWidth = 4
        path.stroke()
    }

    // Amber primary keycap
    let keyRect = NSRect(x: 566, y: 410, width: 238, height: 238)
    let keyPath = NSBezierPath(roundedRect: keyRect, xRadius: 54, yRadius: 54)
    let shadow = NSShadow()
    shadow.shadowColor = color(0x000000, 0.45)
    shadow.shadowBlurRadius = 28
    shadow.shadowOffset = NSSize(width: 0, height: -14)
    NSGraphicsContext.saveGraphicsState()
    shadow.set()
    color(0x1A1208).setFill()
    keyPath.fill()
    NSGraphicsContext.restoreGraphicsState()

    NSGradient(starting: color(0xFFC464), ending: color(0xEFA033))!.draw(in: keyPath, angle: -90)
    color(0xFFFFFF, 0.30).setStroke()
    keyPath.lineWidth = 5
    keyPath.stroke()

    // Letter D
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    let font = NSFont.systemFont(ofSize: 168, weight: .heavy)
    let attributes: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: color(0x15171D),
        .paragraphStyle: paragraph,
    ]
    let letter = NSAttributedString(string: "D", attributes: attributes)
    let letterSize = letter.size()
    letter.draw(at: NSPoint(x: keyRect.midX - letterSize.width / 2, y: keyRect.midY - letterSize.height / 2 + 2))

    // Small amber status dot
    let dotRect = NSRect(x: 744, y: 704, width: 40, height: 40)
    let dot = NSBezierPath(ovalIn: dotRect)
    NSGradient(starting: color(0xFFD27A), ending: color(0xF2A33A))!.draw(in: dot, angle: -90)
    color(0xFFFFFF, 0.35).setStroke()
    dot.lineWidth = 3
    dot.stroke()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let fm = FileManager.default
try? fm.removeItem(at: iconset)
try fm.createDirectory(at: iconset, withIntermediateDirectories: true)

let entries: [(String, Int)] = [
    ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024),
]
for (name, size) in entries {
    try renderIcon(pixelSize: size).write(to: iconset.appendingPathComponent(name))
}

let task = Process()
task.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
task.arguments = ["-c", "icns", iconset.path, "-o", icns.path]
try task.run()
task.waitUntilExit()
guard task.terminationStatus == 0 else {
    fputs("iconutil failed with status \(task.terminationStatus)\n", stderr)
    exit(1)
}
try? fm.removeItem(at: iconset)
print("Wrote \(icns.path)")
