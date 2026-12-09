import XCTest
@testable import MangaCore

final class DownloadPlannerTests: XCTestCase {
    /// Capítulos 1...6 en orden de lectura; el ID es "c1"..."c6".
    private let chapters = (1...6).map { Chapter(id: "c\($0)", mangaID: "m1", number: Double($0)) }

    private func ids(_ list: [Chapter]) -> [String] { list.map(\.id) }

    func testPendingSkipsDownloadedAndQueued() {
        let result = DownloadPlanner.pending(in: chapters, excluding: ["c2", "c4"])
        XCTAssertEqual(ids(result), ["c1", "c3", "c5", "c6"])
    }

    func testPendingUnreadOnlyAndLimit() {
        let result = DownloadPlanner.pending(
            in: chapters,
            excluding: ["c4"],
            readIDs: ["c1", "c2"],
            unreadOnly: true,
            limit: 2
        )
        XCTAssertEqual(ids(result), ["c3", "c5"])
    }

    func testPendingIgnoresReadWhenNotUnreadOnly() {
        let result = DownloadPlanner.pending(in: chapters, excluding: [], readIDs: ["c1"], limit: 2)
        XCTAssertEqual(ids(result), ["c1", "c2"])
    }

    func testPendingZeroLimitIsEmpty() {
        XCTAssertTrue(DownloadPlanner.pending(in: chapters, excluding: [], limit: 0).isEmpty)
    }

    func testFromChapterTakesItAndTheNewerOnes() {
        let result = DownloadPlanner.fromChapter("c4", in: chapters, excluding: ["c5"])
        XCTAssertEqual(ids(result), ["c4", "c6"])
    }

    func testFromUnknownChapterIsEmpty() {
        XCTAssertTrue(DownloadPlanner.fromChapter("zzz", in: chapters, excluding: []).isEmpty)
    }

    func testSelectedKeepsReadingOrder() {
        let result = DownloadPlanner.selected(["c5", "c1", "c3", "c9"], in: chapters, excluding: ["c3"])
        XCTAssertEqual(ids(result), ["c1", "c5"])
    }

    // MARK: - DownloadBatch

    func testBatchFractionCombinesFinishedAndInFlight() {
        var batch = DownloadBatch()
        batch.add(); batch.add(); batch.add(); batch.add()
        batch.complete()   // 1 de 4 terminado

        // Uno al 50 %, dos en cola: (1 + 0.5) / 4
        XCTAssertEqual(batch.fraction(inFlight: [0.5, 0, 0]), 0.375, accuracy: 0.0001)
        XCTAssertEqual(batch.remaining, 3)
        XCTAssertFalse(batch.isFinished)
    }

    func testBatchFinishesAndResets() {
        var batch = DownloadBatch()
        batch.add(); batch.add()
        batch.complete(); batch.complete()

        XCTAssertTrue(batch.isFinished)
        XCTAssertEqual(batch.fraction(inFlight: []), 1, accuracy: 0.0001)

        batch.reset()
        XCTAssertFalse(batch.isFinished)
        XCTAssertEqual(batch.fraction(inFlight: []), 0)
    }

    func testBatchGrowsWhenMoreChaptersAreQueued() {
        var batch = DownloadBatch()
        batch.add()
        batch.complete()
        batch.add()   // se encola otro mientras la tanda sigue viva
        XCTAssertEqual(batch.total, 2)
        XCTAssertEqual(batch.fraction(inFlight: [0]), 0.5, accuracy: 0.0001)
    }

    func testSummaryTexts() {
        var empty = DownloadBatch()
        empty.add(); empty.complete(.cancelled)
        XCTAssertNil(empty.summary)

        var one = DownloadBatch()
        one.add(); one.complete()
        XCTAssertEqual(one.summary, "Se descargó 1 capítulo")

        var many = DownloadBatch()
        for _ in 0..<3 { many.add(); many.complete() }
        XCTAssertEqual(many.summary, "Se descargaron 3 capítulos")

        var failedOnly = DownloadBatch()
        failedOnly.add(); failedOnly.add()
        failedOnly.complete(.failed); failedOnly.complete(.failed)
        XCTAssertEqual(failedOnly.summary, "No se pudo descargar 2 capítulos")

        var mixed = DownloadBatch()
        for _ in 0..<3 { mixed.add() }
        mixed.complete(); mixed.complete(); mixed.complete(.failed)
        XCTAssertEqual(mixed.summary, "Se descargaron 2 capítulos y 1 falló")
    }

    func testResetClearsCounters() {
        var batch = DownloadBatch()
        batch.add(); batch.complete(.failed)
        batch.reset()
        XCTAssertEqual(batch.failed, 0)
        XCTAssertNil(batch.summary)
    }

    func testBatchCompleteNeverExceedsTotalAndFractionIsClamped() {
        var batch = DownloadBatch()
        batch.add()
        batch.complete(); batch.complete()
        XCTAssertEqual(batch.finished, 1)
        XCTAssertEqual(batch.fraction(inFlight: [5]), 1, accuracy: 0.0001)
    }
}
