import AppKit

enum MenuBarIcon {
    static func make() -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size)
        for name in ["MenuBarIcon", "MenuBarIcon@2x"] {
            guard let url = Bundle.main.url(forResource: name, withExtension: "png"),
                  let data = try? Data(contentsOf: url),
                  let bitmap = NSBitmapImageRep(data: data) else { continue }
            bitmap.size = size
            image.addRepresentation(bitmap)
        }
        if image.representations.isEmpty,
           let fallback = NSImage(systemSymbolName: "option", accessibilityDescription: "Space to GPT") {
            return fallback
        }
        image.isTemplate = false
        image.accessibilityDescription = "Space to GPT"
        return image
    }
}
