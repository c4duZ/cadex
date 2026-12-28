import Foundation
import Icons
import StateGlyph
import UILooks

/// The sidebar's model (docs/adr/0039-sidebar-with-work-and-files.md; plan 38): the app gathers it,
/// the sidebar only draws it and says what was picked.
public struct WorkProject: Equatable, Sendable {
    /// The project's folder.
    public var id: String
    public var name: String
    /// The project's color (red, green, blue from 0 to 1) under its initials; nil: the avatar's own.
    public var tint: [Double]?
    /// The project's picture (a file) or emoji in place of the initials.
    public var image: String?
    public var emoji: String?
    /// The most urgent state of its terminals; nil or idle: none.
    public var state: GlyphState?
    /// Its terminals open; 0: its line steps back.
    public var terminals: Int
    /// Its agents waiting on the owner (permission, question): the amber knot when it is folded.
    public var waiting: Int
    /// Unfolded, its terminals show under it.
    public var expanded: Bool
    public var places: [WorkPlace]
    public var pinned: Bool
    /// The states of its terminals when it lists none of them (the home folder's "No project").
    public var knots: [GlyphState?]

    public init(id: String, name: String, tint: [Double]? = nil, image: String? = nil, emoji: String? = nil,
                state: GlyphState? = nil, terminals: Int = 0, waiting: Int = 0, expanded: Bool = false,
                places: [WorkPlace] = [], pinned: Bool = true, knots: [GlyphState?] = []) {
        self.id = id
        self.name = name
        self.tint = tint
        self.image = image
        self.emoji = emoji
        self.state = state
        self.terminals = terminals
        self.waiting = waiting
        self.expanded = expanded
        self.places = places
        self.pinned = pinned
        self.knots = knots
    }

    /// Two letters for the avatar: the first two words' initials ("bhband-site": BS), else the
    /// name's first two letters ("cadex": CA), upper case; "•" with none.
    public var initials: String {
        let words = name.split { !$0.isLetter && !$0.isNumber }
        if words.count >= 2, let a = words[0].first, let b = words[1].first { return (String(a) + String(b)).uppercased() }
        let letters = name.filter { $0.isLetter || $0.isNumber }
        return letters.isEmpty ? "•" : String(letters.prefix(2)).uppercased()
    }

    /// Its avatar, here and on the board's cards.
    public var face: ProjectFace { ProjectFace(tint: tint, image: image, emoji: emoji, letters: initials) }

    /// Folded: one knot per terminal. A request with no terminal of its own known still shows, amber.
    var beads: [GlyphState?] {
        let states = places.isEmpty ? knots : places.filter { $0.icon == nil }.map(\.state)
        return waiting > 0 && !states.contains(.needs) ? states + [.needs] : states
    }

    /// The same avatar.
    func looksLike(_ other: WorkProject?) -> Bool {
        name == other?.name && tint == other?.tint && image == other?.image && emoji == other?.emoji
    }
}

/// A place of a project: its main folder or one of its tasks (worktrees). Picked, its terminals go
/// to the top bar.
public struct WorkPlace: Equatable, Sendable {
    /// The folder (the project's for main, the worktree's for a task).
    public var id: String
    public var name: String
    public var isMain: Bool
    public var state: GlyphState?
    public var terminals: Int
    /// The line under the name: what the agent does or asks, or since when it is done; empty: one line.
    public var says: String
    /// It finished and nobody looked yet: the name in bold.
    public var unseen: Bool
    /// A line that heads the ones under it (a bot, plan 45): its icon in the knot's place, quieter,
    /// with a note at the right ("2 of 4").
    public var icon: Icon?
    public var note: String
    /// More for the tip and VoiceOver.
    public var tip: String
    /// It can leave the list before its time: what the button under the pointer says; empty: it cannot.
    public var clear: String
    /// The pages its agent has open, one line each under it.
    public var pages: [WorkPage]

    public init(id: String, name: String, isMain: Bool = false, state: GlyphState? = nil, terminals: Int = 0, says: String = "",
                unseen: Bool = false, icon: Icon? = nil, note: String = "", tip: String = "", clear: String = "", pages: [WorkPage] = []) {
        self.pages = pages
        self.clear = clear
        self.icon = icon
        self.note = note
        self.tip = tip
        self.id = id
        self.name = name
        self.isMain = isMain
        self.state = state
        self.terminals = terminals
        self.says = says
        self.unseen = unseen
    }
}

/// A web page of a terminal's agent (docs/adr/0054-agent-page-hidden.md).
public struct WorkPage: Equatable, Sendable {
    public var id: String
    /// What the agent calls it, or empty; then the address says it.
    public var name: String
    public var address: String
    /// The agent works on it now.
    public var acting: Bool
    /// In front of you: the line is lit and its click hides the page.
    public var shown: Bool

    public init(id: String, name: String = "", address: String, acting: Bool = false, shown: Bool = false) {
        self.id = id
        self.name = name
        self.address = address
        self.acting = acting
        self.shown = shown
    }
}

/// The sidebar's two views (ADR 0039): Work first, Files second.
public enum WorkSidebarMode: String, Sendable {
    case work
    case files
    /// The Memória page's sections (plan 40 C): the app gives them by `setMemory`.
    case memory
}
