import XCTest
@testable import NotchCore

final class NoteMarkdownTests: XCTestCase {
    func apply(_ style: NoteMarkdown.Style, _ text: String, _ location: Int, _ length: Int = 0) -> String {
        let edit = NoteMarkdown.edit(style, in: text, selection: NSRange(location: location, length: length))
        return (text as NSString).replacingCharacters(in: edit.range, with: edit.text)
    }
    func testBoldWrapsAndUnwraps() {
        XCTAssertEqual(apply(.bold, "make this bold", 5, 4), "make **this** bold")
        XCTAssertEqual(apply(.bold, "make **this** bold", 7, 4), "make this bold")
        let caret = NoteMarkdown.edit(.bold, in: "hi ", selection: NSRange(location: 3, length: 0))
        XCTAssertEqual(caret.text, "****"); XCTAssertEqual(caret.selection, NSRange(location: 5, length: 0))
    }
    func testItalicDoesNotUnwrapBold() {
        XCTAssertEqual(apply(.italic, "**word**", 2, 4), "***word***")
        XCTAssertEqual(apply(.italic, "an *idea* here", 4, 4), "an idea here")
    }
    func testLineStylesToggleAndReplace() {
        XCTAssertEqual(apply(.bullet, "one\ntwo", 0, 7), "- one\n- two")
        XCTAssertEqual(apply(.bullet, "- one\n- two", 0, 11), "one\ntwo")
        XCTAssertEqual(apply(.checkbox, "- one", 0), "- [ ] one")
        XCTAssertEqual(apply(.checkbox, "- [x] done", 0), "done")
        XCTAssertEqual(apply(.heading, "# Title", 0), "Title")
        XCTAssertEqual(apply(.heading, "## Sub", 0), "# Sub")
        XCTAssertEqual(apply(.quote, "line\n", 0), "> line\n")
    }
    func testEditOnEmptyTextAndOutOfRangeSelection() {
        XCTAssertEqual(apply(.bullet, "", 0), "- ")   // starts a list on an empty document
        let edit = NoteMarkdown.edit(.bold, in: "ab", selection: NSRange(location: 99, length: 5))
        XCTAssertEqual(edit.range, NSRange(location: 2, length: 0))
    }
    func testBlocks() {
        let blocks = NoteMarkdown.blocks("# T\n\n\n- a\n- [x] b\n- [ ] c\n> q\n```\ncode\n```\ntext\n")
        XCTAssertEqual(blocks, [.heading(level: 1, text: "T"), .blank, .bullet(text: "a"), .checkbox(checked: true, text: "b", line: 4),
                                .checkbox(checked: false, text: "c", line: 5), .quote(text: "q"), .code(text: "code"), .paragraph(text: "text")])
    }
    func testToggleCheckbox() {
        XCTAssertEqual(NoteMarkdown.toggleCheckbox(in: "a\n- [ ] b", line: 1), "a\n- [x] b")
        XCTAssertEqual(NoteMarkdown.toggleCheckbox(in: "- [x] b", line: 0), "- [ ] b")
        XCTAssertEqual(NoteMarkdown.toggleCheckbox(in: "plain", line: 0), "plain")
        XCTAssertEqual(NoteMarkdown.toggleCheckbox(in: "x", line: 5), "x")
    }
    func testHTMLEscapesAndFormats() {
        let html = NoteMarkdown.html(title: "A <b> & B", body: "hello **you**\n- item")
        XCTAssertTrue(html.contains("<h1>A &lt;b&gt; &amp; B</h1>"))
        XCTAssertTrue(html.contains("hello <b>you</b>"))
        XCTAssertTrue(html.contains("<ul><li>item</li></ul>"))
        XCTAssertFalse(NoteMarkdown.html(title: "t", body: "<script>x</script>").contains("<script>"))
    }
}
