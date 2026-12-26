import AppKit
import Checks
@testable import Tabs

// ⌘D's mosaic, ⌥⌘ + arrow's swap and layout.json (docs/spec/tabs.md, "Mosaico"; the tiling spec,
// 2026-12-06).

@MainActor
let mosaicChecks: [(name: String, body: Checks.Body)] = [
    ("the mosaic: one fills, two half and half, three and four a main and a column, five on two columns", {
        expect(PaneTree.mosaic([1]) == .leaf(1))
        expect(PaneTree.mosaic([1, 2]) == .split(.horizontal, .leaf(1), .leaf(2), ratio: 0.5))
        expect(PaneTree.mosaic([1, 2, 3]) == .split(.horizontal, .leaf(1), .split(.vertical, .leaf(2), .leaf(3), ratio: 0.5), ratio: 0.55))
        let four = PaneTree.mosaic([1, 2, 3, 4])
        let rect = CGRect(x: 0, y: 0, width: 1000, height: 900)
        let heights = [2, 3, 4].compactMap { four.frames(in: rect)[$0]?.height }
        expect(heights == [300, 300, 300], "the column's panes the same height: \(heights)")
        let five = PaneTree.mosaic([1, 2, 3, 4, 5])
        expect(five.frames(in: rect)[1]?.width == 400, "the main 40 %")
        expect(five.shape == .split(.horizontal, .leaf(1), .split(.horizontal, .split(.vertical, .leaf(2), .leaf(3), ratio: 0.5),
                                                                   .split(.vertical, .leaf(4), .leaf(5), ratio: 0.5), ratio: 0.5), ratio: 0.5))
        let seven = PaneTree.mosaic(Array(1...7))
        expect(seven.leaves == Array(1...7))
        let columns = Set(seven.frames(in: rect).filter { $0.key != 1 }.map { $0.value.minX })
        expect(columns.count == 2, "the stack in two columns: \(columns)")
    }),
    ("the look's shares move the mosaic", {
        var look = PaneLook()
        look.mainShare = 0.6
        look.twoColumnsFrom = 3
        expect(PaneTree.mosaic([1, 2, 3], look: look).shape.leaves == [1, 2, 3])
        if case .split(_, _, let stack, let ratio) = PaneTree.mosaic([1, 2, 3], look: look) {
            expect(ratio == look.mainShareWide, "from three on two columns")
            if case .split(.horizontal, _, _, _) = stack {} else { expect(false, "the stack in two columns") }
        }
    }),
    ("⌥⌘ + arrow swaps with the neighbor and keeps the ratios; nil at the edge", {
        let tree = PaneTree.mosaic([1, 2, 3])
        let rect = CGRect(x: 0, y: 0, width: 1000, height: 600)
        let moved = tree.moving(2, .left, in: rect)
        expect(moved == .split(.horizontal, .leaf(2), .split(.vertical, .leaf(1), .leaf(3), ratio: 0.5), ratio: 0.55), "\(String(describing: moved))")
        expect(tree.moving(1, .right, in: rect)?.leaves.first != 1, "the main one goes right")
        expect(tree.moving(1, .left, in: rect) == nil)
        expect(tree.moving(3, .up, in: rect) == .split(.horizontal, .leaf(1), .split(.vertical, .leaf(3), .leaf(2), ratio: 0.5), ratio: 0.55))
    }),
    ("layout.json: a missing key keeps the default, one out of range is left out, colors with or without #", {
        let (look, problems) = PaneLook.parse(["gap": 14, "restAlpha": 3, "focusColor": "#3de0cc", "twoColumnsFrom": 6, "_leia": "x"])
        expect(look.gap == 14 && look.twoColumnsFrom == 6)
        expect(look.restAlpha == PaneLook().restAlpha, "3 is out of 0.2–1")
        expect(look.mainShare == 0.55, "a missing key keeps the default")
        expect(problems.count == 1, "\(problems)")
        expect(look.focusColor?.usingColorSpace(.sRGB)?.greenComponent ?? 0 > 0.8)
        expect(PaneLook.color("3de0cc") != nil && PaneLook.color("#3de0c") == nil)
        expect(PaneLook.parse(["focusColor": ""]).problems.isEmpty, "empty: the theme's")
        expect(PaneLook.parse(["gapsShowDesktop": "sim"]).problems.count == 1)
        let read = (try? JSONSerialization.jsonObject(with: Data(#"{"gap": 0, "focusLine": 1, "restAlpha": true}"#.utf8))) as? [String: Any]
        let file = PaneLook.parse(read ?? [:])
        expect(file.look.gap == 0 && file.look.focusLine == 1, "a whole 0 or 1 from the file is a number (2026-12-26)")
        expect(file.problems.count == 1, "true is not one: \(file.problems)")
    }),
]
