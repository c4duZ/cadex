import Settings
import Strings
import Updates

/// The update's state as Settings › About shows it: a line and the button that fits, each button a
/// command (ADR 0005). Checking opens the update window too, which says what it found.
@MainActor
enum AboutUpdateLine {
    static func of(_ updates: UpdateController) -> AboutUpdate {
        let check = (title: T("Check for Updates", "Procurar atualizações"), command: "app.check-for-updates")
        if let reason = updates.unavailableReason { return AboutUpdate(status: reason, button: nil) }
        switch updates.state {
        case .idle:
            return AboutUpdate(status: T("Looks for a new version every 6 hours", "Procura versão nova a cada 6 horas"), button: check)
        case .checking:
            return AboutUpdate(status: T("Checking…", "Procurando…"), button: nil)
        case .upToDate:
            return AboutUpdate(status: T("Cadex is up to date", "O Cadex está atualizado"), button: check)
        case .available(let release):
            return AboutUpdate(status: T("Version \(release.version) is available", "A versão \(release.version) está disponível"),
                               button: (T("Install and Reopen", "Instalar e reabrir"), "app.install-update"))
        case .downloading:
            return AboutUpdate(status: updates.buttonTip, button: nil)
        case .installed:
            return AboutUpdate(status: updates.buttonTip, button: (T("Reopen", "Reabrir"), "app.install-update"))
        case .failed(let message):
            return AboutUpdate(status: message, button: (T("Try Again", "Tentar de novo"), "app.check-for-updates"))
        }
    }
}
