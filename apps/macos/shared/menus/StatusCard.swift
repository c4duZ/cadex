import AppKit
import Icons
import UILooks

/// The content of a status bar item's card (docs/spec/status-bar.md, Os cartões): a title, a
/// sentence with the conclusion, rows, bars and the buttons at the foot. Each item gives only its
/// blocks; the look is the app's menu for all (the same row, inset, letters and section titles;
/// the owner, 2026-12-25). Goes inside a HoverCard.
@MainActor
public enum StatusCard {
    public struct Row {
        public var title: String
        public var detail: String?
        public var value: String?
        /// The value in parts, each in its color ("+120" green, "−34" red).
        public var parts: [(String, NSColor)] = []
        /// A second number in a column of its own at the right (the processor beside the memory).
        public var second: String?
        public var icon: Icon?
        public var dot: NSColor?
        /// The value in a warning color (amber).
        public var warn: Bool
        /// The one in effect in a list of ways: a check at the right.
        public var checked = false
        /// The click acts here and the card stays (a mode, an account).
        public var stays = false
        /// Buttons at the row's end that act on it alone (edit, stop, update).
        public var buttons: [RowButton] = []
        public var action: (() -> Void)?

        public init(_ title: String, detail: String? = nil, value: String? = nil, second: String? = nil, icon: Icon? = nil, dot: NSColor? = nil,
                    warn: Bool = false, checked: Bool = false, stays: Bool = false, buttons: [RowButton] = [], action: (() -> Void)? = nil) {
            self.title = title
            self.detail = detail
            self.value = value
            self.second = second
            self.icon = icon
            self.dot = dot
            self.warn = warn
            self.checked = checked
            self.stays = stays
            self.buttons = buttons
            self.action = action
        }
    }

    public struct RowButton {
        public var icon: Icon
        public var tip: String
        /// Acts in place; false: it leads elsewhere and the card closes.
        public var stays: Bool
        public var run: () -> Void

        public init(_ icon: Icon, tip: String, stays: Bool = true, run: @escaping () -> Void) {
            self.icon = icon
            self.tip = tip
            self.stays = stays
            self.run = run
        }
    }

    public struct Action {
        public var title: String
        /// The light one: at most one in a card, only with something to do.
        public var primary: Bool
        public var stays: Bool
        public var phase: CardWork.Phase?
        public var problem: String?
        public var run: () -> Void

        public init(_ title: String, primary: Bool = false, stays: Bool = false, run: @escaping () -> Void) {
            self.title = title
            self.primary = primary
            self.stays = stays
            self.run = run
        }
    }

    /// One of two lists side by side (memory and processor): its bar, then who weighs the most.
    public struct Column {
        public var title: String
        public var value: String
        public var share: Double
        public var warn: Bool
        public var rows: [(String, String)]

        public init(_ title: String, value: String, share: Double, warn: Bool = false, rows: [(String, String)]) {
            self.title = title
            self.value = value
            self.share = share
            self.warn = warn
            self.rows = rows
        }
    }

    public enum Block {
        case header(String, detail: String? = nil)
        /// The card's conclusion, first of all: what the numbers mean.
        case say(String, warn: Bool = false)
        /// `value` in the primary text; `columns`: the titles of the rows' two numbers.
        case section(String, value: String? = nil, columns: [String] = [])
        case rows([Row])
        case note(String, warn: Bool = false)
        case actions([Action])
        case columns(Column, Column)
        /// A row with its bar (0 to 1, in a color; nil: no bar) and one short line under it, one block
        /// that lights and takes the click as a whole (an account in the accounts card).
        /// `second`: a thinner bar under the first; `dim`: an old reading, drawn faded (2026-12-15).
        case meter(Row, bar: Double?, color: NSColor, caption: String?, captionWarn: Bool = false,
                   second: (Double, NSColor)? = nil, dim: Bool = false)
    }

    /// The card's content between the panel's insets: 330 with them, the widest menu's; 430 for two lists.
    public static let width: CGFloat = 318
    public static let wide: CGFloat = 418

    /// The card for `blocks`; `close` runs before a row or button that leads elsewhere.
    public static func build(_ blocks: [Block], wide: Bool = false, close: @escaping () -> Void) -> NSView {
        let width = UILooks.pt(wide ? Self.wide : Self.width)
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 0
        func add(_ view: NSView, after gap: CGFloat = 0) {
            if let last = stack.arrangedSubviews.last { stack.setCustomSpacing(UILooks.pt(gap), after: last) }
            stack.addArrangedSubview(view)
            view.widthAnchor.constraint(equalToConstant: width).isActive = true
        }
        for block in blocks {
            switch block {
            case .header(let title, let detail):
                add(CardParts.header(title, detail: detail))
                add(CardParts.rule())
                add(NSView.gap(UILooks.pt(6)))
            case .say(let text, let warn): add(CardParts.say(text, warn: warn, width: width))
            case .section(let title, let value, let columns): add(CardParts.section(title, value: value, columns: columns), after: 4)
            case .rows(let rows): rows.forEach { add(CardRowView($0, close: close)) }
            case .note(let text, let warn): add(CardParts.note(text, warn: warn, width: width))
            case .columns(let left, let right): add(CardParts.columns(left, right, width: width), after: 4)
            case .meter(let row, let bar, let color, let caption, let warn, let second, let dim):
                let view = CardMeterView(row, bar: bar, color: color, caption: caption, warn: warn, second: second, close: close)
                if dim { view.alphaValue = 0.5 }
                add(view)
            case .actions(let actions):
                if let problem = actions.compactMap(\.problem).first { add(CardParts.note(problem, warn: true, width: width)) }
                add(CardParts.rule(), after: 6)
                add(CardParts.foot(actions, width: width, close: close))
            }
        }
        return stack
    }
}

extension NSView {
    static func gap(_ height: CGFloat) -> NSView {
        let view = NSView()
        view.heightAnchor.constraint(equalToConstant: height).isActive = true
        return view
    }
}
