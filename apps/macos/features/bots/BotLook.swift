import AppKit
import UILooks

/// The measures of the bot's page that no token has (docs/design/bots/linha-do-tempo.html).
@MainActor
enum BotLook {
    static let switchWidth: CGFloat = 230
    static let days: CGFloat = 60, daysSide: CGFloat = 14
    /// In the timeline, from the top: the stretch's title, the hours, where the bars begin.
    static let title: CGFloat = 14, hours: CGFloat = 38, bands: CGFloat = 58, bars: CGFloat = 66
    static let row: CGFloat = 42, bar: CGFloat = 12, words: CGFloat = 15, foot: CGFloat = 20
    static let chipSide: CGFloat = 8, chipTall: CGFloat = 20
    static let wheel: CGFloat = 12
    /// In the list.
    static let heading: CGFloat = 38, line: CGFloat = 48, column: CGFloat = 860, inset: CGFloat = 18

    static var strip: BotStrip.Scale {
        let zoom = Double(UILooks.zoom)
        return BotStrip.Scale(minute: 22 * zoom, gap: 92 * zoom, side: 20 * zoom, least: 5 * zoom, space: 8 * zoom)
    }

    static func color(_ kind: BotActivity.Kind) -> NSColor {
        switch kind {
        case .working: DesignTokens.Color.stateWorking
        case .needs: DesignTokens.Color.stateNeeds
        case .failed, .missing: DesignTokens.Color.stateFailed
        case .done: DesignTokens.Color.textSecondary
        case .answer: DesignTokens.Color.textPrimary
        case .wait: DesignTokens.Color.accentAmberText
        }
    }

    static var name: NSFont { UILooks.font(DesignTokens.FontSize.meta, weight: DesignTokens.FontWeight.semibold) }
    static var rest: NSFont { UILooks.monospacedDigits(DesignTokens.FontSize.meta) }

    /// "APP-18 · loop-akt · 14 min", the name strong.
    static func words(_ name: String, _ rest: String) -> NSAttributedString {
        let out = NSMutableAttributedString(string: LineLook.oneLine(name), attributes: [.font: self.name, .foregroundColor: DesignTokens.Color.textPrimary])
        if !rest.isEmpty { out.append(NSAttributedString(string: " · " + LineLook.oneLine(rest), attributes: [.font: self.rest, .foregroundColor: LineLook.soft])) }
        return out
    }

    static func title(_ text: String) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [.font: UILooks.monospacedDigits(DesignTokens.FontSize.body, weight: DesignTokens.FontWeight.semibold), .foregroundColor: DesignTokens.Color.textPrimary])
    }
}
