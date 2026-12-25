import AppKit
import Checks
import Foundation
@testable import Agents
@testable import Menus

// Managed accounts and the shared configuration (plan 18 phase C;
// docs/spec/agents.md, Contas gerenciadas), on a fake home folder.

/// A ~/.claude with shared things (skills, settings, a tool's folder) and
/// the account's own state, which must never be linked.
func fakeSource() -> String {
    let home = NSTemporaryDirectory() + "cadex-accounts-\(UUID().uuidString)"
    write(home + "/.claude/settings.json", #"{"hooks":{}}"#)
    write(home + "/.claude/CLAUDE.md", "# mine")
    write(home + "/.claude/skills/one/SKILL.md", "one")
    write(home + "/.claude/gsd-core/x.js", "")
    for state in ["projects/p/a.jsonl", "sessions/1.json", "history.jsonl", ".credentials.json", "daemon-auth-status.json",
                  ".last-cleanup", "remote-settings.json", "policy-limits.json", "mcp-needs-auth-cache.json", "telemetry/t"] {
        write(home + "/.claude/" + state, "")
    }
    return home
}

/// Moves into a fake trash, so tests never touch the real one.
func fakeTrash(_ home: String) -> (String) throws -> Void {
    { path in
        try? fm.createDirectory(atPath: home + "/Trash", withIntermediateDirectories: true)
        try fm.moveItem(atPath: path, toPath: home + "/Trash/" + UUID().uuidString + "-" + (path as NSString).lastPathComponent)
    }
}

func link(_ path: String) -> String? { try? fm.destinationOfSymbolicLink(atPath: path) }

let accountChecks: [(name: String, body: Checks.Body)] = [
    ("a new account: a short folder in Cadex's, linked to everything but the account's state", {
        let home = fakeSource()
        defer { try? fm.removeItem(atPath: home) }
        let dir = try AgentManagedAccounts.create(name: "Trabalho Ágil!", home: home)
        expect(dir == home + "/Library/Application Support/Cadex/accounts/trabalho-agil", dir)
        for name in ["settings.json", "CLAUDE.md", "skills", "gsd-core"] {
            expect(link(dir + "/" + name) == home + "/.claude/" + name, "\(name) is a link to the source")
        }
        let present = try fm.contentsOfDirectory(atPath: dir)
        for state in ["projects", "sessions", "history.jsonl", ".credentials.json", "daemon-auth-status.json", ".last-cleanup",
                      "remote-settings.json", "policy-limits.json", "mcp-needs-auth-cache.json", "telemetry"] {
            expect(!present.contains(state), "\(state) is the account's own state")
        }
        expect(AgentManagedAccounts.isManaged(dir, home: home) && AgentManagedAccounts.all(home: home) == [dir])
        expect(throws: { try AgentManagedAccounts.create(name: "trabalho agil", home: home) }, "the name is taken")
        expect(throws: { try AgentManagedAccounts.create(name: "!!!", home: home) }, "nothing usable in the name")
    }),
    ("the account shows up once Claude Code writes its .claude.json, named after its folder", {
        let home = fakeSource()
        defer { try? fm.removeItem(atPath: home) }
        let dir = try AgentManagedAccounts.create(name: "work", home: home)
        expect(!AgentAccount.find(home: home).contains { $0.dir == dir }, "no .claude.json yet")
        write(dir + "/.claude.json", #"{"oauthAccount":{"organizationName":"a@b.c's Organization"}}"#)
        expect(AgentAccount.find(home: home).first { $0.dir == dir }?.name == "work")
    }),
    ("a skill added to the default account is there at once; a new top-level item waits for a sync", {
        let home = fakeSource()
        defer { try? fm.removeItem(atPath: home) }
        let dir = try AgentManagedAccounts.create(name: "work", home: home)
        write(home + "/.claude/skills/two/SKILL.md", "two")
        expect(fm.fileExists(atPath: dir + "/skills/two/SKILL.md"), "through the link")
        write(home + "/.claude/agents/a.md", "")
        let plan = AgentConfigShare.plan(account: dir, source: home + "/.claude", replacing: false)
        expect(plan.link == ["agents"] && plan.trash.isEmpty, "\(plan)")
        try AgentConfigShare.apply(plan, account: dir, source: home + "/.claude", trash: fakeTrash(home))
        expect(link(dir + "/agents") == home + "/.claude/agents")
        try fm.removeItem(atPath: home + "/.claude/CLAUDE.md")
        try AgentConfigShare.apply(AgentConfigShare.plan(account: dir, source: home + "/.claude", replacing: false),
                                   account: dir, source: home + "/.claude", trash: fakeTrash(home))
        expect(link(dir + "/CLAUDE.md") == nil, "a link whose item left the source goes")
    }),
    ("own copy stops following; following again sends the copy to the trash", {
        let home = fakeSource()
        defer { try? fm.removeItem(atPath: home) }
        let source = home + "/.claude"
        let dir = try AgentManagedAccounts.create(name: "work", home: home)
        try AgentConfigShare.ownCopy("settings.json", account: dir, source: source)
        expect(AgentConfigShare.item("settings.json", account: dir, source: source) == .own)
        write(source + "/settings.json", #"{"changed":true}"#)
        expect(String(decoding: fm.contents(atPath: dir + "/settings.json")!, as: UTF8.self) == #"{"hooks":{}}"#, "the copy no longer follows")
        expect(AgentConfigShare.plan(account: dir, source: source, replacing: false).link.isEmpty, "a sync keeps own copies")
        try AgentConfigShare.follow("settings.json", account: dir, source: source, trash: fakeTrash(home))
        expect(link(dir + "/settings.json") == source + "/settings.json")
        expect(((try? fm.contentsOfDirectory(atPath: home + "/Trash")) ?? []).contains { $0.hasSuffix("settings.json") }, "in the trash, not deleted")
    }),
    ("sharing into an existing account shows what becomes a link and trashes what was there", {
        let home = fakeSource()
        defer { try? fm.removeItem(atPath: home) }
        let source = home + "/.claude"
        let old = home + "/.claude-old"
        write(old + "/.claude.json", "{}")
        write(old + "/settings.json", "{}")
        write(old + "/projects/p/x.jsonl", "")
        expect(!AgentConfigShare.follows(account: old, source: source, managed: false))
        let plan = AgentConfigShare.plan(account: old, source: source, replacing: true)
        expect(plan.trash == ["settings.json"] && plan.link == ["CLAUDE.md", "gsd-core", "settings.json", "skills"], "\(plan)")
        try AgentConfigShare.apply(plan, account: old, source: source, trash: fakeTrash(home))
        expect(link(old + "/settings.json") == source + "/settings.json" && fm.fileExists(atPath: old + "/projects/p/x.jsonl"))
        expect(AgentConfigShare.follows(account: old, source: source, managed: false), "it follows now")
        expect(fm.contents(atPath: old + "/.claude.json") == Data("{}".utf8), "its .claude.json untouched")
    }),
    ("the active account's card says so; the card's menu sets it", {
        let usage = AgentUsageController.shared
        let account = AgentAccount(dir: "/x/.claude-active", name: "A", isDefault: false)
        var launched: String?
        usage.plans[account.dir] = "max"
        usage.activeAccount = account.dir
        usage.accounts = { [account] }
        usage.states[account.dir] = .noUsage
        @MainActor func rowsOf() -> [StatusCard.Row] {
            AgentAccountsCard.blocks([account], launch: { launched = $0.dir }, run: { _ in })
                .compactMap { if case .meter(let row, _, _, _, _, _, _) = $0 { return row } else { return nil } }
        }
        expect(rowsOf().first?.detail == "Max · active")
        usage.activeAccount = nil
        expect(rowsOf().first?.detail == "Max")
        // The account of the focused Claude or of the next claude is "chosen", as in ⌘K (2026-11-30).
        let chosen = AgentAccountsCard.blocks([account], chosen: account.dir, launch: { _ in }, run: { _ in })
            .compactMap { if case .meter(let row, _, _, _, _, _, _) = $0 { return row } else { return nil } }
        expect(chosen.first?.detail == "Max · next agent", "\(String(describing: chosen.first?.detail))")
        let inSession = AgentAccountsCard.blocks([account], chosen: account.dir, inSession: true, launch: { _ in }, run: { _ in })
            .compactMap { if case .meter(let row, _, _, _, _, _, _) = $0 { return row } else { return nil } }
        expect(inSession.first?.detail == "Max · in this terminal", "\(String(describing: inSession.first?.detail))")
        // The card's account is a row: its click goes to the app, which chooses that account.
        rowsOf().first?.action?()
        expect(launched == account.dir, "the card's row hands the account to the app")
    }),
    ("the accounts card: does the week last, each account's week with its 5 hours under it, and the one with room to use", {
        let usage = AgentUsageController.shared
        let a = AgentAccount(dir: "/z/.claude", name: "Alfa", isDefault: true)
        let b = AgentAccount(dir: "/z/.claude-acme", name: "Acme", isDefault: false)
        usage.accounts = { [a, b] }
        usage.plans = [a.dir: "max", b.dir: "team"]
        usage.activeAccount = nil
        usage.states = [a.dir: .ready(AgentUsage(session: .init(percent: 95, resets: nil), week: .init(percent: 61, resets: nil), sonnetWeek: nil), Date()),
                        b.dir: .ready(AgentUsage(session: .init(percent: 5, resets: nil), week: .init(percent: 12, resets: nil), sonnetWeek: nil), Date())]
        var launched: [String] = [], ran: [String] = []
        let blocks = AgentAccountsCard.blocks(usage.visibleAccounts(), launch: { launched.append($0.dir) }, run: { ran.append($0) })
        guard case .header(let title, _) = blocks[0], case .say(let words, let warn) = blocks[1] else { return expect(false) }
        expect(title == "Accounts" && warn && words.contains("almost used up") && words.hasSuffix("Acme has room."), words)
        let meters = blocks.compactMap { block -> (StatusCard.Row, Double?, Double?)? in
            if case .meter(let row, let bar, _, _, _, let second, _) = block { return (row, bar, second?.0) } else { return nil }
        }
        let rows = meters.map(\.0)
        // The week is the main bar and the number; the session is the thinner one (2026-12-25).
        expect(rows.map(\.title) == ["Alfa", "Acme"] && rows[0].value == "week 61%" && !rows[0].warn && rows[0].detail == "Max",
               "\(rows.map { [$0.title, $0.value ?? "", $0.detail ?? ""] })")
        expect(meters[0].1 == 0.61 && meters[0].2 == 0.95, "\(meters.map { [String(describing: $0.1), String(describing: $0.2)] })")
        // The chosen one first, then the most room first.
        let order = AgentAccountsCard.ordered([a, b], chosen: nil).map(\.dir)
        expect(order == [b.dir, a.dir], "the most room first: \(order)")
        expect(AgentAccountsCard.ordered([a, b], chosen: b.dir).map(\.dir) == [b.dir, a.dir], "the chosen first")
        rows[1].action?()
        guard case .actions(let actions) = blocks.last else { return expect(false) }
        actions.forEach { $0.run() }
        expect(launched == [b.dir, b.dir] && ran == ["agents.add-account"], "\(launched) \(ran)")
        if let dir = ProcessInfo.processInfo.environment["CADEX_SNAPSHOT_DIR"] {
            let card = AgentAccountsCard.make(launch: { _ in }, run: { _ in }, close: {})
            let view = NSView()
            view.wantsLayer = true
            view.layer?.backgroundColor = NSColor(white: 0.1, alpha: 1).cgColor
            card.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(card)
            NSLayoutConstraint.activate([card.topAnchor.constraint(equalTo: view.topAnchor, constant: 14), card.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 14),
                                         card.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -14), card.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -14)])
            view.layoutSubtreeIfNeeded()
            view.frame = NSRect(origin: .zero, size: view.fittingSize)
            view.layoutSubtreeIfNeeded()
            if let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                view.cacheDisplay(in: view.bounds, to: bitmap)
                try? bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir + "/accounts-card.png"))
            }
        }
    }),
    ("the forecast: the pace since the week began says when it ends, and too early it says nothing", {
        let now = Date(), day: TimeInterval = 86_400
        func use(_ week: Double, resetsIn: TimeInterval, session: Double = 10) -> AgentUsage {
            AgentUsage(session: .init(percent: session, resets: now.addingTimeInterval(3600)), week: .init(percent: week, resets: now.addingTimeInterval(resetsIn)), sonnetWeek: nil)
        }
        // 80% in 4 of 7 days: it ends on the fifth, two days before the reset.
        let short = AgentForecast.of(use(80, resetsIn: 3 * day), now: now)
        guard case .runsOut(let at, _) = short else { return expect(false, "\(short)") }
        expect(abs(at.timeIntervalSince(now) - day) < 60, "\(at.timeIntervalSince(now) / day)")
        expect(AgentForecast.sentence("work", short, other: "home", now: now).hasSuffix("2 days before it resets. home has room."),
               AgentForecast.sentence("work", short, other: "home", now: now))
        expect(!AgentForecast.isShort(AgentForecast.of(use(40, resetsIn: 3 * day), now: now)), "40% in 4 days lasts")
        expect(!AgentForecast.isShort(AgentForecast.of(use(20, resetsIn: 6.8 * day), now: now)), "a few hours are no pace")
        expect(AgentForecast.of(nil, now: now) == .unused && AgentForecast.of(use(0, resetsIn: day, session: 0), now: now) == .unused)
        guard case .over(week: false, _) = AgentForecast.of(use(20, resetsIn: day, session: 92), now: now) else { return expect(false, "the session at its end") }
        expect(AgentForecast.hasRoom(use(30, resetsIn: day), now: now) && !AgentForecast.hasRoom(nil, now: now))
    }),
    ("the usage item's right click: New Sessions Use, the active account checked, a choice sets it", {
        let usage = AgentUsageController.shared
        let d = AgentAccount(dir: "/y/.claude", name: "D", isDefault: true)
        let w = AgentAccount(dir: "/y/.claude-w", name: "W", isDefault: false)
        usage.accounts = { [d, w] }
        usage.states = [d.dir: .noUsage, w.dir: .noUsage]
        usage.activeAccount = nil
        let strip = AgentUsageStrip()
        var menu = strip.activeMenu()
        expect(menu.map(\.title) == ["New Sessions Use", "D", "W"], "\(menu.map(\.title))")
        expect(menu[1].icon == .check && menu[2].icon == nil, "none chosen: the default account")
        var chosen: String?
        strip.onSetActive = { chosen = $0.dir }
        menu[2].action()
        expect(chosen == w.dir)
        usage.activeAccount = w.dir
        menu = strip.activeMenu()
        expect(menu[1].icon == nil && menu[2].icon == .check)
        usage.activeAccount = nil
    }),
    ("the account of a new session: the project's beats the active one, then the default", {
        let a = AgentAccount(dir: "/h/.claude", name: "d", isDefault: true)
        let b = AgentAccount(dir: "/h/.claude-b", name: "b", isDefault: false)
        let c = AgentAccount(dir: "/h/.claude-c", name: "c", isDefault: false)
        let pick = { (cwd: String, active: String?, projects: [String: String]) in
            AgentNewSession.account(cwd: cwd, accounts: [a, b, c], active: active, projects: projects, projectRoot: { _ in "/code/app" })?.dir
        }
        expect(pick("/code/app/src", "/h/.claude-b", ["/code/app": "/h/.claude-c"]) == "/h/.claude-c")
        expect(pick("/code/app/src", "/h/.claude-b", [:]) == "/h/.claude-b")
        expect(pick("/code/app/src", nil, [:]) == "/h/.claude")
        expect(pick("/code/app/src", "/h/.claude-gone", ["/code/app": "/h/.claude-gone"]) == "/h/.claude", "an account that left falls back")
    }),
]

@MainActor func expect(throws body: () throws -> Void, _ message: String) {
    do { try body(); expect(false, message) } catch {}
}
