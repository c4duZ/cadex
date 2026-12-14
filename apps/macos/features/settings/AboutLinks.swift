import AppKit
import CommandPalette
import Icons
import Strings
import UILooks

/// The About page's links (the owner, 2026-12-14): each one a command, so ⌘K finds them too
/// (ADR 0005), opened in the system's browser.
@MainActor
enum AboutLinks {
    static let repository = "https://github.com/c4duZ/cadex"

    struct Link {
        let id: String
        let title: String
        let detail: String
        let keywords: [String]
        let url: () -> String
    }

    static var all: [Link] {
        [Link(id: "app.open-release-notes", title: T("What's New in This Version", "Novidades desta versão"),
              detail: T("The release's page on GitHub", "A página da versão no GitHub"),
              keywords: ["release", "notes", "notas", "changelog", "novidades", "version", "versão"],
              url: { "\(repository)/releases/tag/v\(version)" }),
         Link(id: "app.report-issue", title: T("Report a Problem", "Reportar um problema"),
              detail: T("A new issue on GitHub", "Uma issue nova no GitHub"),
              keywords: ["bug", "issue", "problem", "problema", "erro", "report", "reportar"],
              url: { "\(repository)/issues/new" }),
         Link(id: "app.open-repository", title: T("Code on GitHub", "Código no GitHub"),
              detail: "github.com/c4duZ/cadex",
              keywords: ["github", "source", "código", "repository", "repositório"],
              url: { repository }),
         Link(id: "app.open-license", title: T("MIT License", "Licença MIT"),
              detail: T("What you may do with the code", "O que você pode fazer com o código"),
              keywords: ["license", "licença", "mit"],
              url: { "\(repository)/blob/main/LICENSE" }),
         Link(id: "app.open-notice", title: T("Third-Party Components", "Componentes de terceiros"),
              detail: T("libghostty-vt, Phosphor, the themes' palettes and the rest, with their licenses",
                        "libghostty-vt, Phosphor, as paletas dos temas e o resto, com as licenças"),
              keywords: ["notice", "credits", "créditos", "licenses", "licenças", "third party", "terceiros"],
              url: { "\(repository)/blob/main/NOTICE" })]
    }

    /// The installed version ("3.2.0"); "development" outside the .app.
    static var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? T("development", "desenvolvimento")
    }

    static var commands: [Command] {
        all.map { link in
            Command(id: link.id, title: link.title, keywords: link.keywords, category: .app,
                    action: .run { if let url = URL(string: link.url()) { NSWorkspace.shared.open(url) } })
        }
    }

    /// A link's row: its title and what it opens, the arrow at the right; the whole box clicks.
    static func row(_ link: Link, run: @escaping (String) -> Void) -> NSView {
        let arrow = NSImageView(image: Icon.arrowSquareOut.image(size: UILooks.pt(DesignTokens.FontSize.body)))
        arrow.contentTintColor = SettingsColors.secondaryText
        let box = SettingsPage.row(link.title, link.detail, control: arrow)
        let press = LinkPress { run(link.id) }
        press.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(press)
        NSLayoutConstraint.activate([press.topAnchor.constraint(equalTo: box.topAnchor), press.bottomAnchor.constraint(equalTo: box.bottomAnchor),
                                     press.leadingAnchor.constraint(equalTo: box.leadingAnchor), press.trailingAnchor.constraint(equalTo: box.trailingAnchor)])
        press.setAccessibilityLabel(link.title)
        return box
    }
}

/// Over a link's box: the pointing hand, and the click anywhere on it.
private final class LinkPress: NSView {
    private let pressed: () -> Void

    init(_ pressed: @escaping () -> Void) {
        self.pressed = pressed
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.link)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("LinkPress is created in code") }

    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { pressed() }
    }
    override func accessibilityPerformPress() -> Bool {
        pressed()
        return true
    }
}
