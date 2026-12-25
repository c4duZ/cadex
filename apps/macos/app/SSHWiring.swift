import AppKit

/// ssh.connect in this window (docs/spec/ssh.md); the bar's item is StatusBarMachinesItem.swift.
extension WindowSession {
    /// ssh.connect: a new terminal tab typing `ssh <alias>` and Enter; the
    /// shell reads it once it is up.
    func connectSSH(_ alias: String) {
        guard let tabs else { return }
        tabs.newTab()
        let quoted = "'" + alias.replacingOccurrences(of: "'", with: "'\\''") + "'"
        tabs.activeTerminal?.typeWhenReady("ssh \(quoted)\n")
    }
}
