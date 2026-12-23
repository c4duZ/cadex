import AppKit
import Strings
import UILooks

/// The square where the picture is cut (docs/spec/projects.md): dragged, the image moves under it;
/// the wheel and the pinch zoom; an image file dropped on it is the new picture. Whole, it only shows.
@MainActor
final class PictureCropView: NSView {
    static let side: CGFloat = 200
    private(set) var image: CGImage?
    private(set) var crop = PictureCrop()
    /// The avatar's color, behind an image that lets it through.
    var ground: NSColor = DesignTokens.Rail.Tile.bg { didSet { layer?.backgroundColor = ground.cgColor } }
    /// The owner moved or zoomed the picture.
    var onCrop: (() -> Void)?
    var onDropImage: ((URL) -> Void)?
    /// What the square holds now; the sidebar's line and the previews show it too.
    private(set) var rendered: CGImage?
    private var dragging = false { didSet { needsDisplay = true } }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = UILooks.pt(DesignTokens.Radius.pane)
        layer?.masksToBounds = true
        layer?.borderWidth = DesignTokens.Stroke.hairline
        layer?.borderColor = DesignTokens.Color.lineControl.cgColor
        layer?.backgroundColor = ground.cgColor
        translatesAutoresizingMaskIntoConstraints = false
        widthAnchor.constraint(equalToConstant: UILooks.pt(Self.side)).isActive = true
        heightAnchor.constraint(equalToConstant: UILooks.pt(Self.side)).isActive = true
        registerForDraggedTypes([.fileURL])
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel(T("The picture's crop: drag to move, scroll to zoom", "O corte da imagem: arraste para mover, role para o zoom"))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("PictureCropView is created in code") }

    override var mouseDownCanMoveWindow: Bool { false }
    var movable: Bool { image != nil && !crop.whole }

    func show(_ image: CGImage?, crop: PictureCrop) {
        self.image = image
        self.crop = crop
        if let image { self.crop.clamp(width: image.width, height: image.height) }
        rendered = image.flatMap { self.crop.render($0, limit: 400) }
        window?.invalidateCursorRects(for: self)
        needsDisplay = true
    }

    /// Moves the image by points of the square, y down.
    func move(x: CGFloat, y: CGFloat) {
        guard movable, let image, bounds.width > 0 else { return }
        let pixels = crop.square(width: image.width, height: image.height).width / bounds.width
        var next = crop
        next.x -= x * pixels / Double(image.width)
        next.y -= y * pixels / Double(image.height)
        change(next)
    }

    func zoom(by factor: Double) {
        guard movable else { return }
        var next = crop
        next.zoom *= factor
        change(next)
    }

    private func change(_ next: PictureCrop) {
        let before = crop
        show(image, crop: next)
        if crop != before { onCrop?() }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let rendered, let context = NSGraphicsContext.current?.cgContext else { return }
        context.interpolationQuality = .high
        context.draw(rendered, in: bounds)
        guard dragging else { return }
        // Thirds, to place the drawing by.
        context.setFillColor(NSColor.white.withAlphaComponent(0.4).cgColor) // token-exempt: over the owner's image, in any theme
        for third in [bounds.width / 3, bounds.width * 2 / 3] {
            context.fill(CGRect(x: third.rounded(), y: 0, width: DesignTokens.Stroke.hairline, height: bounds.height))
            context.fill(CGRect(x: 0, y: third.rounded(), width: bounds.width, height: DesignTokens.Stroke.hairline))
        }
    }

    override func resetCursorRects() { if movable { addCursorRect(bounds, cursor: .openHand) } }
    override func mouseDown(with event: NSEvent) { dragging = movable }
    override func mouseDragged(with event: NSEvent) { move(x: event.deltaX, y: event.deltaY) }
    override func mouseUp(with event: NSEvent) { dragging = false }
    override func scrollWheel(with event: NSEvent) {
        zoom(by: exp(Double(event.scrollingDeltaY) * (event.hasPreciseScrollingDeltas ? 0.005 : 0.05)))
    }
    override func magnify(with event: NSEvent) { zoom(by: 1 + Double(event.magnification)) }

    private func file(_ info: NSDraggingInfo) -> URL? {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true, .urlReadingContentsConformToTypes: ["public.image"]]
        return info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: options)?.first as? URL
    }
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { file(sender) == nil ? [] : .copy }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let url = file(sender) else { return false }
        onDropImage?(url)
        return true
    }
}
