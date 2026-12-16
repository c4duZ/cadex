#!/usr/bin/env python3
"""Every command of the Mac app exists in the Windows app (ADR 0005: the
same ids on both, so settings.json and the habits carry over).

The Mac's ids are the feature-prefixed string literals of its Swift code
(Command(id:), the explorer's tables, the responder actions); the Windows
ones, every such literal of its Zig code. A literal that is a name of the
interface and not a command goes in NOT_COMMANDS.
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
PREFIXES = "tab|pane|explorer|workspace|search|editor|markdown|terminal|git|history|diff|preview|media|space|edit|palette|settings|app|window|view|theme|power|sidebar|statusBar|agents|ssh|worktrees|agent-tools|computer-use|review|memory|machines|orchestration|web"
LITERAL = re.compile(r'"((?:%s)\.[a-z0-9-]+)"' % PREFIXES)
# Names of views and keys in the Mac's code, not commands (2026-10-20).
# power.mode and statusBar.left/right are settings.json keys, read by name in SettingsFile.swift.
NOT_COMMANDS = {"tabs.paneHeaders", "explorer.cell", "explorer.git-mark", "terminal.ansi", "terminal.cursor", "power.mode", "statusBar.left", "statusBar.right", "agents.sessions", "agents.accountNames", "agents.hiddenAccounts", "agents.accounts", "ssh.ping", "agents.hiddenLogins", "agents.launchSkipPermissions", "agents.activeAccount", "agents.projectAccounts", "agents.history", "agents.stateHooks", "agents.attention", "agents.dockBadge", "agents.mutedMachines", "worktrees.root", "worktrees.setupHooks", "history.jsonl", "review.authorship", "memory.enabled", "memory.shareAcrossAccounts", "memory.consolidateInSession", "memory.consolidateAtContext", "memory.backgroundAgent", "memory.dailyBudgetUsd", "memory.requireApproval", "machines.tailscale", "machines.users", "machines.acceptRemote", "web.enabled", "web.port", "web.https", "web.httpsPort", "app.css", "app.js", "orchestration.enabled", "orchestration.automations", "orchestration.maxAgents", "orchestration.maxDepth", "orchestration.heartbeatMinutes", "orchestration.keepAwakeDuringRuns", "orchestration.defaultBudgetUsd", "orchestration.defaultMaxMinutes"}
# Mac-only for now: the in-app updater (docs/adr/0016-in-app-updates.md) comes
# to Windows later. Windows-only ones (workspace.environment) need no entry.
# The pasted-image tags (docs/spec/terminal.md, Ver a imagem colada) also
# start on the Mac, 2026-10-20. The preview's element picker needs a content
# world WebView2 lacks (docs/adr/0018-element-picker.md). The sidebar's icons
# (plan 17) start on the Mac, 2026-10-21; so do the pane headers and
# pane.zoom (issue #1, 2026-10-22).
MAC_ONLY = {"project.edit", "project.create", "project.new-terminal", "project.new-claude",  # plano 39 C
             "project.reveal", "project.copy-path",  # plano 36 B
            "project.pin", "project.close-terminals", "project.remove", "project.show-terminals",
            "agents.switch-account", "memory.configure-project",
            "project.show-settings", "app.check-for-updates", "app.install-update", "app.skip-update",
            "memory.toggle-project", "memory.new-session-without", "memory.pause-session", "memory.resume-session",  # plano 35 I
            "terminal.open-pasted-image-beside", "terminal.open-pasted-image-in-tab",
            "preview.pick-element", "preview.stop-picking",
            "preview.fit-size", "preview.phone-size", "preview.browser-size", "preview.new-page", "preview.next-page", "preview.previous-page", "preview.close-page", "preview.set-screen", "preview.send-page",  # the page's sizes: the Windows bar has none (2026-12-03; set-screen 2026-12-15)
            "git.show-history", "inspector.tab-1", "inspector.tab-2", "history.show-in-tab",
            "statusBar.customize", "statusBar.toggle-item", "statusBar.activity-monitor", "sidebar.show", "view.jump", "project.show-overview", "project.show-all", "project.show-sessions", "project.show-memory", "orchestration.show-automations", "view.board", "drawer.toggle", "drawer.move-to-project", "agents.test-notifications", "agents.show-accounts", "agents.refresh-usage", "ssh.connect", "ssh.test-again", "ssh.add-host", "ssh.edit-host", "ssh.remove-host", "ssh.open-config", "agents.open-account", "agents.customize-accounts", "settings.open-agents", "settings.open-about", "settings.open-power", "power.toggle-display", "power.toggle-lid-on-battery", "power.remove-lid-permission", "window.zoom", "window.minimize", "app.open-release-notes", "app.report-issue", "app.open-repository", "app.open-license", "app.open-notice", "project.move-terminal", "sidebar.switch-view",
            "pane.zoom",
            # The mosaic (docs/adr/0042-panes-mosaic.md, 2026-12-06) starts on the Mac; the Windows ⌘D still splits right.
            "pane.split-auto", "pane.move-left", "pane.move-right", "pane.move-up", "pane.move-down",
            # The translucent window and vibrancy from ⌘K (2026-11-18): the Windows app has no glass yet.
            "theme.toggle-translucent", "theme.toggle-vibrancy",
            # The glowing pane borders (2026-11-24): Mac first, as the glass above.
            "theme.toggle-pane-glow",
            # Cadex's full screen over the desktop (2026-11-24), for the translucent window: Mac first.
            "window.toggle-full-screen",
            # The status bar's cards (2026-11-18): the coffee's "For 1 hour" and Stop a port, Mac first.
            "power.keep-awake-hour", "ports.stop",
            # Next and previous tab (plan 37, the UX audit), Mac first.
            "tab.next", "tab.previous", "orchestration.delete-automation",
            # The sidebar's two views (plan 38), Mac first.
            "sidebar.show-work", "sidebar.show-files", "agents.go-to-request", "place.go", "project.go",
            # Managed accounts (plan 18, phase C), Mac only like the rest of agents.
            "agents.add-account", "agents.set-active-account", "agents.set-project-account", "agents.sync-account-config", "agents.share-account-config",
            "agents.use-own-copy", "agents.follow-default-config", "agents.remove-account",
            # The unified history (plan 18, phase D).
            "agents.show-history", "agents.resume-session", "agents.continue-in-account", "agents.continue-in-agent", "memory.consolidate-now", "memory.run-dream", "memory.bootstrap", "memory.pause-agent",
            # The Memory page (plan 22, phase H), Mac only like the rest of the memory's app side.
            # The tailnet's machines (plan 23, phase B): the Tailscale part waits for the Windows port.
            "machines.connect", "machines.ping", "machines.refresh", "machines.copy-address",
            "worktrees.new-task-on", "worktrees.open-remote-shell", "machines.docker-context", "machines.docker-ps",
            "worktrees.environment-up", "worktrees.environment-suspend", "worktrees.environment-resume", "worktrees.environment-destroy", "agents.mute-machine",
            "machines.share-port", "machines.stop-sharing", "machines.share-public",
            # The Cadex Web (plan 41 A): the phone's page, served by the Mac app.
            "web.toggle", "web.show-address",
            # Races (plan 24, phase C): the orchestration feature is Mac only for now.
            "orchestration.toggle", "worktrees.new-race", "orchestration.show-race", "orchestration.pick-winner",
            "orchestration.discard-race", "orchestration.delete-race-branches",
            # Runs with the owner coordinating (plan 24, phase D1).
            "orchestration.new-run", "orchestration.show-run", "orchestration.add-task", "orchestration.dispatch",
            "orchestration.retry", "orchestration.mark-done", "orchestration.stop-dispatch", "orchestration.stop-run",
            "orchestration.set-dependencies",
            # Supervised agents and gates (plan 24, phase D2).
            "orchestration.add-gate", "orchestration.approve-gate", "orchestration.reject-gate",
            "orchestration.answer-question", "orchestration.report-done", "orchestration.report-heartbeat",
            "orchestration.ask", "orchestration.send-message", "orchestration.inbox", "orchestration.spawn",
            # Scheduled automations (plan 24, phase E).
            "orchestration.toggle-automations", "orchestration.new-automation", "orchestration.toggle-automation",
            "orchestration.run-automation-now", "orchestration.show-automation-history",
            # The Memória page (plan 40 C), the panel of ai-memory redrawn on the Mac.
            "memory.show-panel", "memory.open-in-cadex",
            # A project's screens (plan 40 D): back and forward within the page.
            "memory.panel-back", "memory.panel-forward", "memory.graph-fit",
            "memory.send-message", "memory.edit-message", "memory.save-message", "memory.discard-message-edit", "memory.fix-health", "memory.open-guide",
            "memory.show", "memory.show-briefing", "memory.show-history", "memory.reindex", "memory.refresh", "memory.enable", "memory.approve", "memory.reject", "agents.copy-resume-command",
            "agents.reveal-session-log",
            # Attention and the board (plan 19, phase C).
            "agents.show-attention", "agents.show-feed", "agents.approve", "agents.deny", "agents.answer", "sidebar.find", "agents.rename-account", "memory.search", "git.open-pr", "git.changes-last-turn", "git.changes-task", "git.changes-uncommitted", "agents.mark-unread",
            "agents.hibernate", "agents.restart",
            # Plan 20: the agent uses the Cadex (ADR 0024), Mac only for now.
            "agent-tools.open-file", "agent-tools.open-diff", "agent-tools.notify", "agent-tools.toggle",
            "agent-tools.show-sessions",
            # The agent's browser (ADR 0025): the WebView2 has no isolated world (ADR 0014).
            "preview.agent", "preview.stop-agent", "preview.clear-data", "preview.add-note", "preview.send-notes", "preview.clear-notes",
            # Computer use (plan 20, phase E; ADR 0026): accessibility is the Mac's.
            "computer-use.toggle", "computer-use.open-permissions", "computer-use.revoke-apps", "computer-use.stop",
            "computer-use.agent",
            # The review tab (plan 21): Windows gets the core, the tab comes with the port.
            "git.review-open", "git.review-compare-worktrees", "git.review-set-base", "git.review-stage-hunk",
            "git.review-unstage-hunk", "git.review-stage-lines", "git.review-unstage-lines", "git.review-next-file",
            "git.review-prev-file", "git.review-next-hunk", "git.review-prev-hunk", "git.review-toggle-collapse",
            "git.review-toggle-wrap", "git.review-toggle-whitespace",
            # Image and conflict (plan 21 phase C): the core has them, the tabs are the Mac's for now.
            "review.add-comment", "review.edit-comment", "review.delete-comment", "review.send-comments",
            "review.clear-comments", "review.show-sent", "review.toggle-authorship", "review.export-authorship",
            "git.review-image-mode", "git.accept-ours", "git.accept-theirs", "git.accept-both", "git.mark-resolved",
            # Tasks' worktrees (plan 19, phase D), until Windows gets the view.
            "worktrees.new-task", "worktrees.open", "worktrees.remove", "worktrees.set-status",
            "worktrees.set-comment", "worktrees.edit-setup-hooks"}


def literals(folder, suffix):
    found = set()
    for path in (ROOT / folder).rglob("*" + suffix):
        if "/tests/" in path.as_posix() or ".build" in path.parts:
            continue
        found.update(LITERAL.findall(path.read_text(encoding="utf-8", errors="replace")))
    return found


def main():
    mac = literals("apps/macos", ".swift") - NOT_COMMANDS - MAC_ONLY
    windows = literals("apps/windows", ".zig")
    missing = sorted(mac - windows)
    for command in missing:
        print(f"comando do Mac sem par no Windows: {command}")
    if missing:
        print(f"{len(missing)} comando(s) faltando no Windows")
        return 1
    print(f"paridade de comandos ok ({len(mac)} do Mac)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
