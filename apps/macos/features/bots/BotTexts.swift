import AppKit
import Strings
import UILooks

/// What stands around a session's conversation: what the Grok asked before it, and after it the
/// result and the text handed to the bot, whole (the owner, 2026-12-24: "preciso do que o grok mandou").
@MainActor
enum BotTexts {
    static func before(_ session: BotSession, ask: BotAsk?, why: String, now: Date) -> NSAttributedString {
        let out = NSMutableAttributedString()
        if let ask {
            let title = [T("From the Grok to the robot", "Do Grok para o robô"), BotWords.time(ask.at, now: now), BotWords.origin(ask.origin)].filter { !$0.isEmpty }
            out.append(label(title.joined(separator: " · ")))
            if !ask.line.isEmpty { out.append(text(ask.line)) }
        }
        if !why.isEmpty { out.append(label(T("Why the robot started it: ", "Por que o robô começou: ") + BotWords.origin(why))) }
        out.append(text("> /" + [session.phase, session.target].filter { !$0.isEmpty }.joined(separator: " "), strong: true))
        return out
    }

    /// Every time it ran: a session taken up again keeps the failure of the time before.
    static func after(_ session: BotSession, board: BotBoard, now: Date) -> NSAttributedString {
        let out = NSMutableAttributedString(), runs = session.runs
        for (index, run) in runs.enumerated() {
            out.append(after(run, time: runs.count > 1 ? T("Time \(index + 1) · ", "\(index + 1)ª vez · ") : "", delivery: board.delivery(of: run), now: now))
        }
        return out
    }

    private static func after(_ session: BotSession, time: String, delivery: (entry: BotBoard.Entry<BotCommand>, exact: Bool)?, now: Date) -> NSAttributedString {
        let out = NSMutableAttributedString()
        guard let ending = session.ending, let ended = session.ended else { return out }
        out.append(label(time + (ending.failed ? T("Failed", "Falhou") : T("Result", "Resultado")) + " · " + BotWords.time(ended, now: now), color: ending.failed ? DesignTokens.Color.accentRedText : nil))
        out.append(text(ending.result.isEmpty ? T("The robot sent no text.", "O robô não mandou texto.") : ending.result))
        let missing = ending.needs.filter { !ending.result.contains($0) }
        if !missing.isEmpty { out.append(text(T("Needs you: ", "Precisa de você: ") + missing.joined(separator: "\n"))) }
        guard let delivery else {
            out.append(label(T("No word of the hand-over to \(session.bot) has arrived here", "O aviso da entrega ao \(session.bot) não chegou aqui")))
            return out
        }
        out.append(label(T("Handed to \(session.bot) to send · ", "Entregue ao \(session.bot) para mandar · ") + BotWords.time(delivery.entry.at, now: now)))
        out.append(text(delivery.entry.value.text))
        out.append(note(T("Compare it with what reached you.", "Compare com o que chegou para você.")
                        + (delivery.exact ? "" : T(" The robot did not say which sessions this report covers: it is the first after this one ended.",
                                                   " O robô não disse quais sessões este relatório cobre: é o primeiro depois do fim desta."))))
        return out
    }

    private static func label(_ words: String, color: NSColor? = nil) -> NSAttributedString {
        line(words, UILooks.font(DesignTokens.FontSize.meta, weight: DesignTokens.FontWeight.semibold), color ?? DesignTokens.Color.textPrimary, before: 14, after: 4)
    }
    private static func text(_ words: String, strong: Bool = false) -> NSAttributedString {
        line(words, .monospacedSystemFont(ofSize: UILooks.pt(DesignTokens.FontSize.meta), weight: strong ? .semibold : .regular), DesignTokens.Color.textBody, before: 0, after: 12)
    }
    private static func note(_ words: String) -> NSAttributedString { line(words, UILooks.font(DesignTokens.FontSize.meta), LineLook.soft, before: 0, after: 12) }

    /// Each break is a line of the same paragraph (U+2028), so the space comes once, at its end.
    private static func line(_ words: String, _ font: NSFont, _ color: NSColor, before: CGFloat, after: CGFloat) -> NSAttributedString {
        let style = NSMutableParagraphStyle()
        style.paragraphSpacingBefore = UILooks.pt(before)
        style.paragraphSpacing = UILooks.pt(after)
        style.lineSpacing = 2
        return NSAttributedString(string: words.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\n", with: "\u{2028}") + "\n",
                                  attributes: [.font: font, .foregroundColor: color, .paragraphStyle: style])
    }
}
