import AppKit
import Icons
import UILooks

/// The pieces of a card that take no click: the title, the sentence, the section titles, the two
/// lists side by side, the foot (StatusCard). In the menus' measures (MenuLayout).
@MainActor
enum CardParts {
    typealias C = DesignTokens.Color

    static func label(_ text: String, _ font: NSFont, _ color: NSColor) -> NSTextField {
        let field = NSTextField(labelWithString: text)
        field.font = font
        field.textColor = color
        field.lineBreakMode = .byTruncatingTail
        return field
    }

    static var small: NSFont { MenuLayout.detailFont }
    static var digits: NSFont { UILooks.monospacedDigits(DesignTokens.FontSize.body) }

    /// `views` in a line as tall as `height`, with the menu row's inset at both ends.
    static func line(_ views: [NSView], height: CGFloat? = nil, gap: CGFloat = 8, over: CGFloat = 0, under: CGFloat = 0) -> NSView {
        let stack = NSStackView(views: views)
        stack.spacing = UILooks.pt(gap)
        stack.translatesAutoresizingMaskIntoConstraints = false
        let box = NSView()
        box.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: MenuLayout.inset),
            stack.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -MenuLayout.inset),
        ])
        if let height {
            box.heightAnchor.constraint(equalToConstant: height).isActive = true
            stack.centerYAnchor.constraint(equalTo: box.centerYAnchor).isActive = true
        } else {
            stack.topAnchor.constraint(equalTo: box.topAnchor, constant: UILooks.pt(over)).isActive = true
            stack.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -UILooks.pt(under)).isActive = true
        }
        return box
    }

    static func header(_ title: String, detail: String?) -> NSView {
        let name = label(title, UILooks.font(DesignTokens.FontSize.body, weight: .semibold), C.textPrimary)
        name.setContentCompressionResistancePriority(.required, for: .horizontal)
        let said = label(detail ?? "", small, C.textMuted)
        said.lineBreakMode = .byTruncatingMiddle
        said.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return line([name, NSView(), said], over: 7, under: 9)
    }

    static func say(_ text: String, warn: Bool, width: CGFloat) -> NSView {
        wrapped(text, UILooks.font(DesignTokens.FontSize.body), warn ? C.accentAmberText : C.textPrimary, width: width, over: 2, under: 6)
    }

    static func note(_ text: String, warn: Bool, width: CGFloat) -> NSView {
        wrapped(text, small, warn ? C.accentAmberText : C.textMuted, width: width, over: 6, under: 6)
    }

    private static func wrapped(_ text: String, _ font: NSFont, _ color: NSColor, width: CGFloat, over: CGFloat, under: CGFloat) -> NSView {
        let field = NSTextField(wrappingLabelWithString: text)
        field.isSelectable = false
        field.font = font
        field.textColor = color
        field.preferredMaxLayoutWidth = width - 2 * MenuLayout.inset
        return line([field], over: over, under: under)
    }

    /// The menu's own section title, with the total or the titles of the two numbers at the right.
    static func section(_ title: String, value: String?, columns: [String]) -> NSView {
        let caption = NSTextField(labelWithString: "")
        caption.attributedStringValue = NSAttributedString(string: title.uppercased(), attributes: [
            .font: MenuLayout.captionFont, .foregroundColor: MenuStyle.current.secondaryText.withAlphaComponent(0.8), .kern: 0.6,
        ])
        var views: [NSView] = [caption, NSView()]
        if let value { views.append(label(value, UILooks.monospacedDigits(DesignTokens.FontSize.body, weight: .semibold), C.textPrimary)) }
        for (i, title) in columns.enumerated() {
            let head = label(title, small, C.textMuted)
            head.alignment = .right
            if i > 0 { head.widthAnchor.constraint(equalToConstant: CardRowView.secondWidth).isActive = true }
            views.append(head)
        }
        return line(views, height: MenuLayout.captionHeight, gap: 0)
    }

    static func rule() -> NSView {
        let line = NSView()
        line.wantsLayer = true
        line.layer?.backgroundColor = C.linePopover.cgColor
        line.heightAnchor.constraint(equalToConstant: DesignTokens.Stroke.hairline).isActive = true
        return line
    }

    // MARK: Two lists

    static func columns(_ left: StatusCard.Column, _ right: StatusCard.Column, width: CGFloat) -> NSView {
        let gap = UILooks.pt(22)
        let half = floor((width - 2 * MenuLayout.inset - gap) / 2)
        let stack = NSStackView(views: [column(left, width: half), column(right, width: half)])
        stack.alignment = .top
        stack.spacing = gap
        return line([stack], over: 4, under: 2)
    }

    private static func column(_ column: StatusCard.Column, width: CGFloat) -> NSView {
        let title = label(column.title, UILooks.font(DesignTokens.FontSize.body, weight: .semibold), C.textPrimary)
        let value = label(column.value, digits, column.warn ? C.accentAmberText : C.textSecondary)
        let bar = CardBar(parts: [(column.share, column.warn ? C.stateNeeds : C.textSecondary)])
        let stack = NSStackView(views: [pair(title, value), bar])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = UILooks.pt(5)
        stack.setCustomSpacing(UILooks.pt(7), after: bar)
        for (name, number) in column.rows {
            let row = pair(label(name, MenuLayout.font, C.textSecondary), label(number, digits, C.textPrimary))
            row.heightAnchor.constraint(equalToConstant: UILooks.rowHeight(26)).isActive = true
            stack.setCustomSpacing(0, after: stack.arrangedSubviews.last ?? bar)
            stack.addArrangedSubview(row)
        }
        stack.arrangedSubviews.forEach { $0.widthAnchor.constraint(equalToConstant: width).isActive = true }
        return stack
    }

    private static func pair(_ name: NSTextField, _ value: NSTextField) -> NSStackView {
        name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        value.setContentCompressionResistancePriority(.required, for: .horizontal)
        let row = NSStackView(views: [name, NSView(), value])
        row.spacing = UILooks.pt(6)
        return row
    }

    // MARK: The foot

    /// The buttons in lines no wider than the card; one at work says so in its place.
    static func foot(_ actions: [StatusCard.Action], width: CGFloat, close: @escaping () -> Void) -> NSView {
        let gap = UILooks.pt(6), room = width - 2 * MenuLayout.inset
        var lines: [[NSView]] = [[]], used: CGFloat = 0
        for action in actions {
            let view = button(action, close: close)
            let w = view.fittingSize.width
            if !lines[lines.count - 1].isEmpty, used + gap + w > room {
                lines.append([])
                used = 0
            }
            used += (lines[lines.count - 1].isEmpty ? 0 : gap) + w
            lines[lines.count - 1].append(view)
        }
        let column = NSStackView(views: lines.map { views in
            let row = NSStackView(views: views + [NSView()])
            row.spacing = gap
            return row
        })
        column.orientation = .vertical
        column.alignment = .leading
        column.spacing = gap
        return line([column], over: 9, under: 6)
    }

    private static func button(_ action: StatusCard.Action, close: @escaping () -> Void) -> NSView {
        let run: @MainActor @Sendable () -> Void = { if !action.stays { close() }; action.run() }
        guard let phase = action.phase else {
            return DesignButton.make(action.title, action.primary ? .primary : .secondary, compact: true, action: run)
        }
        let (text, done): (String, Bool) = switch phase {
        case .running(let words): (words, false)
        case .done(let words): (words, true)
        }
        let button = DesignButton.make(text, .secondary, compact: true) {}
        button.isEnabled = false
        button.attributedTitle = NSAttributedString(string: text, attributes: [
            .font: UILooks.font(DesignTokens.Button.Compact.fontSize, weight: DesignTokens.Button.Secondary.weight),
            .foregroundColor: done ? C.accentGreenText : C.textMuted,
        ])
        return button
    }
}

/// A bar in parts: each a share of the width, in its color, on the track.
final class CardBar: NSView {
    private let parts: [(Double, NSColor)]

    init(parts: [(Double, NSColor)], height: CGFloat = 6) {
        self.parts = parts
        super.init(frame: .zero)
        heightAnchor.constraint(equalToConstant: UILooks.pt(height)).isActive = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("CardBar is created in code") }

    override func draw(_ dirtyRect: NSRect) {
        let r = bounds.height / 2
        let track = NSBezierPath(roundedRect: bounds, xRadius: r, yRadius: r)
        DesignTokens.Color.lineControl.setFill()
        track.fill()
        track.addClip()
        var x: CGFloat = 0
        for (share, color) in parts {
            let w = bounds.width * CGFloat(min(max(share, 0), 1))
            color.setFill()
            NSRect(x: x, y: 0, width: w, height: bounds.height).fill()
            x += w
        }
    }
}
