import AppKit
import Icons
import StateGlyph
import UILooks

/// The top of a bot's page: the state or the robot, the name, what kind of page it is, and lines of
/// facts under it (docs/design/bots/index.html).
@MainActor
final class BotHead: NSView {
    /// A fact: quiet words, or strong ones, or amber.
    struct Fact: Equatable {
        enum Tone: Equatable { case quiet, strong, warn }
        var text: String
        var tone: Tone = .quiet
    }

    private let glyph = StateGlyphView(size: DesignTokens.StateGlyph.sizes[2])
    private let icon = NSImageView(image: Icon.robot.fittedImage(size: UILooks.pt(DesignTokens.FontSize.glyph)))
    private let title = LineLook.label(UILooks.font(DesignTokens.FontSize.sheetTitle, weight: DesignTokens.FontWeight.semibold))
    private let kind = LineLook.label(UILooks.font(DesignTokens.FontSize.small, weight: DesignTokens.FontWeight.medium))
    private let facts = NSStackView()
    private(set) var said: [String] = []

    init() {
        super.init(frame: .zero)
        let row = NSStackView(views: [glyph, icon, title, kind])
        row.spacing = UILooks.pt(DesignTokens.Board.Card.gap)
        title.setContentHuggingPriority(.init(1), for: .horizontal)
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        facts.orientation = .vertical
        facts.alignment = .leading
        facts.spacing = UILooks.pt(DesignTokens.Stroke.hairline)
        let column = NSStackView(views: [row, facts])
        column.orientation = .vertical
        column.alignment = .leading
        column.spacing = UILooks.pt(DesignTokens.Project.Head.titleGap)
        column.translatesAutoresizingMaskIntoConstraints = false
        let line = NSView()
        line.wantsLayer = true
        line.layer?.backgroundColor = DesignTokens.Color.lineDefault.cgColor
        line.translatesAutoresizingMaskIntoConstraints = false
        addSubview(column)
        addSubview(line)
        let side = UILooks.pt(DesignTokens.Board.padding.left), pad = UILooks.pt(DesignTokens.Board.Card.padding)
        NSLayoutConstraint.activate([
            column.topAnchor.constraint(equalTo: topAnchor, constant: pad), column.leadingAnchor.constraint(equalTo: leadingAnchor, constant: side),
            column.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -side), column.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -pad),
            row.widthAnchor.constraint(equalTo: column.widthAnchor), facts.widthAnchor.constraint(equalTo: column.widthAnchor),
            line.leadingAnchor.constraint(equalTo: leadingAnchor), line.trailingAnchor.constraint(equalTo: trailingAnchor),
            line.bottomAnchor.constraint(equalTo: bottomAnchor), line.heightAnchor.constraint(equalToConstant: DesignTokens.Stroke.hairline),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("BotHead is created in code") }

    private struct Shown: Equatable {
        let state: GlyphState?
        let name: String, tag: String
        let lines: [[Fact]]
    }
    private var shown: Shown?

    func show(state: GlyphState?, name: String, tag words: String, lines: [[Fact]]) {
        // Each step of a session calls here: labels made again made the whole page lay out again
        // (280 ms with 30 full rounds, 2026-12-24).
        let new = Shown(state: state, name: name, tag: words, lines: lines)
        guard new != shown else { return }
        shown = new
        glyph.isHidden = state == nil
        icon.isHidden = state != nil
        if let state { glyph.state = state }
        icon.contentTintColor = DesignTokens.Color.textPrimary
        title.stringValue = LineLook.oneLine(name)
        title.toolTip = name
        title.textColor = DesignTokens.Color.textPrimary
        kind.stringValue = words
        kind.textColor = LineLook.soft
        facts.arrangedSubviews.forEach { $0.removeFromSuperview() }
        said = lines.map { $0.map(\.text).joined(separator: " · ") }
        for line in lines {
            let label = NSTextField(wrappingLabelWithString: "")
            label.isSelectable = false
            label.attributedStringValue = Self.words(line)
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            facts.addArrangedSubview(label)
            label.widthAnchor.constraint(equalTo: facts.widthAnchor).isActive = true
        }
    }

    private static func words(_ facts: [Fact]) -> NSAttributedString {
        let out = NSMutableAttributedString()
        for (index, fact) in facts.enumerated() {
            if index > 0 { out.append(NSAttributedString(string: "  ·  ", attributes: [.font: UILooks.font(DesignTokens.FontSize.meta), .foregroundColor: LineLook.soft])) }
            let color = switch fact.tone { case .quiet: LineLook.soft; case .strong: DesignTokens.Color.textPrimary; case .warn: DesignTokens.Color.accentAmberText }
            let weight = fact.tone == .strong ? DesignTokens.FontWeight.semibold : .regular
            out.append(NSAttributedString(string: LineLook.oneLine(fact.text), attributes: [.font: UILooks.monospacedDigits(DesignTokens.FontSize.meta, weight: weight), .foregroundColor: color]))
        }
        return out
    }
}
