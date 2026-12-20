import CoreServices
import Foundation

/// The agents of every account on this Mac, read once for the whole app,
/// and only while something shows them (a project's page, the bell, the
/// board, the tree): with nobody watching there is no file
/// watched and no timer (the owner's rule for plan 17, 2026-10-21).
/// Watching is FSEvents on each account's sessions folder, with file events:
/// a folder-only watch missed Claude Code writing in place (proof of
/// concept, 2026-10-21); 6 events in 90 s cost 0.015% of a core.
@MainActor
public final class AgentsController {
    public static let shared = AgentsController()

    public private(set) var accounts: [AgentAccount] = []
    public private(set) var sessions: [AgentSession] = []
    /// Session files that did not read: another Claude Code version.
    public private(set) var unreadable = 0
    /// The session whose subagents show, and those subagents.
    public private(set) var openSession: String?
    public private(set) var subagents: [AgentSubagent] = []
    /// A continued session's origin subagents folders, by session id.
    private var originFolders: [String: [String]] = [:]
    /// The session id each `claude` process has now, by pid, as its hooks
    /// say (plan 19): right after /clear and --resume, which the registry
    /// file in sessions/ did not follow (plan 19, test of 2026-11-14).
    private var hookSessions: [Int32: String] = [:]

    /// A hook event from a session Cadex opened (AgentTools' socket): its
    /// SessionStart and the rest carry the id it runs under; SessionEnd ends it.
    public func noteHook(pid: Int32, event: String, sessionID: String?) {
        guard pid > 0 else { return }
        if event == "SessionEnd" { hookSessions[pid] = nil } else if let id = sessionID, !id.isEmpty { hookSessions[pid] = id }
        if !watchers.isEmpty { reload(accounts: false) }
    }

    /// The registry's sessions with the ids their hooks gave.
    func withHookIDs(_ sessions: [AgentSession]) -> [AgentSession] {
        sessions.map { session in
            guard let id = hookSessions[session.pid], id != session.id else { return session }
            var renamed = AgentSession(account: session.account, pid: session.pid, id: id, name: session.name,
                                       cwd: session.cwd, status: session.status, since: session.since)
            renamed.word = session.word
            renamed.job = session.job
            renamed.waitingFor = session.waitingFor
            return renamed
        }
    }
    /// agents.accountNames (folder → name) and agents.hiddenAccounts.
    public var names: [String: String] = [:] { didSet { if names != oldValue { reload(accounts: true) } } }
    public var hidden: Set<String> = [] { didSet { if hidden != oldValue { publish() } } }
    /// The accounts not hidden: Accounts' cards, the usage item.
    public var shownAccounts: [AgentAccount] { accounts.filter { !hidden.contains($0.dir) } }
    /// Every account of every provider (Claude Code and Codex), with the
    /// names given, hidden ones too: the Accounts tab.
    public func everyAccount() -> [AgentAccount] {
        // Kept 10 s: each .claude.json is ~120 KB, and the usage item, its
        // card and Accounts ask on every redraw; reading them each time made
        // the bar stutter while agents worked (owner, 2026-10-21).
        if let kept = keptAccounts, Date().timeIntervalSince(kept.at) < 10, kept.names == names, kept.home == home { return kept.list }
        let list = (AgentAccount.find(home: home) + CodexUsage.accounts(home: home)).map { account in
            guard let name = names[account.dir] else { return account }
            var renamed = AgentAccount(dir: account.dir, name: name, isDefault: account.isDefault)
            renamed.provider = account.provider
            return renamed
        }
        keptAccounts = (list, Date(), names, home)
        return list
    }
    private var keptAccounts: (list: [AgentAccount], at: Date, names: [String: String], home: String)?
    /// agents.sessions: off, nothing is read at all.
    public var isEnabled = true { didSet { if isEnabled != oldValue { restart() } } }
    /// The folder accounts are looked for in (tests use a temporary one).
    /// CADEX_PERF_HOME: `make perf`'s folder of test accounts and sessions.
    var home = ProcessInfo.processInfo.environment["CADEX_PERF_HOME"] ?? NSHomeDirectory()
    /// The home folder the accounts are found in (CADEX_PERF_HOME in perf).
    public var homeFolder: String { home }

    private var watchers: [UUID: () -> Void] = [:]
    private var stream: FSEventStreamRef?
    private var watchedPaths: [String] = []
    private var liveness: Timer?
    /// Background sessions (AgentBackground), read again only when a jobs/
    /// folder changes, at most every 5 s; the `claude` binary is looked up
    /// once (nil: none installed, no background reading at all).
    private var background: [AgentSession] = []
    private var lastBackgroundRead = Date.distantPast
    private var backgroundPending = false
    lazy var claude: String? = AgentBackground.claudePath(home: home)

    /// Sessions on other machines (plan 23): the app reads them over ssh
    /// only while a project's page is open (`onWatching`) and sets them here.
    public var remote: [AgentSession] = [] { didSet { if remote != oldValue { reload(accounts: false) } } }
    /// Told when the first project page opens (true) and the last closes (false):
    /// the notifier also watches this controller all the time, so being
    /// watched is not the page being looked at.
    public var onWatching: ((Bool) -> Void)?
    private var pagesShown = 0

    /// A project's page opened or closed (plan 30 D; it was the Agents page).
    public func pageShown(_ shown: Bool) {
        pagesShown = max(0, pagesShown + (shown ? 1 : -1))
        if shown, pagesShown == 1 { onWatching?(true) }
        if !shown, pagesShown == 0 { onWatching?(false) }
    }

    /// Whether anything is read now: false means no stream and no timer.
    var isRunning: Bool { stream != nil || liveness != nil }

    /// Starts reading for `changed` (now, and on every change); the token stops it.
    public func watch(_ changed: @escaping () -> Void) -> UUID {
        let id = UUID()
        watchers[id] = changed
        if watchers.count == 1 { restart() } else { changed() }
        return id
    }

    public func stop(_ id: UUID) {
        watchers[id] = nil
        if watchers.isEmpty { restart() }
    }

    /// Opens or closes a session's subagents (a click on it in the page).
    public func toggle(_ sessionID: String) {
        openSession = openSession == sessionID ? nil : sessionID
        reload(accounts: false)
    }

    /// How many work and how many wait for an answer: the status item, the dot.
    public var counts: (working: Int, waiting: Int) {
        (sessions.filter { $0.status == .working }.count, sessions.filter { $0.status == .waiting }.count)
    }

    private func restart() {
        stopWatching()
        guard isEnabled, !watchers.isEmpty else {
            accounts = []
            sessions = []
            subagents = []
            background = []
            publish()
            return
        }
        reload()
        readBackground()
        let timer = Timer(timeInterval: 10, repeats: true) { _ in MainActor.assumeIsolated { AgentsController.shared.reload() } }
        timer.tolerance = 2
        RunLoop.main.add(timer, forMode: .common)
        liveness = timer
    }

    /// Reads again: the live sessions, the open one's subagents, and the
    /// accounts when `accounts` (at start and on the 10 s check; each
    /// .claude.json is ~120 KB, too much to parse on every session event);
    /// watches the folders that matter now.
    func reload(accounts findAccounts: Bool = true) {
        guard isEnabled, !watchers.isEmpty else { return }
        if findAccounts || accounts.isEmpty {
            accounts = AgentAccount.find(home: home).map { account in
                names[account.dir].map { AgentAccount(dir: account.dir, name: $0, isDefault: account.isDefault) } ?? account
            }
        }
        var all: [AgentSession] = []
        var bad = 0
        for account in accounts {
            let read = AgentSession.read(account)
            all += read.sessions
            bad += read.unreadable
        }
        // A background session that runs also has a registry: keep that one.
        all = withHookIDs(all)
        // A pid whose process is gone takes its hook id with it (one whose
        // registry has not shown up yet stays).
        hookSessions = hookSessions.filter { kill($0.key, 0) == 0 }
        sessions = all + background.filter { job in !all.contains { $0.id == job.id } } + remote
        unreadable = bad
        if let open = openSession, let session = sessions.first(where: { $0.id == open }) {
            // Where a continued session came from never changes: read once per session.
            if originFolders[session.id] == nil { originFolders[session.id] = AgentSubagent.origins(of: session, accounts: accounts) }
            subagents = AgentSubagent.read(session, origins: originFolders[session.id] ?? [])
        } else {
            openSession = nil
            subagents = []
        }
        var paths = accounts.map { $0.dir + "/sessions" }
        if claude != nil { paths += accounts.map { $0.dir + "/jobs" } }
        if let open = openSession, let session = sessions.first(where: { $0.id == open }) { paths.append(AgentSubagent.folder(of: session)) }
        watchFolders(paths.filter { FileManager.default.fileExists(atPath: $0) })
        publish()
    }

    func publish() {
        for changed in watchers.values { changed() }
    }

    /// Reads the background sessions of every account off the main thread,
    /// then merges them in; a change while one read runs, or within 5 s of
    /// the last, waits for the next slot instead of starting another.
    func readBackground() {
        guard isEnabled, !watchers.isEmpty, let claude else { return }
        let wait = 5 - Date().timeIntervalSince(lastBackgroundRead)
        guard !backgroundPending else { return }
        backgroundPending = true
        let accounts = self.accounts
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + max(0, wait)) {
            // Only jobs that run now: a parked one is no open session (the
            // owner saw 110-day-old ones in folders long gone, 2026-11-14).
            // An account with none is not even asked. One session per job.
            let found = AgentBackground.distinct(accounts.flatMap { account -> [AgentSession] in
                let live = AgentBackground.liveJobs(account)
                guard !live.isEmpty else { return [] }
                return AgentBackground.read(account, claude: claude).filter { live.contains($0.job ?? "") }
            })
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    let controller = AgentsController.shared
                    controller.backgroundPending = false
                    controller.lastBackgroundRead = Date()
                    guard controller.isEnabled, !controller.watchers.isEmpty else { return }
                    controller.background = found
                    controller.reload(accounts: false)
                }
            }
        }
    }

    // MARK: FSEvents

    private func watchFolders(_ paths: [String]) {
        guard paths != watchedPaths || stream == nil else { return }
        if let stream { Self.end(stream) }
        stream = nil
        watchedPaths = paths
        guard !paths.isEmpty else { return }
        var context = FSEventStreamContext()
        let callback: FSEventStreamCallback = { _, _, count, paths, _, _ in
            // A change under an account's jobs/ is a background session: only
            // that runs `claude agents --json` (AgentBackground).
            let changed = (unsafeBitCast(paths, to: NSArray.self) as? [String]) ?? []
            let jobs = changed.prefix(count).contains { $0.contains("/jobs/") || $0.hasSuffix("/jobs") }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    AgentsController.shared.reload(accounts: false)
                    if jobs { AgentsController.shared.readBackground() }
                }
            }
        }
        let flags = FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagNoDefer | kFSEventStreamCreateFlagUseCFTypes)
        guard let stream = FSEventStreamCreate(nil, callback, &context, paths as CFArray,
                                               FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.3, flags) else { return }
        FSEventStreamSetDispatchQueue(stream, .main)
        FSEventStreamStart(stream)
        self.stream = stream
    }

    private func stopWatching() {
        if let stream { Self.end(stream) }
        stream = nil
        watchedPaths = []
        liveness?.invalidate()
        liveness = nil
    }

    private static func end(_ stream: FSEventStreamRef) {
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }
}
