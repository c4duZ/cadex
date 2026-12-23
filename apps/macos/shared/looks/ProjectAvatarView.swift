import AppKit

/// What a project's avatar shows: its picture, its emoji or two letters over its color.
public struct ProjectFace: Equatable, Sendable {
    /// Red, green and blue from 0 to 1; nil: the avatar's own gray.
    public var tint: [Double]?
    public var image: String?
    public var emoji: String?
    public var letters: String

    public init(tint: [Double]? = nil, image: String? = nil, emoji: String? = nil, letters: String = "") {
        (self.tint, self.image, self.emoji, self.letters) = (tint, image, emoji, letters)
    }
}

/// A project's avatar, the same on the sidebar and on the board's cards; its size is whoever places
/// it's.
@MainActor
open class ProjectAvatarView: NSView {
    private let picture = SharpPictureView()
    private let mark = NSTextField(labelWithString: "")
    private var fill: NSColor?

    public init(radius: CGFloat, fontSize: CGFloat, weight: NSFont.Weight) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = UILooks.pt(radius)
        layer?.masksToBounds = true
        mark.font = UILooks.font(fontSize, weight: weight)
        mark.alignment = .center
        for view in [picture, mark] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            mark.centerXAnchor.constraint(equalTo: centerXAnchor), mark.centerYAnchor.constraint(equalTo: centerYAnchor),
            picture.topAnchor.constraint(equalTo: topAnchor), picture.bottomAnchor.constraint(equalTo: bottomAnchor),
            picture.leadingAnchor.constraint(equalTo: leadingAnchor), picture.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError("ProjectAvatarView is created in code") }

    /// `live`: a picture still in memory, being cut in the Edit project sheet.
    public func show(_ face: ProjectFace, live: CGImage? = nil) {
        // Without a color, line.control as the reference's: on bg.button it all but vanished and the
        // one project with a color looked bigger than the others (the owner, 2026-11-20).
        fill = face.tint.map { NSColor(srgbRed: $0[0], green: $0[1], blue: $0[2], alpha: 1) } // token-exempt: the project's own color, from the app
        paint()
        if picture.path != face.image { picture.path = face.image }
        if picture.picture !== live { picture.picture = live }
        picture.isHidden = face.image == nil && live == nil
        mark.isHidden = !picture.isHidden
        mark.stringValue = face.emoji.flatMap { $0.isEmpty ? nil : $0 } ?? face.letters
    }

    public func paint() {
        let colors = DesignTokens.avatar(fill)
        layer?.backgroundColor = colors.fill.cgColor
        mark.textColor = colors.ink
    }

    public var pictureShown: Bool { !picture.isHidden }
}
