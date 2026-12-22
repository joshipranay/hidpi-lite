import AppKit

/// Small colour icons for the menu, drawn in code so the app needs no image files.
enum MenuIcons {
    private static func tile(_ side: CGFloat, _ top: NSColor, _ bottom: NSColor, _ draw: @escaping (NSRect) -> Void) -> NSImage {
        NSImage(size: NSSize(width: side, height: side), flipped: false) { r in
            NSGradient(starting: top, ending: bottom)?.draw(in: NSBezierPath(roundedRect: r, xRadius: side * 0.26, yRadius: side * 0.26), angle: -90)
            draw(r)
            return true
        }
    }
    private static func rgb(_ h: Int) -> NSColor {
        NSColor(srgbRed: CGFloat(h >> 16) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: 1)
    }

    /// A letter "A" that shrinks with the text size it stands for.
    static func textSize(_ p: Preset) -> NSImage {
        let look: (CGFloat, Int, Int)
        switch p {
        case .large:  look = (20, 0xFF8A2B, 0xF4511E)
        case .medium: look = (16, 0xF5427F, 0xD3125F)
        case .small:  look = (13, 0x9A4DF0, 0x6A1BD1)
        case .native: look = (10, 0x9A9AA3, 0x6E6E78)
        }
        return tile(26, rgb(look.1), rgb(look.2)) { r in
            let s = NSAttributedString(string: "A", attributes: [.font: NSFont.systemFont(ofSize: look.0, weight: .bold), .foregroundColor: NSColor.white])
            let f = NSFont.systemFont(ofSize: look.0, weight: .bold)
            // centre on the capital letter's height, not the line box
            s.draw(at: NSPoint(x: r.midX - s.size().width / 2, y: r.midY - f.capHeight / 2 + f.descender))
        }
    }

    /// A plain system symbol, centred in the same width as the colour tiles so all titles line up.
    static func symbol(_ name: String) -> NSImage? {
        guard let i = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 14, weight: .regular)) else { return nil }
        let out = NSImage(size: NSSize(width: 26, height: 20), flipped: false) { r in
            i.draw(in: NSRect(x: r.midX - i.size.width / 2, y: r.midY - i.size.height / 2, width: i.size.width, height: i.size.height))
            return true
        }
        out.isTemplate = true
        return out
    }

    /// Sparkling screen when sharp scaling is on, plain grey screen when it is not.
    static func status(on: Bool) -> NSImage {
        tile(32, rgb(on ? 0xFF7A2B : 0x9A9AA3), rgb(on ? 0xD3125F : 0x6E6E78)) { r in
            let cfg = NSImage.SymbolConfiguration(pointSize: 15, weight: .semibold).applying(.init(paletteColors: [.white]))
            guard let i = NSImage(systemSymbolName: on ? "sparkles.tv" : "tv", accessibilityDescription: nil)?.withSymbolConfiguration(cfg) else { return }
            i.draw(in: NSRect(x: r.midX - i.size.width / 2, y: r.midY - i.size.height / 2, width: i.size.width, height: i.size.height))
        }
    }
}
