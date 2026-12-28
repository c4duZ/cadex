import AppKit
import Strings
import UILooks
import WebKit

/// An agent's page seen from the sidebar without opening it (docs/spec/preview.md, Escondida): one
/// picture, taken when the pointer stops on its line, and its address. Never the live page: drawn
/// only then, a page nobody looks at weighs nothing on the screen (the owner, 2026-12-28).
@MainActor
public final class AgentPagePeek: NSView {
    typealias K = DesignTokens.WorkSidebar.Page.Peek
    private let picture = NSImageView()

    public init(_ page: PreviewDocument) {
        super.init(frame: .zero)
        picture.imageScaling = .scaleProportionallyUpOrDown
        picture.wantsLayer = true
        picture.layer?.cornerRadius = UILooks.pt(K.radius)
        picture.layer?.masksToBounds = true
        picture.layer?.backgroundColor = DesignTokens.Color.bgInset.cgColor
        picture.setContentHuggingPriority(.init(1), for: .horizontal)
        for side in [NSLayoutConstraint.Orientation.horizontal, .vertical] { picture.setContentCompressionResistancePriority(.init(1), for: side) }
        let address = NSTextField(labelWithString: page.currentURL?.absoluteString ?? page.place)
        address.font = UILooks.font(K.fontSize)
        address.textColor = DesignTokens.Color.textSecondary
        address.lineBreakMode = .byTruncatingMiddle
        address.setContentCompressionResistancePriority(.init(1), for: .horizontal)
        for view in [picture, address] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        let gap = UILooks.pt(K.gap)
        NSLayoutConstraint.activate([
            picture.topAnchor.constraint(equalTo: topAnchor), picture.leadingAnchor.constraint(equalTo: leadingAnchor), picture.trailingAnchor.constraint(equalTo: trailingAnchor),
            picture.widthAnchor.constraint(equalToConstant: UILooks.pt(K.width)), picture.heightAnchor.constraint(equalToConstant: UILooks.pt(K.height)),
            address.topAnchor.constraint(equalTo: picture.bottomAnchor, constant: gap), address.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -gap),
            address.leadingAnchor.constraint(equalTo: leadingAnchor, constant: gap), address.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -gap),
        ])
        page.takePeek(width: UILooks.pt(K.width)) { [weak self] image in self?.picture.image = image }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("AgentPagePeek is created in code") }
}

extension PreviewDocument {
    /// The page as it is, small; it is in the backstage only for the picture.
    func takePeek(width: CGFloat, then done: @escaping @MainActor (NSImage?) -> Void) {
        let giveBack = PreviewBackstage.lend(view) { [weak self] in self.flatMap { page in page.deck?.home(of: page) } }
        view.layoutSubtreeIfNeeded()
        let small = WKSnapshotConfiguration()
        small.snapshotWidth = NSNumber(value: Double(width))
        web.takeSnapshot(with: small) { image, _ in
            MainActor.assumeIsolated {
                giveBack()
                done(image)
            }
        }
    }
}
