import Foundation

/// Something the bot did, with its place in time.
struct BotActivity: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case working, done, needs, failed
        /// From the last session's end to the report.
        case wait
        /// A question answered: a moment.
        case answer
        /// The report whose word never came.
        case missing
    }

    let id: String
    let target: BotTarget?
    let name: String
    let rest: String
    let start: Date
    /// nil: it still runs.
    let end: Date?
    let kind: Kind
    var isSession: Bool { switch kind { case .working, .done, .needs, .failed: true; default: false } }
}

/// What a click opens.
enum BotTarget: Equatable, Sendable {
    case session(String)
    case reply(String)
}

extension BotBoard {
    /// All the bot did in the days the file keeps, the oldest first. An event's date is another
    /// machine's: one out of those days would stretch the page, and is left out.
    func activities(of bot: String, now: Date) -> [BotActivity] {
        let rounds = self.rounds(of: bot, now: now)
        var found: [BotActivity] = []
        for (index, round) in rounds.enumerated() {
            found += round.sessions.map { Self.activity($0, now: now) }
            for reply in round.replies {
                guard reply.isReport else {
                    found.append(BotActivity(id: reply.id, target: .reply(reply.id), name: reply.ask, rest: "", start: reply.at, end: reply.at, kind: .answer))
                    continue
                }
                let wait = round.gap?.duration ?? 0
                // A wait of hours is told in words: drawn, it would be a page of nothing.
                let start = wait < 3600 ? reply.at.addingTimeInterval(-wait) : reply.at
                let rest = [BotWords.clock(reply.at), wait >= BotLate.from ? BotWords.long(wait) : ""].filter { !$0.isEmpty }.joined(separator: " · ")
                found.append(BotActivity(id: reply.id, target: .reply(reply.id), name: "Relatório", rest: rest, start: start, end: reply.at, kind: .wait))
            }
            if let last = round.lacksReport(now, later: rounds.prefix(index).contains { $0.delivered != nil }) {
                found.append(BotActivity(id: round.id + " missing", target: nil, name: "Sem relatório", rest: "", start: last, end: last, kind: .missing))
            }
        }
        let first = now.addingTimeInterval(-8 * 86_400), last = now.addingTimeInterval(3600)
        return found.filter { $0.start >= first && $0.start <= last }.sorted { ($0.start, $0.id) < ($1.start, $1.id) }
    }

    private static func activity(_ session: BotSession, now: Date) -> BotActivity {
        let running = session.isRunning(now)
        let end = running ? nil : min(session.ended ?? session.lastStepAt, session.started.addingTimeInterval(BotSession.ceiling))
        let kind: BotActivity.Kind = switch session.state { case .running: running ? .working : .done; case .needs: .needs; case .done: .done; case .failed: .failed }
        let rest = session.parts.dropFirst() + [BotWords.long((end ?? now).timeIntervalSince(session.started))]
        return BotActivity(id: session.run, target: .session(session.id), name: session.parts.first ?? "", rest: rest.joined(separator: " · "),
                           start: session.started, end: end, kind: kind)
    }
}

/// The timeline laid out (docs/spec/bots.md): stretches of work side by side, each with its real
/// hours inside, and the idle time between them only a mark (the owner, 2026-12-25: "não precisa ser
/// uma linha tão constante"). Pure: points in, points out.
struct BotStrip: Equatable, Sendable {
    struct Bar: Equatable, Sendable {
        let activity: BotActivity
        let x: Double, width: Double
        let row: Int
        /// The words under it, which are never cut.
        let label: Double
    }
    struct Band: Equatable, Sendable { let x: Double, width: Double, count: Int }
    struct Tick: Equatable, Sendable { let x: Double, at: Date }
    struct Block: Equatable, Sendable {
        let title: String
        let from: Date, to: Date
        let x: Double
        var width: Double
        let bars: [Bar]
        /// Where two or more sessions ran together.
        let bands: [Band]
        let ticks: [Tick]
        /// The hour it is, in a stretch that still goes.
        let now: Double?
    }
    struct Gap: Equatable, Sendable { let x: Double, words: String }

    /// The measures, in points.
    struct Scale: Equatable, Sendable {
        var minute = 22.0, gap = 92.0, side = 20.0, least = 5.0, space = 8.0
    }

    /// Idle for less than this is the same stretch.
    static let apart: TimeInterval = 20 * 60
    static let tick: TimeInterval = 5 * 60

    private(set) var blocks: [Block] = []
    private(set) var gaps: [Gap] = []
    private(set) var width = 0.0
    private(set) var rows = 0

    /// `measure`: the width of a bar's words (the name, the rest) and of a title (the title, nil).
    init(_ activities: [BotActivity], now: Date, scale: Scale = Scale(), measure: (String, String?) -> Double) {
        var x = scale.side, before: Date?
        for group in Self.stretches(activities, now: now) {
            let from = group[0].start, to = group.map { $0.end ?? now }.max() ?? from
            if let before {
                gaps.append(Gap(x: x, words: BotWords.idle(from.timeIntervalSince(before))))
                x += scale.gap
            }
            before = to
            func place(_ date: Date) -> Double { max(0, date.timeIntervalSince(from)) / 60 * scale.minute }
            let runs = group.contains { $0.end == nil }
            let title = BotWords.stretch(from, to, runs: runs)
            let bars = Self.bars(group, now: now, scale: scale, place: place, measure: measure)
            rows = max(rows, (bars.map(\.row).max() ?? 0) + 1)
            var ticks: [Tick] = []
            var at = Date(timeIntervalSinceReferenceDate: (from.timeIntervalSinceReferenceDate / Self.tick).rounded(.up) * Self.tick)
            while at <= to {
                ticks.append(Tick(x: place(at), at: at))
                at += Self.tick
            }
            let ends = bars.map { $0.x + max($0.width, $0.label) } + [measure(title, nil)]
            let block = Block(title: title, from: from, to: to, x: x, width: (ends.max() ?? 0) + scale.space, bars: bars,
                              bands: Self.bands(group, now: now, place: place), ticks: ticks, now: runs ? place(now) : nil)
            blocks.append(block)
            x += block.width
        }
        width = x + scale.side
    }

    static func stretches(_ activities: [BotActivity], now: Date) -> [[BotActivity]] {
        var groups: [[BotActivity]] = [], end = Date.distantPast
        for one in activities {
            let own = one.end ?? now
            if groups.isEmpty || one.start.timeIntervalSince(end) >= apart {
                groups.append([one])
                end = own
            } else {
                groups[groups.count - 1].append(one)
                end = max(end, own)
            }
        }
        return groups
    }

    /// Each in the first row free of the bar and of the words before it.
    private static func bars(_ group: [BotActivity], now: Date, scale: Scale, place: (Date) -> Double, measure: (String, String?) -> Double) -> [Bar] {
        var ends: [Double] = []
        return group.map { one in
            let x = place(one.start), width = max(scale.least, place(one.end ?? now) - x), label = measure(one.name, one.rest)
            let row = ends.firstIndex { $0 <= x } ?? ends.count
            if row == ends.count { ends.append(0) }
            ends[row] = x + max(width, label) + scale.space
            return Bar(activity: one, x: x, width: width, row: row, label: label)
        }
    }

    private static func bands(_ group: [BotActivity], now: Date, place: (Date) -> Double) -> [Band] {
        let events = group.filter(\.isSession).flatMap { [($0.start, 1), ($0.end ?? now, -1)] }.sorted { ($0.0, $0.1) < ($1.0, $1.1) }
        var bands: [Band] = [], count = 0, most = 0, since = Date.distantPast
        for (at, step) in events {
            let before = count
            count += step
            if before < 2, count >= 2 { (since, most) = (at, 0) }
            most = max(most, count)
            if before >= 2, count < 2, at > since { bands.append(Band(x: place(since), width: place(at) - place(since), count: most)) }
        }
        return bands
    }

    /// One of the last seven days, for the buttons over the timeline.
    struct Day: Equatable, Sendable {
        let title: String
        let sessions: Int
        /// The most urgent of its sessions, if any is: running, failed, needs.
        let mark: BotActivity.Kind?
        /// Its stretches.
        let blocks: Range<Int>
    }

    func days(_ now: Date, calendar: Calendar = .current) -> [Day] {
        (0..<7).reversed().map { back in
            let day = calendar.date(byAdding: .day, value: -back, to: now) ?? now
            let own = blocks.indices.filter { calendar.isDate(blocks[$0].from, inSameDayAs: day) }
            let sessions = own.flatMap { blocks[$0].bars.map(\.activity) }.filter(\.isSession)
            let mark = [BotActivity.Kind.working, .failed, .needs].first { kind in sessions.contains { $0.kind == kind } }
            return Day(title: BotWords.day(day, now: now), sessions: sessions.count, mark: mark, blocks: own.first.map { $0..<(own.last ?? $0) + 1 } ?? 0..<0)
        }
    }
}
