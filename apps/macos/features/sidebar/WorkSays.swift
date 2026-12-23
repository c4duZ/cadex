import Foundation
import StateGlyph
import Strings

/// What a terminal's line says under its name (the owner, 2026-12-23: "cada linha conta"). The words
/// are the agent's own; without them its state in a word, never a made-up sentence, so a line with
/// an agent is always as tall (the list jumped as the words came and went). A shell says nothing.
public enum WorkSays {
    /// `message`: what the agent reports it does now. `ask`: its request in a sentence. `age`: since
    /// when it is in this state ("4m"); empty in the first minute.
    public static func text(_ state: GlyphState?, message: String, ask: String, age: String) -> String {
        switch state {
        case .working: blank(message) ? T("Working", "Trabalhando") : message
        case .needs: blank(ask) ? T("Needs you", "Precisa de você") : ask.prefix(1).uppercased() + ask.dropFirst()
        case .done: age.isEmpty ? T("Finished just now", "Terminou agora") : T("Finished \(age) ago", "Terminou há \(age)")
        case .failed: age.isEmpty ? T("Failed just now", "Falhou agora") : T("Failed \(age) ago", "Falhou há \(age)")
        case .idle: age.isEmpty ? T("Idle", "Parado") : T("Idle for \(age)", "Parado há \(age)")
        case .review: T("In review", "Em revisão")
        case nil: ""
        }
    }

    private static func blank(_ words: String) -> Bool { words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}
