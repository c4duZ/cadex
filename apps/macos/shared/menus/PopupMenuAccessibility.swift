import AppKit
import Strings

/// The menu's rows for VoiceOver: the list draws them by hand, so without these it had nothing to
/// read, nor a way to say which one is chosen (2026-12-23).
final class PopupMenuElement: NSAccessibilityElement {
    private weak var list: PopupMenuList?
    private let index: Int

    init(_ entry: MenuEntry, index: Int, in list: PopupMenuList) {
        self.list = list
        self.index = index
        super.init()
        setAccessibilityParent(list)
        setAccessibilityRole(entry.isCaption ? .staticText : .menuItem)
        // In the label, not as a value: a menu item's value is not always read.
        setAccessibilityLabel(entry.isChosen ? entry.title + ", " + T("selected", "escolhido") : entry.title)
        if entry.isCaption { setAccessibilityValue(entry.title) }
        setAccessibilityEnabled(entry.isEnabled)
    }

    /// Read when asked: the list only knows its place on the screen once open.
    override func accessibilityFrame() -> NSRect {
        let list = list // AppKit asks on the main thread
        let index = index
        return MainActor.assumeIsolated { list?.screenFrame(of: index) ?? .zero }
    }

    override func accessibilityPerformPress() -> Bool {
        let list = list
        let index = index
        return MainActor.assumeIsolated { list?.choose(index) ?? false }
    }
}

extension PopupMenuList {
    func describeRows(_ entries: [MenuEntry]) {
        setAccessibilityElement(true)
        setAccessibilityRole(.menu)
        setAccessibilityChildren(entries.enumerated().filter { !$0.element.isSeparator }
            .map { PopupMenuElement($0.element, index: $0.offset, in: self) })
    }
}
