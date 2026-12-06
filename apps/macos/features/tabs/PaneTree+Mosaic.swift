import CoreGraphics

/// ⌘D's layout (docs/spec/tabs.md, "Mosaico"): main and stack, as a tiling window manager
/// (Hyprland, yabai) lays out windows. One pane fills the tab; two go half and half; three or four
/// put the first on the left (`mainShare`) and the others in a column; from `twoColumnsFrom` on, the
/// main one takes `mainShareWide` and the stack splits in two columns. Splitting the focused pane
/// again and again (a spiral) ended in a corner too small to use, so ⌘D lays out the whole tab
/// from the panes' order (the tiling spec, 2026-12-06).
extension PaneTree {
    static func mosaic(_ panes: [Int], look: PaneLook = PaneLook()) -> PaneTree {
        guard let main = panes.first else { return .leaf(0) }
        let rest = Array(panes.dropFirst())
        if rest.isEmpty { return .leaf(main) }
        if rest.count == 1 { return .split(.horizontal, .leaf(main), .leaf(rest[0]), ratio: 0.5) }
        if panes.count < look.twoColumnsFrom {
            return .split(.horizontal, .leaf(main), column(rest), ratio: look.mainShare)
        }
        let half = (rest.count + 1) / 2
        let stack = PaneTree.split(.horizontal, column(Array(rest.prefix(half))), column(Array(rest.dropFirst(half))), ratio: 0.5)
        return .split(.horizontal, .leaf(main), stack, ratio: look.mainShareWide)
    }

    /// Panes one above the other, all the same height: 1/n at each level of the chain.
    static func column(_ panes: [Int]) -> PaneTree {
        guard panes.count > 1 else { return .leaf(panes[0]) }
        return .split(.vertical, .leaf(panes[0]), column(Array(panes.dropFirst())), ratio: 1 / CGFloat(panes.count))
    }

    /// ⌥⌘ + arrow: `id` swapped with its neighbor on that side; nil at the edge.
    func moving(_ id: Int, _ direction: Direction, in rect: CGRect) -> PaneTree? {
        neighbor(of: id, direction, in: rect).map { swapping(id, $0) }
    }
}
