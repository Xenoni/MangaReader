import Foundation

/// Decides which chapters to queue for download. Pure logic, no network or disk.
///
/// Every chapter list is in reading order (oldest first).
public enum DownloadPlanner {
    /// Chapters that can still be downloaded: neither downloaded nor already queued.
    /// - Parameters:
    ///   - unavailable: IDs of chapters to skip (downloaded or in progress).
    ///   - readIDs: read chapters; only used when `unreadOnly` is `true`.
    ///   - limit: maximum number of chapters to return (`nil` = all).
    public static func pending(
        in chapters: [Chapter],
        excluding unavailable: Set<String>,
        readIDs: Set<String> = [],
        unreadOnly: Bool = false,
        limit: Int? = nil
    ) -> [Chapter] {
        let result = chapters.filter { chapter in
            !unavailable.contains(chapter.id) && !(unreadOnly && readIDs.contains(chapter.id))
        }
        guard let limit else { return result }
        return Array(result.prefix(max(0, limit)))
    }

    /// Chapter `chapterID` and every later (newer) one that can be downloaded.
    /// Returns an empty list if the chapter isn't in `chapters`.
    public static func fromChapter(
        _ chapterID: String,
        in chapters: [Chapter],
        excluding unavailable: Set<String>
    ) -> [Chapter] {
        guard let start = chapters.firstIndex(where: { $0.id == chapterID }) else { return [] }
        return chapters[start...].filter { !unavailable.contains($0.id) }
    }

    /// From a selection of IDs, the chapters that can be downloaded, in reading order.
    public static func selected(
        _ ids: Set<String>,
        in chapters: [Chapter],
        excluding unavailable: Set<String>
    ) -> [Chapter] {
        chapters.filter { ids.contains($0.id) && !unavailable.contains($0.id) }
    }
}

/// Keeps count of a batch of downloads to compute a single overall progress.
/// A batch starts when the first chapter is queued and ends when none is left.
public struct DownloadBatch: Equatable, Sendable {
    /// How a chapter of the batch ended.
    public enum Outcome: Sendable {
        case succeeded, failed, cancelled
    }

    public private(set) var total = 0
    public private(set) var finished = 0
    public private(set) var succeeded = 0
    public private(set) var failed = 0

    public init() {}

    public var isFinished: Bool { total > 0 && finished >= total }
    public var remaining: Int { max(0, total - finished) }

    /// A chapter was queued.
    public mutating func add() {
        total += 1
    }

    /// A chapter finished, failed or was cancelled.
    public mutating func complete(_ outcome: Outcome = .succeeded) {
        guard finished < total else { return }
        finished += 1
        switch outcome {
        case .succeeded: succeeded += 1
        case .failed: failed += 1
        case .cancelled: break
        }
    }

    public mutating func reset() {
        total = 0
        finished = 0
        succeeded = 0
        failed = 0
    }

    /// Text for the end-of-batch notification, or `nil` if there is nothing to tell
    /// (for example, if everything was cancelled).
    public var summary: String? {
        switch (succeeded, failed) {
        case (0, 0):
            return nil
        case (let ok, 0):
            return ok == 1 ? L("1 chapter downloaded") : L("%ld chapters downloaded", ok)
        case (0, let bad):
            return bad == 1 ? L("Couldn't download 1 chapter") : L("Couldn't download %ld chapters", bad)
        case (let ok, let bad):
            return L("Downloaded: %ld · failed: %ld", ok, bad)
        }
    }

    /// Overall progress between 0 and 1.
    /// - Parameter inFlight: fraction (0...1) of each chapter still queued or downloading.
    public func fraction(inFlight: [Double]) -> Double {
        guard total > 0 else { return 0 }
        let partial = inFlight.reduce(0) { $0 + min(1, max(0, $1)) }
        return min(1, max(0, (Double(finished) + partial) / Double(total)))
    }
}
