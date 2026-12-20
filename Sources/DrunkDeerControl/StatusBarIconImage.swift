import AppKit
import DrunkDeerKit

/// Builds the NSImage for a status-bar icon setting. SF Symbols and both app-icon variants are
/// template images (they adapt to the menu bar appearance); the app-icon variants use monochrome
/// alpha-mask renderings of the Dock icon at 1x/2x/3x menu-bar sizes from Resources.
enum StatusBarIconImage {
    static func image(for id: String) -> NSImage? {
        switch id {
        case StatusBarIconCatalog.appIconFillSymbol:
            return appIcon(resourcePrefix: "StatusBarIconFill")
        case StatusBarIconCatalog.appIconSymbol:
            return appIcon(resourcePrefix: "StatusBarIcon")
        default:
            let image = NSImage(systemSymbolName: id, accessibilityDescription: "DrunkDeer Control")
            image?.isTemplate = true
            return image
        }
    }

    private static var cache: [String: NSImage] = [:]

    private static func appIcon(resourcePrefix: String) -> NSImage? {
        if let cached = cache[resourcePrefix] { return cached }
        let image = NSImage(size: NSSize(width: 18, height: 18))
        var added = false
        for suffix in ["", "@2x", "@3x"] {
            let name = resourcePrefix + suffix
            guard let url = Bundle.main.url(forResource: name, withExtension: "png"),
                  let data = try? Data(contentsOf: url),
                  let rep = NSBitmapImageRep(data: data) else { continue }
            rep.size = NSSize(width: 18, height: 18)
            image.addRepresentation(rep)
            added = true
        }
        guard added else { return nil }
        image.isTemplate = true
        image.accessibilityDescription = "DrunkDeer Control"
        cache[resourcePrefix] = image
        return image
    }
}
