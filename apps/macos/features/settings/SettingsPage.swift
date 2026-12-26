import AppKit
import Customize
import Icons
import Strings
import UILooks

/// A settings page (components.settingsWindow): its name, then its groups, each a label over one box
/// of options; and the controls the options use. The search's results are the same rows, made only
/// where they show (LazyRows).
@MainActor
enum SettingsPage {
    private typealias W = DesignTokens.SettingsWindow

    /// `back`: the page this one is inside of. `more`: whether "More options" is open, and its click.
    static func make(title: String, note: String? = nil, icon: NSImage? = nil, back: (() -> Void)? = nil, groups: [SettingsGroup],
                     more: (open: Bool, flip: () -> Void)? = nil) -> NSScrollView {
        var pieces: [(view: NSView, above: CGFloat)] = [(head(title, note, icon, back), 0)]
        for (index, group) in groups.enumerated() where group.view != nil || !group.items.isEmpty {
            var above = UILooks.pt(index == 0 ? W.Page.headGap : W.Page.groupGap)
            if group.more, let more {
                pieces.append((fold(count: group.items.count, open: more.open, more.flip), UILooks.pt(W.Page.groupGap) / 2))
                guard more.open else { continue }
                above = UILooks.pt(W.Group.Label.gap)
            }
            if let title = group.title {
                pieces.append((label(title), above))
                above = UILooks.pt(W.Group.Label.gap)
            }
            pieces.append((group.view?() ?? box(group.items), above))
        }
        return scroll(pieces)
    }

    /// The search's results, under each section's name; only the rows in reach exist, and one made
    /// for a letter stays for the next in `kept` (finding takes 1 ms, making a row 1.4; 2026-12-26).
    static func results(_ title: String, _ found: [(section: String, items: [SettingsItem])], none: String, kept: KeptRows) -> NSScrollView {
        guard !found.isEmpty else { return scroll([(head(title, none, nil, nil), 0)]) }
        let height = label(title).fittingSize.height
        var rows: [LazyRows.Row] = []
        for (section, items) in found {
            rows.append(.init(height: height, above: UILooks.pt(W.Page.groupGap), make: { label(section) }))
            for (i, item) in items.enumerated() {
                rows.append(.init(height: SettingsRowView.height(item), above: i == 0 ? UILooks.pt(W.Group.Label.gap) : 0,
                                  make: { kept.row(item, in: section, first: i == 0, last: i == items.count - 1) }))
            }
        }
        return scroll([(head(title, nil, nil, nil), 0), (LazyRows(rows), UILooks.pt(W.Page.headGap))])
    }

    /// The options of a group, one on the other.
    static func box(_ items: [SettingsItem]) -> NSView {
        let stack = FrameField.column(items.enumerated().map { SettingsRowView($1, first: $0 == 0, last: $0 == items.count - 1) }, gap: 0)
        stack.arrangedSubviews.forEach { $0.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true }
        return stack
    }

    /// A group's name over its box.
    static func label(_ text: String) -> NSView {
        typealias L = W.Group.Label
        let label = FrameField.text(text, size: L.fontSize, color: L.color, weight: L.weight)
        let inset = FrameBox()
        inset.hold(label, padding: NSEdgeInsets(top: 0, left: L.inset, bottom: 0, right: 0))
        return inset
    }

    private static func head(_ title: String, _ note: String?, _ icon: NSImage?, _ back: (() -> Void)?) -> NSView {
        typealias P = DesignTokens.Project
        let name = FrameField.text(title, size: P.Title.fontSize, color: SettingsColors.text, weight: P.Title.weight)
        var words: [NSView] = [name]
        if let note { words.append(FrameField.wrapping(note, color: SettingsColors.secondaryText)) }
        var row: [NSView] = [FrameField.column(words, gap: P.Head.titleGap)]
        if let icon {
            let image = NSImageView(image: icon)
            let side = UILooks.pt(P.Title.fontSize) * 3
            image.widthAnchor.constraint(equalToConstant: side).isActive = true
            image.heightAnchor.constraint(equalToConstant: side).isActive = true
            row.insert(image, at: 0)
        }
        if let back {
            let button = NSButton(image: Icon.caretLeft.image(size: UILooks.pt(W.Nav.Row.icon)), target: nil, action: nil)
            button.isBordered = false
            button.contentTintColor = SettingsColors.secondaryText
            button.target = ActionBox.keep(button, back)
            button.action = #selector(ActionBox.fire)
            button.setAccessibilityLabel(T("Back", "Voltar"))
            row.insert(button, at: 0)
        }
        let stack = NSStackView(views: row)
        stack.spacing = UILooks.pt(W.Row.controlGap)
        return stack
    }

    /// "› More options (7)".
    private static func fold(count: Int, open: Bool, _ flip: @escaping () -> Void) -> NSView {
        let button = NSButton(title: " " + T("More options", "Mais opções") + " (\(count))", target: nil, action: nil)
        button.image = (open ? Icon.caretDown : .caretRight).image(size: UILooks.pt(W.Group.Label.fontSize))
        button.imagePosition = .imageLeading
        button.isBordered = false
        button.font = UILooks.font(DesignTokens.FontSize.body)
        button.contentTintColor = SettingsColors.secondaryText
        button.attributedTitle = NSAttributedString(string: button.title, attributes: [
            .font: UILooks.font(DesignTokens.FontSize.body), .foregroundColor: SettingsColors.secondaryText,
        ])
        button.target = ActionBox.keep(button, flip)
        button.action = #selector(ActionBox.fire)
        return button
    }

    private static func scroll(_ pieces: [(view: NSView, above: CGFloat)]) -> NSScrollView {
        let document = FlippedView()
        document.translatesAutoresizingMaskIntoConstraints = false
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = document
        let pad = W.Page.padding
        let column = NSLayoutGuide()
        document.addLayoutGuide(column)
        let wide = column.widthAnchor.constraint(equalTo: document.widthAnchor, constant: -UILooks.pt(pad.left + pad.right))
        wide.priority = .defaultHigh
        NSLayoutConstraint.activate([
            document.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor), wide,
            column.widthAnchor.constraint(lessThanOrEqualToConstant: UILooks.pt(W.Page.maxWidth)),
            column.centerXAnchor.constraint(equalTo: document.centerXAnchor),
        ])
        var above = document.topAnchor
        for (index, piece) in pieces.enumerated() {
            piece.view.translatesAutoresizingMaskIntoConstraints = false
            document.addSubview(piece.view)
            // A page's words and folds are as wide as they are; its boxes, the column.
            let full = !(piece.view is NSButton)
            NSLayoutConstraint.activate([
                piece.view.topAnchor.constraint(equalTo: above, constant: index == 0 ? UILooks.pt(pad.top) : piece.above),
                piece.view.leadingAnchor.constraint(equalTo: column.leadingAnchor),
                full ? piece.view.trailingAnchor.constraint(equalTo: column.trailingAnchor)
                    : piece.view.trailingAnchor.constraint(lessThanOrEqualTo: column.trailingAnchor),
            ])
            above = piece.view.bottomAnchor
        }
        above.constraint(equalTo: document.bottomAnchor, constant: -UILooks.pt(pad.bottom)).isActive = true
        return scroll
    }

    /// The app's switch, the same as Customize's, in the theme's accent.
    static func toggle(_ on: Bool, _ changed: @escaping (Bool) -> Void) -> ThemeSwitch {
        let control = ThemeSwitch(on: on, accent: DesignTokens.Project.Toggle.on, off: DesignTokens.Project.Toggle.off, label: "")
        control.onChange = changed
        return control
    }

    static func popup<Value: Equatable>(_ options: [(title: String, value: Value)], selected: Value, _ changed: @escaping (Value) -> Void) -> NSPopUpButton {
        let control = SettingsPopup()
        show(options, in: control, selected: selected)
        control.target = ActionBox.keep(control) {
            if let value = control.selectedItem?.representedObject as? Value { changed(value) }
        }
        control.action = #selector(ActionBox.fire)
        FrameField.framed(control)
        return control
    }

    /// A popup whose list is long to make (every font of the Mac): only the chosen one until it opens.
    static func longPopup(_ now: (title: String, value: String), _ options: @escaping () -> [(title: String, value: String)],
                          _ changed: @escaping (String) -> Void) -> NSPopUpButton {
        let control = popup([now], selected: now.value, changed)
        (control as? SettingsPopup)?.fill = { [weak control] in
            guard let control else { return }
            var all = options()
            if !all.contains(where: { $0.value == now.value }) { all.insert(now, at: 0) }
            show(all, in: control, selected: now.value)
            FrameField.paint(control)
        }
        return control
    }

    private static func show<Value: Equatable>(_ options: [(title: String, value: Value)], in control: NSPopUpButton, selected: Value) {
        control.removeAllItems()
        for option in options {
            // Through the menu: addItem(withTitle:) drops an item of the same title.
            let item = NSMenuItem(title: option.title, action: nil, keyEquivalent: "")
            item.representedObject = option.value
            control.menu?.addItem(item)
        }
        control.selectItem(at: options.firstIndex { $0.value == selected } ?? 0)
    }

    /// A slider that reports when the drag ends, so the file is written once.
    /// `shown` turns the value into what the label prints (0.5 → 50 for a
    /// percentage); without it the label printed "0%" for 0.5.
    static func slider(_ value: Double, range: ClosedRange<Double>, format: String, shown: @escaping (Double) -> Double = { $0 },
                       _ changed: @escaping (Double) -> Void) -> NSView {
        let label = NSTextField(labelWithString: String(format: format, shown(value)))
        label.font = UILooks.monospacedDigits(DesignTokens.FontSize.caption)
        label.textColor = SettingsColors.secondaryText
        let slider = NSSlider(value: value, minValue: range.lowerBound, maxValue: range.upperBound, target: nil, action: nil)
        slider.isContinuous = true
        slider.widthAnchor.constraint(equalToConstant: UILooks.pt(DesignTokens.Project.Picture.zoomWidth)).isActive = true
        // Saved when the slider stops: on the mouse coming up, or a moment after the last move. Only
        // the mouse-up saved before, and the continuous slider's last action often comes with a drag
        // event, or a key: the window opacity did not change (the owner, 2026-11-27).
        var pending: DispatchWorkItem?
        slider.target = ActionBox.keep(slider) {
            label.stringValue = String(format: format, shown(slider.doubleValue))
            pending?.cancel()
            if NSApp.currentEvent?.type == .leftMouseUp { return changed(slider.doubleValue) }
            let save = DispatchWorkItem { changed(slider.doubleValue) }
            pending = save
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: save)
        }
        slider.action = #selector(ActionBox.fire)
        let stack = NSStackView(views: [slider, label])
        stack.spacing = UILooks.pt(DesignTokens.NewTask.Option.gap)
        return stack
    }

    /// The app's secondary button (components.button).
    static func button(_ title: String, _ pressed: @escaping () -> Void) -> NSButton {
        DesignButton.make(title, .secondary) { pressed() }
    }

    /// A text field in the frame's box, the width of the right panel's half.
    static func text(_ value: String, placeholder: String, _ changed: @escaping (String) -> Void) -> NSView {
        let field = NSTextField(string: value)
        field.placeholderString = placeholder
        field.target = ActionBox.keep(field) { changed(field.stringValue) }
        field.action = #selector(ActionBox.fire)
        let box = FrameField.field(field)
        box.widthAnchor.constraint(equalToConstant: UILooks.pt(DesignTokens.Inspector.width) * 3 / 4).isActive = true
        return box
    }
}

/// The rows of a search, by section and name, until it ends.
@MainActor
final class KeptRows {
    private var rows: [String: SettingsRowView] = [:]

    func row(_ item: SettingsItem, in section: String, first: Bool, last: Bool) -> SettingsRowView {
        let key = section + "/" + item.title
        guard let row = rows[key] else {
            let row = SettingsRowView(item, first: first, last: last)
            rows[key] = row
            return row
        }
        row.place(first: first, last: last)
        row.refresh()
        return row
    }

    func clear() { rows = [:] }
}

/// Lets a control call a closure: AppKit controls send actions to objects.
/// The box lives as long as its control (associated object).
final class ActionBox: NSObject {
    private let body: () -> Void
    @MainActor private static var key = 0

    private init(_ body: @escaping () -> Void) { self.body = body }

    @MainActor static func keep(_ owner: NSObject, _ body: @escaping () -> Void) -> ActionBox {
        let box = ActionBox(body)
        objc_setAssociatedObject(owner, &key, box, .OBJC_ASSOCIATION_RETAIN)
        return box
    }

    @objc func fire() { body() }
}

final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

/// A popup that fills its list when it is about to open (SettingsPage.longPopup).
final class SettingsPopup: NSPopUpButton {
    var fill: (() -> Void)?

    private func fillOnce() {
        fill?()
        fill = nil
    }

    override func mouseDown(with event: NSEvent) {
        fillOnce()
        super.mouseDown(with: event)
    }
    override func performClick(_ sender: Any?) {
        fillOnce()
        super.performClick(sender)
    }
    override func accessibilityPerformPress() -> Bool {
        fillOnce()
        return super.accessibilityPerformPress()
    }
}
