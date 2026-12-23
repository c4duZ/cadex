import Foundation
import StateGlyph
import Strings
import UILooks

/// What a card says, and whether what it shows is all there is.
@MainActor
enum BoardWords {
    /// The line of a card: `lead` before the command ("Wants to run"), `body` what the agent says;
    /// `own` false when it said nothing and the state speaks for it.
    static func line(_ card: BoardCard) -> (lead: String, body: String, own: Bool) {
        if card.state == .needs, let ask = card.ask, !ask.body.isEmpty { return (LineLook.oneLine(ask.lead), LineLook.oneLine(ask.body), true) }
        let words = LineLook.oneLine(card.text)
        return words.isEmpty ? ("", state(card.state), false) : ("", words, true)
    }

    static func state(_ state: GlyphState) -> String {
        switch state {
        case .needs: T("Needs you", "Precisa de você")
        case .working: T("Working", "Trabalhando")
        case .review: T("In review", "Em revisão")
        case .done: T("Finished", "Terminou")
        case .failed: T("Failed", "Falhou")
        case .idle: T("Idle", "Parado")
        }
    }

    /// The whole of it, for the pointer's tip and VoiceOver.
    static func whole(_ card: BoardCard) -> String {
        if card.state == .needs, let ask = card.ask { return [ask.lead, visible(ask.body)].filter { !$0.isEmpty }.joined(separator: " ") }
        let words = card.text.trimmingCharacters(in: .whitespacesAndNewlines)
        return words.isEmpty ? state(card.state) : words
    }

    /// Whether `text` on one line is the same text: a command of two lines, or with a character that
    /// does not show (one that turns the reading around), is not what its line seems to say. Such a
    /// request is read whole before Allow.
    static func isPlain(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return LineLook.oneLine(trimmed) == trimmed && !trimmed.unicodeScalars.contains(where: hides)
    }

    /// `text` with what does not show written out ("⟨U+202E⟩"); its lines stay lines.
    static func visible(_ text: String) -> String {
        text.unicodeScalars.map { hides($0) && $0 != "\n" && $0 != "\t" ? "⟨U+\(String($0.value, radix: 16, uppercase: true))⟩" : String($0) }.joined()
    }

    private static func hides(_ scalar: Unicode.Scalar) -> Bool {
        // The two that only pick an emoji's drawing hide nothing.
        if (0xFE0E...0xFE0F).contains(scalar.value) { return false }
        return switch scalar.properties.generalCategory {
        case .control, .format, .privateUse, .unassigned, .lineSeparator, .paragraphSeparator: true
        default: scalar.properties.isDefaultIgnorableCodePoint
        }
    }
}
