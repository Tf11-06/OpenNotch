import XCTest
@testable import NotchCore

final class LyricsTests: XCTestCase {
    let sample = """
    [ti:Song]
    [ar:Artist]
    [00:01.50] First line
    [00:05.00]
    [00:08.25][01:10.00] Chorus
    [00:12:50] Colon centiseconds
    """
    func testParsesTimesTagsAndRepeats() {
        let lines = Lyrics.parse(sample)
        XCTAssertEqual(lines.map(\.text), ["First line", "", "Chorus", "Colon centiseconds", "Chorus"])
        XCTAssertEqual(lines.map(\.time), [1.5, 5.0, 8.25, 12.5, 70.0])
    }
    func testOffsetShiftsEveryLine() {
        let lines = Lyrics.parse("[offset:+500]\n[00:10.00] Hello")
        XCTAssertEqual(lines.first?.time ?? 0, 9.5, accuracy: 1e-9)
    }
    func testFollowsThePlaybackPosition() {
        let lines = Lyrics.parse(sample)
        XCTAssertNil(Lyrics.currentIndex(in: lines, at: 0.5))
        XCTAssertEqual(Lyrics.window(in: lines, at: 0.5).next, "First line")
        XCTAssertEqual(Lyrics.window(in: lines, at: 2).current, "First line")
        XCTAssertEqual(Lyrics.window(in: lines, at: 2).next, "Chorus", "skips the empty gap line")
        XCTAssertEqual(Lyrics.window(in: lines, at: 6).current, "", "an instrumental gap shows nothing")
        XCTAssertEqual(Lyrics.window(in: lines, at: 100).current, "Chorus")
        XCTAssertNil(Lyrics.window(in: lines, at: 100).next)
        XCTAssertTrue(Lyrics.parse("").isEmpty)
    }
    func testLookupSendsOnlyTrackDetails() throws {
        let url = try XCTUnwrap(Lyrics.lookupURL(title: "A & B", artist: "Me", album: "", duration: 200.4))
        XCTAssertEqual(url.host, "lrclib.net")
        XCTAssertEqual(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.count, 4)
        XCTAssertTrue(url.absoluteString.contains("A%20%26%20B"))
        XCTAssertNil(Lyrics.lookupURL(title: "", artist: "Me", album: "", duration: 200))
        XCTAssertNil(Lyrics.lookupURL(title: "T", artist: "Me", album: "", duration: 0))
    }
}
