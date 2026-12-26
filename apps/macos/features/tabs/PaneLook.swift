import AppKit

/// How the tiled panes look and divide (docs/spec/tabs.md, "Mosaico"): the mosaic's shares, the
/// gap, the focus line and the dimming of the others, read from `layout.json` in the app's folder.
/// A missing file or key keeps the default; a value out of its range is left out, one by one. The
/// file is read again when its date changes, so a save counts at the next ⌘D or focus change
/// (the tiling spec the owner brought on 2026-12-06; its numbers are the defaults).
struct PaneLook: Equatable {
    /// The main pane's share of the width with 3 or 4 panes, and from `twoColumnsFrom` on.
    var mainShare: CGFloat = 0.55
    var mainShareWide: CGFloat = 0.4
    /// From this many panes the stack beside the main one splits in two columns.
    var twoColumnsFrom = 5
    /// A document docked beside the terminals: its share of the width.
    var pageShare: CGFloat = 0.5
    /// The focused pane's line, in points; its color (nil: the theme's accent) and opacity.
    var focusLine: CGFloat = 1.5
    var focusColor: NSColor?
    var focusOpacity: CGFloat = 0.55
    /// The panes without focus, while there are several.
    var restAlpha: CGFloat = 0.88
    /// Between the panes and around them, in points.
    var gap: CGFloat = 10
    /// Under a translucent window, the desktop shows in the gaps and each pane has its own ground.
    var gapsShowDesktop = false
    var paneOpacity: CGFloat = 0.9

    /// The defaults with what `json` sets in range; the keys it set wrong, for the log.
    static func parse(_ json: [String: Any]) -> (look: PaneLook, problems: [String]) {
        var look = PaneLook(), problems: [String] = []
        func number(_ key: String, _ range: ClosedRange<CGFloat>, _ apply: (CGFloat) -> Void) {
            guard let value = json[key] else { return }
            // By the CF type: a 0 or a 1 read from JSON also `is Bool`, and "gap": 0 was refused (2026-12-26).
            guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
                  case let n = CGFloat(number.doubleValue), range.contains(n) else {
                return problems.append("\(key): fora de \(range.lowerBound)–\(range.upperBound), vale o padrão")
            }
            apply(n)
        }
        number("mainShare", 0.2...0.8) { look.mainShare = $0 }
        number("mainShareWide", 0.2...0.8) { look.mainShareWide = $0 }
        number("twoColumnsFrom", 3...12) { look.twoColumnsFrom = Int($0) }
        number("pageShare", 0.2...0.8) { look.pageShare = $0 }
        number("focusLine", 0...6) { look.focusLine = $0 }
        number("focusOpacity", 0...1) { look.focusOpacity = $0 }
        number("restAlpha", 0.2...1) { look.restAlpha = $0 }
        number("gap", 0...40) { look.gap = $0 }
        number("paneOpacity", 0.3...1) { look.paneOpacity = $0 }
        if let value = json["focusColor"], (value as? String) != "" {
            if let color = (value as? String).flatMap(Self.color) { look.focusColor = color } else {
                problems.append("focusColor: use \"#rrggbb\", vale a cor do tema")
            }
        }
        if let value = json["gapsShowDesktop"] {
            if let flag = value as? Bool { look.gapsShowDesktop = flag } else { problems.append("gapsShowDesktop: true ou false") }
        }
        return (look, problems)
    }

    /// "#rrggbb" or "rrggbb".
    static func color(_ text: String) -> NSColor? {
        let hex = text.hasPrefix("#") ? String(text.dropFirst()) : text
        guard hex.count == 6, let value = UInt32(hex, radix: 16) else { return nil }
        return NSColor(srgbRed: CGFloat(value >> 16 & 0xFF) / 255, green: CGFloat(value >> 8 & 0xFF) / 255,
                       blue: CGFloat(value & 0xFF) / 255, alpha: 1)
    }
}
