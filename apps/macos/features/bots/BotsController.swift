import Foundation

/// The robot's sessions, one reader for the app (docs/spec/bots.md): the receiver's file is read only
/// while someone watches (the sidebar's list, a bot's page), and then only what it grew.
@MainActor
public final class BotsController {
    public static let shared = BotsController(path: ProcessInfo.processInfo.environment["CADEX_BOTS_LOG"]
        ?? NSHomeDirectory() + "/Library/Logs/esteira-ao-vivo.jsonl")

    public private(set) var board = BotBoard()
    /// The file was read at least once since someone began to watch.
    public private(set) var isRead = false
    /// What the owner took off the sidebar before its 5 minutes, by session, with the end it had. Not
    /// saved: opened again, Cadex would drop those lines by then anyway.
    private(set) var cleared: [String: Date] = [:]
    public let path: String
    private let log: BotLog
    private let queue = DispatchQueue(label: "cadex.bots.log", qos: .utility)
    private var watchers: [UUID: @MainActor () -> Void] = [:]
    private var source: DispatchSourceFileSystemObject?
    private var retry: Timer?
    private var reading = false
    private var again = false

    init(path: String) {
        self.path = path
        log = BotLog(path: path)
    }

    /// `changed` runs on the main thread after each read that brought something.
    public func watch(_ changed: @escaping @MainActor () -> Void) -> UUID {
        let id = UUID()
        watchers[id] = changed
        if watchers.count == 1 { follow() }
        return id
    }

    public func stop(_ id: UUID) {
        watchers[id] = nil
        guard watchers.isEmpty else { return }
        source?.cancel()
        source = nil
        retry?.invalidate()
        retry = nil
    }

    /// The sidebar's lines now, without the ones the owner took off.
    public func groups(_ now: Date) -> [BotGroup] { board.groups(now, cleared: cleared) }

    /// Takes sessions that ended off the sidebar; the bot's page and ⌘K keep them. Returns how many.
    @discardableResult
    public func clear(session: String? = nil, bot: String? = nil, now: Date = Date()) -> Int {
        let gone = finished(now).filter { (session == nil || $0.id == session) && (bot == nil || $0.bot == bot) }
        guard !gone.isEmpty else { return 0 }
        cleared = cleared.filter { now.timeIntervalSince($0.value) < BotSession.lingers }
        for one in gone { cleared[one.id] = one.ended }
        watchers.values.forEach { $0() }
        return gone.count
    }

    /// The lines of sessions that ended and are still on the sidebar.
    func finished(_ now: Date) -> [BotSession] { groups(now).flatMap(\.sessions).filter { $0.ended != nil } }

    var isWatching: Bool { source != nil || retry != nil }

    /// The conversation of a session, read off the main thread from where its lines are.
    public func conversation(_ spans: [BotSpan], then done: @escaping @MainActor ([BotPassage]) -> Void) {
        let path = self.path
        queue.async {
            let passages = BotLog.conversation(spans, in: path)
            DispatchQueue.main.async { MainActor.assumeIsolated { done(passages) } }
        }
    }

    /// The kernel says when the file grows; swapped or gone, the new one is followed.
    private func follow() {
        source?.cancel()
        source = nil
        retry?.invalidate()
        retry = nil
        guard !watchers.isEmpty else { return }
        read()
        let descriptor = open(path, O_EVTONLY)
        guard descriptor >= 0 else {
            // No receiver yet: looked for again now and then, only while someone watches.
            let timer = Timer(timeInterval: 30, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.follow() } }
            RunLoop.main.add(timer, forMode: .common)
            retry = timer
            return
        }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: [.extend, .write, .delete, .rename], queue: .main)
        source.setEventHandler { [weak self, weak source] in
            MainActor.assumeIsolated {
                guard let self, let source else { return }
                if source.data.isDisjoint(with: [.delete, .rename]) { self.read() } else { self.follow() }
            }
        }
        source.setCancelHandler { close(descriptor) }
        source.resume()
        self.source = source
    }

    /// One read at a time; what comes meanwhile is one more after it.
    private func read() {
        guard !reading else { again = true; return }
        reading = true
        let log = self.log
        queue.async { [weak self] in
            let changed = log.readNew()
            let board = changed ? log.board : nil
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.reading = false
                    let first = !self.isRead
                    self.isRead = true
                    if let board { self.board = board }
                    if board != nil || first { self.watchers.values.forEach { $0() } }
                    if self.again { self.again = false; self.read() }
                }
            }
        }
    }
}
