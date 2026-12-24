import AppKit

/// The Cadex symbol (docs/cadex-symbol.svg: the two ribbons and the flame between them) as a template
/// image for the menu bar: full with the flame while keep-awake is on, faint and without it while off
/// (the owner, 2026-10-20; this drawing, 2026-12-24). The paths are the SVG's, arcs as curves.
@MainActor
enum CadexMark {
    /// The symbol's box in the SVG.
    private static let box = NSRect(x: 242, y: 270, width: 767, height: 697)

    /// How much of the color the off state keeps: templates keep alpha.
    static let offAlpha: CGFloat = 0.4
    /// The ribbons' folds, gray in the SVG: a template has one color, so they are the same one, fainter.
    static let foldAlpha: CGFloat = 0.6

    static func image(on: Bool, height: CGFloat = 16) -> NSImage {
        let scale = height / box.height
        let size = NSSize(width: ceil(box.width * scale) + 2, height: height + 2)
        let image = NSImage(size: size, flipped: true) { _ in
            var transform = AffineTransform(translationByX: 1 - box.minX * scale, byY: 1 - box.minY * scale)
            transform.scale(scale)
            let whole = on ? 1 : offAlpha
            for (paths, alpha) in [(folds, whole * foldAlpha), (front, whole), (on ? flame : [], whole)] {
                // The front lies over the folds: what is under it goes first, or both alphas would add up.
                for path in paths.map(path) {
                    path.transform(using: transform)
                    NSGraphicsContext.current?.compositingOperation = .copy
                    NSColor.black.withAlphaComponent(alpha).setFill()
                    path.fill()
                }
            }
            return true
        }
        // The menu bar paints templates in its own color, light or dark.
        image.isTemplate = true
        return image
    }

    private static let folds = [
        "M 380 599.5 L 556.6 735.5 C 571.3 746.8 580 764.4 580 783 L 580 930.7 C 580 943.2 572.9 954.7 561.7 960.2 C 550.5 965.8 537.1 964.5 527.1 957 L 290 777.6 L 256 735 L 256 700 Z",
        "M 688.5 307.1 C 688.5 294.5 695.8 282.9 707.2 277.4 C 718.6 271.9 732.1 273.4 742 281.3 L 960 453.6 L 995 500 L 995 522 L 884 610.9 L 711.4 479.8 C 697 468.8 688.5 451.7 688.5 433.6 Z",
    ]
    private static let front = [
        "M 242.5 534.6 C 242.5 506.7 256.2 480.6 279.2 464.7 L 553 275.9 C 563.3 268.8 576.6 268 587.6 273.8 C 598.6 279.6 605.5 291.1 605.5 303.5 L 605.5 425.5 C 605.5 443.3 597 460 582.5 470.3 "
            + "L 288.2 680.8 C 276.1 689.5 268.7 703.3 268.2 718.2 C 267.7 733 274.1 747.3 285.6 756.8 L 527 956.5 L 280.2 770.1 C 256.4 752.1 242.5 724.1 242.5 694.3 Z",
        "M 972.3 463 C 995.2 481 1008.5 508.5 1008.5 537.6 L 1008.5 703.8 C 1008.5 731.3 995.2 757 972.9 773 L 710.7 960.2 C 700.6 967.4 687.4 968.4 676.4 962.7 C 665.4 957.1 658.5 945.8 658.5 933.4 "
            + "L 658.5 783.2 C 658.5 765.4 667.2 748.7 681.7 738.4 L 960.9 540.1 C 971.5 532.6 978 520.6 978.5 507.6 C 979 494.6 973.4 482.2 963.4 473.9 L 742 281.4 Z",
    ]
    private static let flame = [
        "M 628 705.5 C 670.5 705.5 704.9 679.9 704.9 635 C 704.9 615.8 698.5 583.8 672.8 558.2 C 676 577.4 656.8 583.8 656.8 583.8 C 666.4 551.8 640.8 506.9 602.4 500.5 "
            + "C 606.9 526.1 608.8 551.8 576.8 577.4 C 560.7 590.2 551.1 612.3 551.1 635 C 551.1 679.9 585.5 705.5 628 705.5 Z",
    ]

    /// M, L, C and Z with absolute numbers: all the strings above use.
    private static func path(_ words: String) -> NSBezierPath {
        let path = NSBezierPath()
        var numbers: [CGFloat] = [], command = ""
        func point(_ index: Int) -> NSPoint { NSPoint(x: numbers[index], y: numbers[index + 1]) }
        func draw() {
            switch command {
            case "M": path.move(to: point(0))
            case "L": path.line(to: point(0))
            case "C": path.curve(to: point(4), controlPoint1: point(0), controlPoint2: point(2))
            case "Z": path.close()
            default: break
            }
            numbers = []
        }
        for word in words.split(separator: " ") {
            if let number = Double(word) { numbers.append(number) } else { draw(); command = String(word) }
        }
        draw()
        return path
    }
}
