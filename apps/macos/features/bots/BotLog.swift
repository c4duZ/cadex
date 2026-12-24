import Foundation

/// Reads the receiver's file from where it stopped, off the main thread. The receiver keeps 7 days by
/// swapping the whole file: a new one (or a shorter one) is read again from the start, and the board
/// made anew with it. Used from one queue.
final class BotLog: @unchecked Sendable {
    static let chunk = 256 * 1024
    /// A line past this is no event of the robot (it sends up to 60 kB): left out, never held.
    static let longest = 4 * 1024 * 1024

    let path: String
    private(set) var board = BotBoard()
    private var file: UInt64 = 0
    private var offset: UInt64 = 0
    private var partial = Data()
    private var skipping = false

    init(path: String) { self.path = path }

    /// True: something new came in. A file that is gone keeps what was read.
    func readNew() -> Bool {
        guard let handle = FileHandle(forReadingAtPath: path) else { return false }
        defer { try? handle.close() }
        var info = stat()
        guard fstat(handle.fileDescriptor, &info) == 0 else { return false }
        var changed = false
        if info.st_ino != file || UInt64(info.st_size) < offset {
            changed = offset > 0
            (board, file, offset, partial, skipping) = (BotBoard(), info.st_ino, 0, Data(), false)
        }
        try? handle.seek(toOffset: offset)
        while true {
            let more = autoreleasepool { () -> Bool in
                guard let piece = try? handle.read(upToCount: Self.chunk), !piece.isEmpty else { return false }
                offset += UInt64(piece.count)
                partial.append(piece)
                if takeLines() { changed = true }
                return true
            }
            if !more { break }
        }
        return changed
    }

    /// The whole lines in hand; what is left waits for its end.
    private func takeLines() -> Bool {
        var changed = false, start = 0
        let base = offset - UInt64(partial.count)
        for end in Self.newlines(in: partial) {
            let span = BotSpan(offset: base + UInt64(start), length: end - start)
            if skipping { skipping = false } else if let event = BotEvent(Data(partial[start..<end]), span: span), board.add(event) { changed = true }
            start = end + 1
        }
        if start > 0 { partial = Data(partial[start...]) }
        if partial.count > Self.longest { (partial, skipping) = (Data(), true) }
        return changed
    }

    /// By memchr: walking a Data byte by byte took 600 ms in 34 MB (AgentTranscript, 2026-10-21).
    private static func newlines(in data: Data) -> [Int] {
        data.withUnsafeBytes { raw -> [Int] in
            guard let base = raw.baseAddress else { return [] }
            var found: [Int] = [], at = 0
            while at < raw.count, let hit = memchr(base + at, 10, raw.count - at) {
                found.append(base.distance(to: UnsafeRawPointer(hit)))
                at = found[found.count - 1] + 1
            }
            return found
        }
    }

    /// A conversation's parts, read from where they are.
    static func conversation(_ spans: [BotSpan], in path: String) -> [BotPassage] {
        guard let handle = FileHandle(forReadingAtPath: path) else { return [] }
        defer { try? handle.close() }
        return spans.compactMap { span in
            autoreleasepool {
                guard (try? handle.seek(toOffset: span.offset)) != nil, let data = try? handle.read(upToCount: span.length) else { return nil }
                return BotEvent.passage(data)
            }
        }
    }
}
