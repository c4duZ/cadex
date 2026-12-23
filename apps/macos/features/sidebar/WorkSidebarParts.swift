import AppKit
import Icons
import Strings
import UILooks

/// The "Trabalho | Arquivos" switch (components.workSidebar.switch): two words over the whole width,
/// on a track, the lit one on a stronger veil.
@MainActor
final class WorkSwitch: NSView {
    typealias S = DesignTokens.WorkSidebar.Switch
    var onPick: ((WorkSidebarMode) -> Void)?
    private var options: [(WorkSidebarMode, NSTextField, NSView)] = []

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = UILooks.pt(S.radius)
        let stack = NSStackView()
        stack.distribution = .fillEqually
        stack.spacing = UILooks.pt(S.gap)
        for (mode, title) in [(WorkSidebarMode.work, T("Work", "Trabalho")), (.files, T("Files", "Arquivos"))] {
            // The word centered in its own box: a label as tall as the box drew at its top.
            let label = NSTextField(labelWithString: title)
            label.alignment = .center
            let box = NSView()
            box.wantsLayer = true
            box.layer?.cornerRadius = UILooks.pt(S.Option.radius)
            label.translatesAutoresizingMaskIntoConstraints = false
            box.addSubview(label)
            NSLayoutConstraint.activate([
                box.heightAnchor.constraint(equalToConstant: UILooks.rowHeight(S.Option.height)),
                label.centerYAnchor.constraint(equalTo: box.centerYAnchor),
                label.leadingAnchor.constraint(equalTo: box.leadingAnchor),
                label.trailingAnchor.constraint(equalTo: box.trailingAnchor),
            ])
            options.append((mode, label, box))
            stack.addArrangedSubview(box)
        }
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        let pad = UILooks.pt(S.padding)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: pad),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -pad),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: pad),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -pad),
        ])
        setAccessibilityRole(.radioGroup)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("WorkSwitch is created in code") }

    private(set) var chosen: WorkSidebarMode = .work

    func select(_ mode: WorkSidebarMode) {
        chosen = mode
        layer?.backgroundColor = WorkLook.veil(WorkLook.V.track).cgColor
        for (each, label, box) in options {
            let on = each == mode
            label.font = UILooks.font(S.Option.fontSize, weight: on ? S.On.weight : S.Option.weight)
            label.textColor = on ? S.On.color : WorkLook.soft
            box.layer?.backgroundColor = on ? WorkLook.veil(WorkLook.V.press).cgColor : nil
        }
    }

    var lit: WorkSidebarMode? { options.first { $0.2.layer?.backgroundColor != nil }?.0 }
    /// For tests: each option's word and whether it is drawn as the chosen one (bold, primary).
    var words: [(WorkSidebarMode, Bool)] { options.map { ($0.0, $0.1.textColor == S.On.color) } }

    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { !isHidden && frame.contains(point) ? self : nil }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard bounds.contains(point) else { return }
        onPick?(point.x < bounds.midX ? .work : .files)
    }
}

/// The edge marker (components.workSidebar.edge): an amber bar as wide as the list saying who waits
/// out of sight; the click scrolls to it.
@MainActor
final class WorkEdge: NSView {
    typealias E = DesignTokens.WorkSidebar.Edge
    var onPress: (() -> Void)?
    private let label = NSTextField(labelWithString: "")

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = E.bg.cgColor
        layer?.borderColor = E.border.cgColor
        layer?.borderWidth = DesignTokens.Stroke.hairline
        layer?.cornerRadius = UILooks.pt(E.radius)
        label.font = UILooks.font(E.fontSize, weight: E.weight)
        label.textColor = E.color
        label.alignment = .center
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: UILooks.rowHeight(E.height)),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: UILooks.pt(E.gap)),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -UILooks.pt(E.gap)),
        ])
        setAccessibilityRole(.button)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("WorkEdge is created in code") }

    func say(_ text: String) {
        label.stringValue = text
        setAccessibilityLabel(text)
    }

    var said: String { label.stringValue }

    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { !isHidden && frame.contains(point) ? self : nil }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        guard bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        onPress?()
    }
}

/// Files' head (components.workSidebar.files.head): the place's name and, under it, what it is.
@MainActor
final class WorkFilesHead: NSView {
    typealias H = DesignTokens.WorkSidebar.Files.Head
    private let title = NSTextField(labelWithString: "")
    private let detail = NSTextField(labelWithString: "")

    init() {
        super.init(frame: .zero)
        title.font = UILooks.font(H.fontSize, weight: H.weight)
        title.textColor = DesignTokens.Color.textPrimary
        detail.font = UILooks.font(H.Detail.fontSize)
        detail.textColor = H.Detail.color
        for label in [title, detail] {
            label.lineBreakMode = .byTruncatingMiddle
            label.translatesAutoresizingMaskIntoConstraints = false
            addSubview(label)
        }
        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: topAnchor),
            title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: UILooks.pt(H.padding.left)),
            title.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -UILooks.pt(H.padding.right)),
            detail.topAnchor.constraint(equalTo: title.bottomAnchor),
            detail.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            detail.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -UILooks.pt(H.padding.right)),
            detail.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -UILooks.pt(H.padding.bottom)),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("WorkFilesHead is created in code") }

    /// The Files page's buttons at the right of the name (the owner, 2026-11-20: not a row of their own).
    func hold(_ accessory: NSView) {
        accessory.translatesAutoresizingMaskIntoConstraints = false
        accessory.setContentHuggingPriority(.required, for: .horizontal)
        accessory.setContentCompressionResistancePriority(.required, for: .horizontal)
        addSubview(accessory)
        let gap = UILooks.pt(H.padding.right)
        NSLayoutConstraint.activate([
            accessory.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -gap),
            accessory.centerYAnchor.constraint(equalTo: title.bottomAnchor),
            title.trailingAnchor.constraint(lessThanOrEqualTo: accessory.leadingAnchor, constant: -gap),
            detail.trailingAnchor.constraint(lessThanOrEqualTo: accessory.leadingAnchor, constant: -gap),
        ])
    }

    func say(_ name: String, _ what: String) {
        title.stringValue = name
        detail.stringValue = what
        toolTip = name + " · " + what
    }

    var said: String { title.stringValue + " · " + detail.stringValue }
}

/// "N changes · see" (components.workSidebar.changes): Changes, discreet, at the end of the tree.
@MainActor
final class WorkChangesLine: NSView {
    typealias C = DesignTokens.WorkSidebar.Changes
    var onPress: (() -> Void)?
    private let words = NSTextField(labelWithString: "")

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.borderColor = C.border.cgColor
        layer?.borderWidth = DesignTokens.Stroke.hairline
        layer?.cornerRadius = UILooks.pt(C.radius)
        words.font = UILooks.font(C.fontSize)
        words.textColor = C.color
        let see = NSTextField(labelWithString: T("see", "ver"))
        see.font = UILooks.font(C.fontSize, weight: C.Link.weight)
        see.textColor = C.Link.color
        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        let stack = NSStackView(views: [words, spacer, see])
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: UILooks.rowHeight(C.height)),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: UILooks.pt(C.padding.left)),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -UILooks.pt(C.padding.right)),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        setAccessibilityRole(.button)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("WorkChangesLine is created in code") }

    func say(_ count: Int) {
        words.stringValue = count == 1 ? T("1 change", "1 mudança") : T("\(count) changes", "\(count) mudanças")
        setAccessibilityLabel(words.stringValue)
    }

    var said: String { words.stringValue }

    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { !isHidden && frame.contains(point) ? self : nil }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        guard bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        onPress?()
    }
}
