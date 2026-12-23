import AppKit
import Menus
import Strings
import UILooks

/// "Read all": the whole request under its card, with the answers after its last word
/// (components.board.reader). It holds the request it was opened with; when the card's is no longer that
/// one it closes, and its buttons can only ever answer that one.
@MainActor
final class BoardReader {
    private let panel = AnchoredPanel()
    private(set) var open: (card: String, ask: BoardAsk)?
    private(set) var content: BoardReadView?
    /// Puts the content on the screen; a test keeps it off the owner's.
    lazy var present: (NSView, NSView, CGFloat) -> Void = { [panel] in panel.show($0, below: $1, width: $2) }

    init() { panel.onClose = { [weak self] in self?.open = nil; self?.content = nil } }

    func read(_ card: BoardCard, under view: NSView, answer: @escaping @MainActor (BoardAsk, BoardReply) -> Void) {
        guard let ask = card.ask else { return }
        if open?.card == card.id { return close() }
        close()
        let view = view, made = BoardReadView(ask) { [weak self] reply in
            self?.close()
            answer(ask, reply)
        }
        present(made, view, UILooks.pt(BD.Reader.width))
        // After it: showing it closes the one open before, which forgets.
        open = (card.id, ask)
        content = made
    }

    /// The board's cards now: the request read is another one, or is gone, and it closes.
    func follow(_ cards: [BoardCard]) {
        guard let open, cards.first(where: { $0.id == open.card })?.ask != open.ask else { return }
        close()
    }

    func close() {
        panel.close()
        open = nil
        content = nil
    }
}

/// The request's text and its buttons, one document: past the tallest it scrolls, and the buttons
/// come after the text, so Allow is reached through all of it.
@MainActor
final class BoardReadView: NSView {
    typealias R = BD.Reader
    private(set) var buttons: [NSButton] = []
    let words: NSTextField

    init(_ ask: BoardAsk, answer: @escaping @MainActor (BoardReply) -> Void) {
        let width = UILooks.pt(R.width), pad = UILooks.pt(R.padding), inner = width - pad * 2
        words = NSTextField(wrappingLabelWithString: "")
        super.init(frame: .zero)
        words.attributedStringValue = Self.text(ask)
        words.isSelectable = false
        words.preferredMaxLayoutWidth = inner
        let row = NSStackView()
        row.spacing = UILooks.pt(R.buttonGap)
        if ask.kind == .permission {
            buttons = [BoardAnswer.button(T("Allow", "Permitir"), .primary) { answer(.allow) },
                       BoardAnswer.button(T("Deny", "Negar"), .secondary) { answer(.deny) }]
        } else {
            // One under the other, each label whole.
            row.orientation = .vertical
            row.alignment = .leading
            buttons = ask.options.enumerated().map { index, option in Self.option(option, width: inner) { answer(.option(index)) } }
        }
        buttons.forEach(row.addArrangedSubview)
        let stack = NSStackView(views: [words, row])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = UILooks.pt(R.gap)
        stack.edgeInsets = NSEdgeInsets(top: pad, left: pad, bottom: pad, right: pad)
        stack.translatesAutoresizingMaskIntoConstraints = false
        let page = BoardContent()
        page.translatesAutoresizingMaskIntoConstraints = false
        page.addSubview(stack)
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = page
        scroll.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scroll)
        let fits = scroll.heightAnchor.constraint(equalTo: page.heightAnchor)
        // Under the text's own: past the tallest it is the panel that stops, not the text that is cut.
        fits.priority = .defaultLow
        words.setContentCompressionResistancePriority(.required, for: .vertical)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: page.topAnchor), stack.bottomAnchor.constraint(equalTo: page.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: page.leadingAnchor), stack.trailingAnchor.constraint(equalTo: page.trailingAnchor),
            page.topAnchor.constraint(equalTo: scroll.contentView.topAnchor), page.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            page.widthAnchor.constraint(equalToConstant: width), words.widthAnchor.constraint(lessThanOrEqualToConstant: inner),
            scroll.topAnchor.constraint(equalTo: topAnchor), scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor), scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            widthAnchor.constraint(equalToConstant: width), scroll.heightAnchor.constraint(lessThanOrEqualToConstant: UILooks.pt(R.maxHeight)), fits,
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("BoardReadView is created in code") }

    /// Line by line as the agent gave it, with what does not show written out.
    private static func text(_ ask: BoardAsk) -> NSAttributedString {
        typealias S = BoardLook.C.Says
        let text = NSMutableAttributedString()
        if !ask.lead.isEmpty {
            text.append(NSAttributedString(string: BoardWords.visible(ask.lead) + "\n", attributes: [.font: UILooks.font(S.fontSize), .foregroundColor: S.color]))
        }
        text.append(NSAttributedString(string: BoardWords.visible(ask.body), attributes: [
            .font: ask.kind == .permission ? UILooks.monospaced(S.code) : UILooks.font(S.fontSize), .foregroundColor: S.asks]))
        return text
    }

    /// An option: as wide as its words, or the panel's width in as many lines as they take.
    private static func option(_ words: String, width: CGFloat, _ action: @escaping @MainActor () -> Void) -> NSButton {
        guard DesignButton.compactWidth(words) > width else { return BoardAnswer.button(words, .secondary, action) }
        let button = BoardAnswer.button(words, .secondary, fill: true, action)
        let title = NSMutableAttributedString(attributedString: button.attributedTitle), style = NSMutableParagraphStyle()
        style.lineBreakMode = .byWordWrapping
        title.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: title.length))
        button.cell?.wraps = true
        button.attributedTitle = title
        let room = NSSize(width: width - UILooks.pt(DesignTokens.Button.Compact.paddingX) * 2, height: .greatestFiniteMagnitude)
        let tall = title.boundingRect(with: room, options: [.usesLineFragmentOrigin, .usesFontLeading]).height
        button.constraints.first { $0.firstAttribute == .height }?.constant = ceil(tall) + UILooks.pt(R.buttonGap) * 2
        button.widthAnchor.constraint(equalToConstant: width).isActive = true
        return button
    }
}
