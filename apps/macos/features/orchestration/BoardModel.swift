import Foundation
import StateGlyph
import Strings
import UILooks

/// What an agent asks its owner, as its card says it and answers it (docs/adr/0023-answer-agent-permissions.md,
/// docs/adr/0036-owner-words-reach-the-agent.md). An answer carries the request it was read from: another one in
/// the same terminal is another BoardAsk, and never takes it.
public struct BoardAsk: Equatable, Sendable {
    public enum Kind: Sendable { case permission, question }
    public var id: String
    public var kind: Kind
    /// "Wants to run", "Wants to use Edit"; empty for a question.
    public var lead: String
    /// The command or the question, as the agent gave it: every line, every character.
    public var body: String
    public var options: [String]
    /// The agent's own report, to check it still asks this.
    public var message: String
    /// A permission whose hook waits for the click.
    public var canAnswer: Bool

    public init(id: String, kind: Kind, lead: String = "", body: String, options: [String] = [], message: String = "", canAnswer: Bool = false) {
        (self.id, self.kind, self.lead, self.body) = (id, kind, lead, body)
        (self.options, self.message, self.canAnswer) = (options, message, canAnswer)
    }
}

public enum BoardReply: Equatable, Sendable { case allow, deny, option(Int) }

/// The board (docs/spec/orchestration.md, "O quadro"): every agent and task of the window's projects
/// in four columns by state. The app gathers the cards; this sorts and filters them.
public struct BoardCard: Equatable, Sendable {
    public var id: String
    public var state: GlyphState
    public var name: String
    /// "now", "4m", and the moment it is counted from (the order of Needs you and of Done).
    public var age: String
    public var since: Date?
    /// The agent's own words: what it does, or what it said when it finished. Empty: it said none, and
    /// the card says its state, never a made-up sentence.
    public var text: String
    public var ask: BoardAsk?
    /// It finished and nobody looked.
    public var unseen: Bool
    public var face: ProjectFace
    public var project: String
    public var agent: String
    /// How full the context is, 0 to 100; nil: the agent does not say.
    public var context: Int?
    /// Files edited this turn; 0: none known.
    public var files: Int
    public var added: Int?
    public var removed: Int?
    /// What the foot says without any number: the model, a shell's folder.
    public var plain: String
    /// "Race: kite #1", "Run: release-2.4", "Automation: nightly-check"; nil alone.
    public var group: String?
    /// The filter it belongs to: "Race: kite", "Run: release-2.4", "Automations".
    public var filter: String?

    public init(id: String, state: GlyphState, name: String, age: String = "", since: Date? = nil, text: String = "", ask: BoardAsk? = nil,
                unseen: Bool = false, face: ProjectFace = ProjectFace(), project: String, agent: String = "", context: Int? = nil, files: Int = 0,
                added: Int? = nil, removed: Int? = nil, plain: String = "", group: String? = nil, filter: String? = nil) {
        (self.id, self.state, self.name, self.age, self.since) = (id, state, name, age, since)
        (self.text, self.ask, self.unseen, self.face) = (text, ask, unseen, face)
        (self.project, self.agent, self.context, self.files) = (project, agent, context, files)
        (self.added, self.removed, self.plain, self.group, self.filter) = (added, removed, plain, group, filter)
    }
}

public enum BoardColumns {
    public enum Column: CaseIterable, Sendable {
        case needsYou, working, inReview, done

        public var title: String {
            switch self {
            case .needsYou: T("Needs you", "Precisa de você")
            case .working: T("Working", "Trabalhando")
            case .inReview: T("In review", "Em revisão")
            case .done: T("Done", "Pronto")
            }
        }

        /// The glyph of the column's header.
        public var state: GlyphState {
            switch self {
            case .needsYou: .needs
            case .working: .working
            case .inReview: .review
            case .done: .done
            }
        }

        /// What the column says with no card: it stays in its place, as wide as the others (the owner,
        /// 2026-12-23: "a largura ficar mudando me incomoda").
        public var none: String {
            switch self {
            case .needsYou: T("No one waits for you", "Ninguém espera você")
            case .working: T("No one is working", "Ninguém trabalhando")
            case .inReview: T("Nothing to review", "Nada para revisar")
            case .done: T("Nothing finished", "Nada terminado")
            }
        }
    }

    /// The column a card goes in; nil for a task with nothing going on (idle).
    public static func column(of state: GlyphState) -> Column? {
        switch state {
        case .needs, .failed: .needsYou
        case .working: .working
        case .review: .inReview
        case .done: .done
        case .idle: nil
        }
    }

    /// The cards of each column with the filter applied (nil: all). Needs you: who waits longest on
    /// top. Done: what you have not seen, then the newest. The others in the projects' order, so no
    /// card jumps while its agent works.
    public static func sort(_ cards: [BoardCard], filter: String?) -> [(Column, [BoardCard])] {
        let shown = filter.map { wanted in cards.filter { $0.filter == wanted } } ?? cards
        return Column.allCases.map { column in (column, order(shown.filter { Self.column(of: $0.state) == column }, in: column)) }
    }

    private static func order(_ cards: [BoardCard], in column: Column) -> [BoardCard] {
        guard column == .needsYou || column == .done else { return cards }
        return cards.enumerated().sorted { a, b in
            if column == .done, a.element.unseen != b.element.unseen { return a.element.unseen }
            guard let x = a.element.since, let y = b.element.since, x != y else { return a.offset < b.offset }
            return column == .needsYou ? x < y : x > y
        }.map(\.element)
    }

    /// The filters' pills after "All": each race and run with how many cards, then Automations.
    public static func filters(_ cards: [BoardCard]) -> [(name: String, count: Int)] {
        var order: [String] = []
        var counts: [String: Int] = [:]
        for card in cards {
            guard let filter = card.filter else { continue }
            if counts[filter] == nil { order.append(filter) }
            counts[filter, default: 0] += 1
        }
        let automations = T("Automations", "Automações")
        return order.sorted { ($0 == automations ? 1 : 0) < ($1 == automations ? 1 : 0) }.map { ($0, counts[$0] ?? 0) }
    }
}
