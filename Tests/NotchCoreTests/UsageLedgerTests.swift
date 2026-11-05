import XCTest
@testable import NotchCore

final class UsageLedgerTests: XCTestCase {
    /// The old per-sample recording, kept here as the reference the ledger must match.
    private func recordDirectly(_ samples: [(String, Double)], into usage: inout [UsageEntry], previous: inout String?) {
        for (id, elapsed) in samples {
            if let index = usage.firstIndex(where: { $0.bundleID == id }) {
                usage[index].seconds += elapsed
                if previous != id { usage[index].switches += 1 }
            } else { usage.append(UsageEntry(bundleID: id, name: id.uppercased(), seconds: elapsed, switches: 1)) }
            previous = id
        }
    }
    private func recordBatched(_ samples: [(String, Double)], into usage: inout [UsageEntry], previous: inout String?, mergeEvery: Int) {
        var ledger = UsageLedger()
        for (offset, (id, elapsed)) in samples.enumerated() {
            ledger.record(bundleID: id, name: id.uppercased(), elapsed: elapsed, switched: previous != id)
            previous = id
            if (offset + 1) % mergeEvery == 0 { ledger.merge(into: &usage) }
        }
        ledger.merge(into: &usage)
        XCTAssertTrue(ledger.isEmpty)
    }
    private func assertSame(_ a: [UsageEntry], _ b: [UsageEntry], file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(a.map(\.bundleID), b.map(\.bundleID), file: file, line: line)
        XCTAssertEqual(a.map(\.seconds), b.map(\.seconds), file: file, line: line)
        XCTAssertEqual(a.map(\.switches), b.map(\.switches), file: file, line: line)
        XCTAssertEqual(a.map(\.name), b.map(\.name), file: file, line: line)
    }

    func testBatchedMatchesPerSampleRecording() {
        let samples: [(String, Double)] = [("safari", 5), ("safari", 5), ("notes", 4), ("safari", 5), ("mail", 3), ("mail", 5), ("notes", 5), ("safari", 2)]
        for every in [1, 2, 3, 12] {
            var direct: [UsageEntry] = [UsageEntry(bundleID: "notes", name: "NOTES", seconds: 100, switches: 4)]
            var batched = direct
            var p1: String? = "notes", p2: String? = "notes"
            recordDirectly(samples, into: &direct, previous: &p1)
            recordBatched(samples, into: &batched, previous: &p2, mergeEvery: every)
            assertSame(direct, batched)
        }
    }
    /// A new app whose first sample isn't a switch (same app continuing after the day reset) still starts at one.
    func testNewAppWithoutSwitchStartsAtOne() {
        var direct: [UsageEntry] = [], batched: [UsageEntry] = []
        var p1: String? = "safari", p2: String? = "safari"
        let samples: [(String, Double)] = [("safari", 5), ("notes", 5), ("safari", 5)]
        recordDirectly(samples, into: &direct, previous: &p1)
        recordBatched(samples, into: &batched, previous: &p2, mergeEvery: 10)
        assertSame(direct, batched)
        XCTAssertEqual(batched.first?.switches, 2)
    }
    func testDiscardDropsPending() {
        var ledger = UsageLedger(); var usage: [UsageEntry] = []
        ledger.record(bundleID: "a", name: "A", elapsed: 5, switched: true)
        ledger.discard()
        XCTAssertTrue(ledger.isEmpty)
        ledger.merge(into: &usage)
        XCTAssertTrue(usage.isEmpty)
    }
}
