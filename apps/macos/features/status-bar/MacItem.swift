import AppKit
import Icons
import Menus
import Strings
import UILooks

/// The This Mac item, "RAM 12.2 GB · CPU 18%" (docs/spec/status-bar.md): one item where RAM, CPU and
/// Cadex's memory were three (the owner, 2026-12-25). It reads the stats only while it can be seen;
/// the pointer over it opens MacCard. Amber only when the system says memory is under pressure:
/// macOS fills the memory on purpose, so a high number alone means nothing.
@MainActor
public enum MacItem {
    public static func make(_ card: MacCard) -> StatusItem {
        let label = StatusLabel(icon: .laptop, tip: T("This Mac", "Este Mac"))
        var last: SystemStats.Reading?
        var hover: HoverCard?
        // Watched while the item shows, and while its card is open from the "…" of a narrow bar.
        var token: UUID?
        var seen = false, open = false
        let follow = { [weak label] in
            guard seen || open else {
                if let id = token { SystemStats.shared.stop(id) }
                token = nil
                return
            }
            guard token == nil else { return }
            token = SystemStats.shared.watch { reading in
                last = reading
                label?.text = text(reading)
                label?.tint = reading.isTight ? { DesignTokens.Color.accentAmberText } : nil
                card.tick()
                hover?.refresh()
            }
        }
        hover = HoverCard(over: label) { card.build(last) { hover?.close() } }
        hover?.onOpenChange = {
            open = $0
            card.opened($0)
            follow()
            hover?.refresh()
        }
        card.onChange = { hover?.refresh() }
        label.onClick = { hover?.click() }
        let item = StatusItem(id: "mac", title: T("This Mac", "Este Mac"),
                              subtitle: T("Memory and processor in use, and by whom, every 2 s", "Memória e processador em uso, e por quem, a cada 2 s"),
                              icon: .laptop, side: .right, view: label)
        item.onVisible = {
            seen = $0
            follow()
        }
        return item
    }

    static func text(_ r: SystemStats.Reading) -> String {
        "RAM " + SystemStats.sizeText(r.ramUsed) + (r.cpu.map { String(format: " · CPU %.0f%%", $0) } ?? "")
    }
}
