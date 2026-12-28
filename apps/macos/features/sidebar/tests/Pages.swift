import AppKit
import Checks
@testable import Sidebar
@testable import UILooks

// An agent's web pages under its terminal (docs/design/sidebar/8-paginas-do-agente.html).

private func chat(_ pages: [WorkPage]) -> [WorkProject] {
    open([WorkPlace(id: "a", name: "Checkout", state: .working, says: "Checking the phone", pages: pages), WorkPlace(id: "b", name: "zsh")])
}
private let phone = WorkPage(id: "a|phone", name: "phone", address: ":3000/checkout")
private let desk = WorkPage(id: "a|", address: "localhost:3000/checkout")

@MainActor
private func pageRows(_ view: WorkSidebarView) -> [WorkPageRow] { view.rows.compactMap { $0 as? WorkPageRow } }

@MainActor
let pageChecks: [(name: String, body: Checks.Body)] = [
    ("an agent's pages are lines under its terminal, before the next one; none, the list is as before", {
        let view = sidebar(chat([phone, desk]))
        expect(view.lineTitles.dropFirst().prefix(4) == ["Checkout", "phone", "localhost:3000/checkout", "zsh"], "\(view.lineTitles)")
        expect(pageRows(view).allSatisfy { $0.frame.height == 28 }, "\(pageRows(view).map(\.frame.height))")
        view.show(chat([]), place: nil)
        expect(pageRows(view).isEmpty && view.lineTitles.contains("zsh"))
    }),
    ("the click and the \u{2715} say which page; a change writes in the same line", {
        let view = sidebar(chat([phone, desk]))
        var picked: [String] = [], closed: [String] = []
        view.onPickPage = { picked.append($0) }
        view.onClosePage = { closed.append($0) }
        let rows = pageRows(view)
        view.press("phone")
        rows[1].onClose?()
        expect(picked == ["a|phone"] && closed == ["a|"], "\(picked) \(closed)")
        var lit = phone
        (lit.shown, lit.acting) = (true, true)
        view.show(chat([lit, desk]), place: nil)
        expect(pageRows(view).first === rows[0] && rows[0].page.shown && rows[0].accessibilityLabel()?.isEmpty == false)
    }),
    ("the last terminal's thread goes down to its last page, and stops there", {
        let view = sidebar(open([WorkPlace(id: "a", name: "Checkout", state: .working, pages: [phone, desk])]))
        let threads = pageRows(view).map { row in row.subviews.first { $0.frame.width <= 1 }?.isHidden }
        expect(threads == [false, true], "\(threads)")
    }),
    ("a long name or address stays in its line, at any width", {
        for width in [240, 400] as [CGFloat] {
            let long = String(repeating: "very/long/", count: 20)
            let view = sidebar(chat([WorkPage(id: "a|x", name: String(long.prefix(24)), address: ":3000/" + long), WorkPage(id: "a|", address: long)]), width: width)
            for row in pageRows(view) {
                expect(row.frame.height == 28 && row.frame.width <= width, "\(row.frame)")
                for label in row.descendants.compactMap({ $0 as? NSTextField }) where !label.isHidden {
                    expect(label.convert(label.bounds, to: row).maxX <= row.bounds.maxX, "\(width): \(label.stringValue.prefix(12)) out of its line")
                }
            }
        }
    }),
]
