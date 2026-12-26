import AppKit
import Icons
import Menus
import Strings
import UILooks

/// The This Mac card (docs/spec/status-bar.md, Os cartões): is it tight, and because of whom. Memory
/// and processor side by side, each with its own three; what can be let go, only when there is
/// something; and how much Cadex is, by terminal. It took the place of the RAM, CPU and Cadex
/// memory cards (the owner, 2026-12-25). The processes are read only while it is open.
@MainActor
public final class MacCard {
    /// A terminal of Cadex: its shell, "portfolio · Claude" and the way to it. Given by the app.
    public struct Terminal {
        public var shell: pid_t
        public var name: String
        public var isAgent: Bool
        public var open: () -> Void

        public init(shell: pid_t, name: String, isAgent: Bool, open: @escaping () -> Void) {
            self.shell = shell
            self.name = name
            self.isAgent = isAgent
            self.open = open
        }
    }

    /// What the app gives: its terminals, other rows for "can be let go" (the tasks already in
    /// main) and the way to Activity Monitor.
    public var terminals: () -> [Terminal] = { [] }
    public var freeable: () -> [StatusCard.Row] = { [] }
    public var activityMonitor: () -> Void = {}
    public var onChange: () -> Void = {}
    /// The card opened: the app looks for what can be let go.
    public var onOpen: () -> Void = {}

    private var isOpen = false
    /// The terminals under Cadex's line, open only on a click: always listed, with six terminals they
    /// were half of a card as tall as the window (the owner, 2026-12-25).
    private(set) var showsTerminals = false
    private var processes: [ProcessTable.Process] = []
    private var forgotten: [ForgottenServer] = []
    private var stopping: Set<pid_t> = []
    /// The ones that did not stop when asked.
    private var stubborn: Set<pid_t> = []
    private var sampledAt = Date.distantPast
    /// Terminals listed by name; the rest go in one line.
    static let listed = 5

    public init() {}

    func opened(_ open: Bool) {
        isOpen = open
        showsTerminals = false
        if open {
            onOpen()
            sample()
            // The processor's share needs two readings: the second comes soon, not at the next 2 s.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                guard let self, self.isOpen else { return }
                self.sample()
                self.onChange()
            }
        } else {
            processes = []
            stubborn = []
            ProcessTable.shared.reset()
        }
    }

    /// A new reading of the stats: the processes again, while the card is open.
    func tick() {
        guard isOpen, Date().timeIntervalSince(sampledAt) > 1.5 else { return }
        sample()
    }

    private func sample() {
        processes = ProcessTable.shared.sample()
        // What runs in the terminals is Cadex's, though the process that keeps them outlives the app
        // (terminal.keepSessions) and the system then names no app for them.
        let mine = Set(terminals().flatMap { AppUsage.tree(of: $0.shell, in: processes).map(\.pid) })
        processes = processes.map { process in
            var process = process
            if mine.contains(process.pid) { process.app = "Cadex" }
            return process
        }
        forgotten = ForgottenServer.find(in: processes)
        sampledAt = Date()
    }

    // MARK: The words

    /// How many more agents fit in what is free, by what one weighs here (at least 400 MB); a third
    /// of the free memory stays for the rest.
    static func roomForAgents(free: UInt64, each: UInt64) -> Int {
        Int(Double(free) * 2 / 3 / Double(max(each, 400 * 1_048_576)))
    }

    static func sentence(tight: Bool, heaviest: AppUsage?, agents: Int) -> String {
        guard !tight else {
            let who = heaviest.map { T(" \($0.name) alone uses \(SystemStats.sizeText($0.memory)).", " O \($0.name) sozinho usa \(SystemStats.sizeText($0.memory)).") }
            return T("Memory almost full.", "Memória quase no fim.") + (who ?? "")
        }
        switch agents {
        case 0: return T("Close to full, but nothing is slow for it.", "Perto do limite, mas nada fica lento por isso.")
        case 1: return T("Room for one more agent.", "Cabe mais um agente.")
        case 2...9: return T("Plenty of room. About \(agents) more agents fit.", "Com folga. Cabem mais uns \(agents) agentes.")
        default: return T("Plenty of room.", "Com folga.")
        }
    }

    static func percent(_ value: Double) -> String {
        value > 0 && value < 1 ? "<1%" : String(format: "%.0f%%", value)
    }

    // MARK: The card

    func build(_ r: SystemStats.Reading?, close: @escaping () -> Void) -> NSView {
        let apps = AppUsage.byApp(processes, cores: ProcessInfo.processInfo.activeProcessorCount)
        let tight = r?.isTight == true
        let mine = usageByTerminal()
        let agents = mine.filter(\.terminal.isAgent)
        let each = agents.isEmpty ? 0 : agents.map(\.memory).reduce(0, +) / UInt64(agents.count)
        let total = r?.ramTotal ?? 0, used = r?.ramUsed ?? 0
        let byMemory = apps.sorted { $0.memory > $1.memory }
        var blocks: [StatusCard.Block] = [
            .header(T("This Mac", "Este Mac")),
            .say(Self.sentence(tight: tight, heaviest: byMemory.first { $0.name != "Cadex" }, agents: Self.roomForAgents(free: total - min(used, total), each: each)), warn: tight),
            .columns(memoryColumn(byMemory, used: used, total: total, tight: tight), processorColumn(apps, r)),
        ]
        blocks += cadex(apps.first { $0.name == "Cadex" }, terminals: mine)
        let free = forgottenRows() + freeable()
        if !free.isEmpty { blocks += [.section(T("Can be let go", "Dá para liberar")), .rows(free)] }
        blocks.append(.actions([.init(T("Open Activity Monitor", "Abrir o Monitor de Atividade"), run: activityMonitor)]))
        return StatusCard.build(blocks, wide: true, close: close)
    }

    /// Cadex's name says that its terminals are in it: what runs in them is most of the number.
    private static func shown(_ name: String) -> String { name == "Cadex" ? T("Cadex and terminals", "Cadex e terminais") : name }

    private func memoryColumn(_ apps: [AppUsage], used: UInt64, total: UInt64, tight: Bool) -> StatusCard.Column {
        let of = SystemStats.sizeText(used).replacingOccurrences(of: " GB", with: "") + T(" of ", " de ") + String(format: "%.0f GB", Double(total) / 1_073_741_824)
        return .init(T("Memory", "Memória"), value: of, share: total > 0 ? Double(used) / Double(total) : 0, warn: tight,
                     rows: apps.prefix(3).map { (Self.shown($0.name), SystemStats.sizeText($0.memory)) })
    }

    private func processorColumn(_ apps: [AppUsage], _ r: SystemStats.Reading?) -> StatusCard.Column {
        let top = apps.filter { $0.cpu != nil }.sorted { ($0.cpu ?? 0) > ($1.cpu ?? 0) }.prefix(3)
        return .init(T("Processor", "Processador"), value: r?.cpu.map(Self.percent) ?? "–", share: (r?.cpu ?? 0) / 100,
                     rows: top.isEmpty ? [(T("Measuring…", "Medindo…"), "")] : top.map { (Self.shown($0.name), Self.percent($0.cpu ?? 0)) })
    }

    private func forgottenRows() -> [StatusCard.Row] {
        forgotten.map { server in
            let days = max(1, Int(Date().timeIntervalSince(server.since) / 86400))
            let busy = stopping.contains(server.pid)
            let detail = stubborn.contains(server.pid) ? T("did not stop", "não quis parar")
                : days == 1 ? T("forgotten since yesterday", "esquecido desde ontem") : T("forgotten for \(days) days", "esquecido há \(days) dias")
            let name = server.folder.isEmpty ? T("server", "servidor") : T("server of \(server.folder)", "servidor de \(server.folder)")
            return .init("\(name) :\(server.port)", detail: detail, value: busy ? T("stopping…", "parando…") : SystemStats.sizeText(server.memory), icon: .plug,
                         warn: stubborn.contains(server.pid),
                         buttons: busy ? [] : [.init(.x, tip: T("Stop \(name)", "Parar o \(name)")) { [weak self] in self?.stop(server) }])
        }
    }

    private func stop(_ server: ForgottenServer) {
        stopping.insert(server.pid)
        stubborn.remove(server.pid)
        onChange()
        Task {
            let gone = await server.stop()
            stopping.remove(server.pid)
            if gone { forgotten.removeAll { $0.pid == server.pid } } else { stubborn.insert(server.pid) }
            onChange()
        }
    }

    // MARK: Cadex

    typealias Mine = (terminal: Terminal, memory: UInt64, cpu: Double?)

    /// Each terminal with everything under its shell: a server left in the background counts too.
    private func usageByTerminal() -> [Mine] {
        let cores = Double(ProcessInfo.processInfo.activeProcessorCount)
        return terminals().compactMap { terminal -> Mine? in
            let tree = AppUsage.tree(of: terminal.shell, in: processes)
            guard !tree.isEmpty else { return nil }
            let cpu = tree.compactMap(\.cpu)
            return (terminal, tree.map(\.memory).reduce(0, +), cpu.isEmpty ? nil : cpu.reduce(0, +) / cores)
        }.sorted { $0.memory > $1.memory }
    }

    private func cadex(_ all: AppUsage?, terminals mine: [Mine]) -> [StatusCard.Block] {
        guard let all else { return [] }
        let inTerminals = mine.map(\.memory).reduce(0, +), cpuThere = mine.compactMap(\.cpu).reduce(0, +)
        // Another Cadex open (a test copy) and its terminals are not this app's weight: their own line.
        let terminalPids = Set(mine.flatMap { AppUsage.tree(of: $0.terminal.shell, in: processes).map(\.pid) })
        let own = AppUsage.tree(of: getpid(), in: processes).filter { !terminalPids.contains($0.pid) }.map(\.memory).reduce(0, +)
        let beyond = all.memory - min(inTerminals, all.memory)
        let others = beyond > own + 300 * 1_048_576 ? beyond - own : 0
        let app = SystemStats.sizeText(beyond - others)
        let count = mine.count == 1 ? T("1 terminal", "1 terminal") : T("\(mine.count) terminals", "\(mine.count) terminais")
        let whole = StatusCard.Row("Cadex", detail: mine.isEmpty ? nil : T("app \(app) · \(count)", "app \(app) · \(count)"), value: SystemStats.sizeText(all.memory),
                                   second: all.cpu.map(Self.percent) ?? "–", icon: showsTerminals ? .caretDown : .caretRight, stays: true) { [weak self] in self?.toggleTerminals() }
        guard showsTerminals else { return [.rows([whole])] }
        var rows = [whole, StatusCard.Row(T("The app alone", "Só o app"), value: app,
                                   second: others > 0 ? "–" : all.cpu.map { Self.percent(max($0 - cpuThere, 0)) } ?? "–", icon: .appWindow)]
        // One more than the list costs the same line as "1 more": show it.
        let shown = mine.count == Self.listed + 1 ? mine.count : Self.listed
        rows += mine.prefix(shown).map { each in
            .init(each.terminal.name, value: SystemStats.sizeText(each.memory), second: each.cpu.map(Self.percent) ?? "–", icon: .terminal, action: each.terminal.open)
        }
        let rest = mine.dropFirst(shown)
        if !rest.isEmpty {
            rows.append(.init(T("\(rest.count) more terminals", "mais \(rest.count) terminais"), value: SystemStats.sizeText(rest.map(\.memory).reduce(0, +)),
                              second: Self.percent(rest.compactMap(\.cpu).reduce(0, +)), icon: .terminal))
        }
        if others > 0 { rows.append(.init(T("Other Cadex processes", "Outros processos do Cadex"), value: SystemStats.sizeText(others), second: "–", icon: .appWindow)) }
        return [.rows(rows)]
    }

    func toggleTerminals() {
        showsTerminals.toggle()
        onChange()
    }
}
