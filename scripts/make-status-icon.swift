import AppKit
import Foundation

// Renders monochrome template menu-bar versions of the DrunkDeer Control Dock icon (rounded tile,
// two small keycaps, amber-style "D" keycap and status dot). Both are alpha masks used as
// template images, so macOS tints them like SF Symbols in light/dark menu bars.
//   - StatusBarIcon*.png      — outline style ("app-icon")
//   - StatusBarIconFill*.png  — filled style ("app-icon.fill")
// Run from the repository root: `swift scripts/make-status-icon.swift`

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let resources = root.appendingPathComponent("Resources", isDirectory: true)

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(
        calibratedRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

func renderIcon(pixelSize: Int, filled: Bool) -> Data {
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
    let ctx = graphics.cgContext
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.clear(CGRect(x: 0, y: 0, width: pixelSize, height: pixelSize))
    let scale = CGFloat(pixelSize) / 1024.0
    ctx.scaleBy(x: scale, y: scale)

    // Design coordinates (bottom-left origin), enlarged keycaps for legibility at 18 pt.
    let tileRect = NSRect(x: 24, y: 24, width: 976, height: 976)
    let tileRadius: CGFloat = 224
    let tile = NSBezierPath(roundedRect: tileRect, xRadius: tileRadius, yRadius: tileRadius)

    let small1 = NSBezierPath(roundedRect: NSRect(x: 128, y: 386, width: 204, height: 204), xRadius: 48, yRadius: 48)
    let small2 = NSBezierPath(roundedRect: NSRect(x: 362, y: 386, width: 204, height: 204), xRadius: 48, yRadius: 48)
    let bigRect = NSRect(x: 580, y: 360, width: 344, height: 344)
    let bigKey = NSBezierPath(roundedRect: bigRect, xRadius: 86, yRadius: 86)
    let dot = NSBezierPath(ovalIn: NSRect(x: 806, y: 760, width: 62, height: 62))

    let ink = NSColor.black

    func drawD() {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let font = NSFont.systemFont(ofSize: 252, weight: .heavy)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: ink,
            .paragraphStyle: paragraph,
        ]
        let letter = NSAttributedString(string: "D", attributes: attributes)
        let size = letter.size()
        letter.draw(at: NSPoint(x: bigRect.midX - size.width / 2, y: bigRect.midY - size.height / 2 + 4))
    }

    if filled {
        // Solid tile; keys and dot are knocked out; the D stays solid inside the big key hole.
        ink.setFill()
        tile.fill()
        ctx.saveGState()
        ctx.setBlendMode(.clear)
        small1.fill()
        small2.fill()
        bigKey.fill()
        dot.fill()
        ctx.restoreGState()
        drawD()
    } else {
        // Outline tile and keycaps; the D and dot are solid.
        ink.setStroke()
        tile.lineWidth = 74
        tile.stroke()
        small1.lineWidth = 64
        small1.stroke()
        small2.lineWidth = 64
        small2.stroke()
        bigKey.lineWidth = 78
        bigKey.stroke()
        ink.setFill()
        dot.fill()
        drawD()
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let outputs: [(String, Int, Bool)] = [
    ("StatusBarIcon.png", 18, false),
    ("StatusBarIcon@2x.png", 36, false),
    ("StatusBarIcon@3x.png", 54, false),
    ("StatusBarIconFill.png", 18, true),
    ("StatusBarIconFill@2x.png", 36, true),
    ("StatusBarIconFill@3x.png", 54, true),
]
for (name, size, filled) in outputs {
    try renderIcon(pixelSize: size, filled: filled).write(to: resources.appendingPathComponent(name))
}
print("Wrote template status bar icons to \(resources.path)")
