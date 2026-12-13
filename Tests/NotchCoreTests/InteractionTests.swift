import XCTest
@testable import NotchCore

final class InteractionTests: XCTestCase {
    func testPassingThroughTriggerDoesNotOpen() {
        var intent = HoverIntent()
        XCTAssertNil(intent.update(time: 0, inTrigger: true, inExpandedRegion: false, expanded: false, automaticOpening: true, holdOpen: false))
        XCTAssertNil(intent.update(time: 0.08, inTrigger: false, inExpandedRegion: false, expanded: false, automaticOpening: true, holdOpen: false))
        XCTAssertNil(intent.update(time: 1, inTrigger: true, inExpandedRegion: false, expanded: false, automaticOpening: true, holdOpen: false))
        XCTAssertEqual(intent.update(time: 1.2, inTrigger: true, inExpandedRegion: false, expanded: false, automaticOpening: true, holdOpen: false), true)
    }
    func testCrossingDockBridgeCancelsClose() {
        var intent = HoverIntent()
        XCTAssertNil(intent.update(time: 0, inTrigger: false, inExpandedRegion: false, expanded: true, automaticOpening: true, holdOpen: false))
        XCTAssertNil(intent.update(time: 0.2, inTrigger: false, inExpandedRegion: true, expanded: true, automaticOpening: true, holdOpen: false))
        XCTAssertNil(intent.update(time: 0.6, inTrigger: false, inExpandedRegion: false, expanded: true, automaticOpening: true, holdOpen: false))
        XCTAssertEqual(intent.update(time: 1, inTrigger: false, inExpandedRegion: false, expanded: true, automaticOpening: true, holdOpen: false), false)
    }
    func testMenuAndEditingKeepPanelOpen() {
        var intent = HoverIntent()
        for tick in 0..<20 {
            XCTAssertNil(intent.update(time: Double(tick), inTrigger: false, inExpandedRegion: false, expanded: true, automaticOpening: true, holdOpen: true))
        }
        XCTAssertNil(intent.update(time: 20, inTrigger: false, inExpandedRegion: false, expanded: true, automaticOpening: true, holdOpen: false))
        XCTAssertEqual(intent.update(time: 20.5, inTrigger: false, inExpandedRegion: false, expanded: true, automaticOpening: true, holdOpen: false), false)
    }
    func testEscapeSuppressesReopeningUntilPointerLeaves() {
        var intent = HoverIntent(); intent.suppressUntilExit()
        XCTAssertNil(intent.update(time: 0, inTrigger: true, inExpandedRegion: true, expanded: false, automaticOpening: true, holdOpen: false))
        XCTAssertNil(intent.update(time: 5, inTrigger: true, inExpandedRegion: true, expanded: false, automaticOpening: true, holdOpen: false))
        XCTAssertNil(intent.update(time: 6, inTrigger: false, inExpandedRegion: false, expanded: false, automaticOpening: true, holdOpen: false))
        XCTAssertNil(intent.update(time: 7, inTrigger: true, inExpandedRegion: false, expanded: false, automaticOpening: true, holdOpen: false))
        XCTAssertEqual(intent.update(time: 7.2, inTrigger: true, inExpandedRegion: false, expanded: false, automaticOpening: true, holdOpen: false), true)
    }
    func testHoverCanBeDisabledWithoutDisablingDismissal() {
        var intent = HoverIntent()
        XCTAssertNil(intent.update(time: 0, inTrigger: true, inExpandedRegion: false, expanded: false, automaticOpening: false, holdOpen: false))
        XCTAssertNil(intent.update(time: 10, inTrigger: true, inExpandedRegion: false, expanded: false, automaticOpening: false, holdOpen: false))
        XCTAssertNil(intent.update(time: 11, inTrigger: false, inExpandedRegion: false, expanded: true, automaticOpening: false, holdOpen: false))
        XCTAssertEqual(intent.update(time: 12, inTrigger: false, inExpandedRegion: false, expanded: true, automaticOpening: false, holdOpen: false), false)
    }
    func testPlaybackClockStopsAtTrackEnd() {
        let time = Date()
        let clock = MediaProgress(duration: 180, position: 179, playing: true, sampledAt: time)
        XCTAssertEqual(clock.elapsed(at: time.addingTimeInterval(5)), 180)
    }
    func testPausedPlaybackDoesNotDrift() {
        let time = Date()
        let clock = MediaProgress(duration: 180, position: 50, playing: false, sampledAt: time)
        XCTAssertEqual(clock.elapsed(at: time.addingTimeInterval(500)), 50)
    }
    func testMalformedPlaybackCannotCrashNumericUI() {
        let clock = MediaProgress(duration: .infinity, position: .nan, playing: true, sampledAt: Date())
        XCTAssertEqual(clock.elapsed(at: Date()), 0)
    }
    func testOlderSavedStateKeepsNotesAfterNewOptionalFields() throws {
        var old = SavedState(); old.notes = [Note(title: "Keep this", body: "Existing text")]
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as? [String: Any])
        var preferences = try XCTUnwrap(json["preferences"] as? [String: Any])
        preferences.removeValue(forKey: "weatherPlace"); json["preferences"] = preferences
        let restored = try JSONDecoder().decode(SavedState.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(restored.notes.first?.body, "Existing text")
        XCTAssertNil(restored.notes.first?.deletedAt)
        XCTAssertNil(restored.preferences.weatherPlace)
    }
}

final class ExplicitOpenTests: XCTestCase {
    func testKeyboardOpenStaysOpenUntilPointerVisitsAndLeaves() {
        var intent = HoverIntent()
        intent.openedWithoutPointer()
        // Pointer elsewhere for a long time: stays open.
        XCTAssertNil(intent.update(time: 0, inTrigger: false, inExpandedRegion: false, expanded: true, automaticOpening: true, holdOpen: false))
        XCTAssertNil(intent.update(time: 5, inTrigger: false, inExpandedRegion: false, expanded: true, automaticOpening: true, holdOpen: false))
        // Pointer visits, then leaves: normal hover-leave close applies.
        XCTAssertNil(intent.update(time: 6, inTrigger: false, inExpandedRegion: true, expanded: true, automaticOpening: true, holdOpen: false))
        XCTAssertNil(intent.update(time: 7, inTrigger: false, inExpandedRegion: false, expanded: true, automaticOpening: true, holdOpen: false))
        XCTAssertEqual(intent.update(time: 7.4, inTrigger: false, inExpandedRegion: false, expanded: true, automaticOpening: true, holdOpen: false), false)
    }
    func testClickOutsideDeactivationIgnoresLeaving() {
        var intent = HoverIntent()
        XCTAssertNil(intent.update(time: 0, inTrigger: false, inExpandedRegion: false, expanded: true, automaticOpening: true, holdOpen: false, closeOnLeave: false))
        XCTAssertNil(intent.update(time: 5, inTrigger: false, inExpandedRegion: false, expanded: true, automaticOpening: true, holdOpen: false, closeOnLeave: false))
        XCTAssertNil(intent.update(time: 5.1, inTrigger: false, inExpandedRegion: false, expanded: true, automaticOpening: true, holdOpen: false))
        XCTAssertEqual(intent.update(time: 5.5, inTrigger: false, inExpandedRegion: false, expanded: true, automaticOpening: true, holdOpen: false), false)
    }
    func testHoverDelayOptions() {
        var intent = HoverIntent()
        XCTAssertEqual(intent.update(time: 0, inTrigger: true, inExpandedRegion: true, expanded: false, automaticOpening: true, holdOpen: false, openDelay: HoverDelay.instant.seconds), true)
        intent = HoverIntent()
        XCTAssertNil(intent.update(time: 0, inTrigger: true, inExpandedRegion: true, expanded: false, automaticOpening: true, holdOpen: false, openDelay: HoverDelay.long.seconds))
        XCTAssertNil(intent.update(time: 0.2, inTrigger: true, inExpandedRegion: true, expanded: false, automaticOpening: true, holdOpen: false, openDelay: HoverDelay.long.seconds))
        XCTAssertEqual(intent.update(time: 0.36, inTrigger: true, inExpandedRegion: true, expanded: false, automaticOpening: true, holdOpen: false, openDelay: HoverDelay.long.seconds), true)
        XCTAssertLessThan(OpenAnimation.snappy.spring.response, OpenAnimation.smooth.spring.response)
        XCTAssertGreaterThan(OpenAnimation.bouncy.settle, OpenAnimation.bouncy.spring.response)
    }
    func testCollapsedActivityRotation() {
        let order = ActivityRotation.normalized([.media, .timer])
        XCTAssertEqual(order.count, CollapsedActivity.allCases.count)
        XCTAssertEqual(ActivityRotation.pick(available: [.media, .timer], order: order, time: 0, interval: 5), .media)
        XCTAssertEqual(ActivityRotation.pick(available: [.media, .timer], order: order, time: 5.1, interval: 5), .timer)
        XCTAssertEqual(ActivityRotation.pick(available: [.media, .timer], order: order, time: 10.2, interval: 5), .media)
        XCTAssertEqual(ActivityRotation.pick(available: [.media, .timer, .approval], order: order, time: 5.1, interval: 5), .approval)
        XCTAssertEqual(ActivityRotation.pick(available: [.media, .device], order: order, time: 0, interval: 5), .device)
        XCTAssertNil(ActivityRotation.pick(available: [], order: order, time: 0, interval: 5))
    }
    func testDropTilesKeepOrderAndNeverEmpty() {
        XCTAssertEqual(DropTile.visible(nil), DropTile.defaultOrder)
        XCTAssertEqual(DropTile.visible([.zip, .shelf, .zip]), [.zip, .shelf])
        XCTAssertEqual(DropTile.visible([]), [.shelf])
    }
    func testSnapZoneHitTesting() {
        // 860 pt wide panel at x = 100 with the 30 pt side inset: inner 800, 4 tiles of 194 with 8 pt gaps.
        let inset = NotchLayout.sideInset
        XCTAssertEqual(SnapZoneHit.index(pointerX: 100 + inset + 5, panelMinX: 100, panelWidth: 860, count: 4), 0)
        XCTAssertEqual(SnapZoneHit.index(pointerX: 100 + inset + 202 + 10, panelMinX: 100, panelWidth: 860, count: 4), 1)
        XCTAssertNil(SnapZoneHit.index(pointerX: 100 + inset + 197, panelMinX: 100, panelWidth: 860, count: 4)) // in a gap
        XCTAssertEqual(SnapZoneHit.index(pointerX: 100 + inset + 799, panelMinX: 100, panelWidth: 860, count: 4), 3)
        XCTAssertNil(SnapZoneHit.index(pointerX: 50, panelMinX: 100, panelWidth: 856, count: 4))
        XCTAssertNil(SnapZoneHit.index(pointerX: 500, panelMinX: 100, panelWidth: 856, count: 0))
    }
    func testToPDFRoutesEachFileType() {
        func route(_ ext: String, pdf: Bool = false, image: Bool = false, text: Bool = false, installed: Set<PDFExporter> = []) -> PDFRoute? {
            PDFRoute.of(extension: ext, isPDF: pdf, isImage: image, isText: text, installed: { installed.contains($0) })
        }
        let all = Set(PDFExporter.allCases)
        XCTAssertNil(route("pdf", pdf: true), "a PDF is left alone")
        XCTAssertNil(route("PDF"), "even when its type is unknown")
        XCTAssertEqual(route("heic", image: true), .image)
        XCTAssertEqual(route("PPTX", installed: all), .exporter(.powerPoint), "extensions match in any case")
        XCTAssertEqual(route("docx", installed: all), .exporter(.word))
        XCTAssertEqual(route("xlsm", installed: all), .exporter(.excel))
        XCTAssertEqual(route("pages", installed: all), .exporter(.pages))
        XCTAssertEqual(route("numbers", installed: all), .exporter(.numbers))
        XCTAssertEqual(route("key", installed: all), .exporter(.keynote))
        XCTAssertEqual(route("docx"), .richText, "Word files fall back to AppKit when Word is missing")
        XCTAssertNil(route("pptx"), "PowerPoint files need PowerPoint")
        XCTAssertNil(route("xlsx", installed: [.word]), "another Office app doesn't stand in for Excel")
        XCTAssertEqual(route("rtf"), .richText)
        XCTAssertEqual(route("html"), .richText)
        XCTAssertEqual(route("md"), .plain)
        XCTAssertEqual(route("swift"), .plain)
        XCTAssertEqual(route("strings", text: true), .plain, "any text type renders as plain text")
        XCTAssertNil(route("zip"))
        XCTAssertNil(route(""))
    }
    private func hover(_ intent: inout HoverIntent, at time: TimeInterval, inTrigger: Bool = true, delay: TimeInterval) -> Bool? {
        intent.update(time: time, inTrigger: inTrigger, inExpandedRegion: inTrigger, expanded: false, automaticOpening: true, holdOpen: false, openDelay: delay)
    }
    func testLeavingBeforeALongDelayCancelsIt() {
        var intent = HoverIntent()
        XCTAssertNil(hover(&intent, at: 0, delay: 1.5))
        XCTAssertNil(hover(&intent, at: 1.4, delay: 1.5))
        XCTAssertNil(hover(&intent, at: 1.45, inTrigger: false, delay: 1.5))
        XCTAssertFalse(intent.timing, "nothing left counting down")
        XCTAssertNil(hover(&intent, at: 1.6, delay: 1.5), "coming back starts over")
        XCTAssertNil(hover(&intent, at: 3.0, delay: 1.5))
        XCTAssertEqual(hover(&intent, at: 3.1, delay: 1.5), true)
    }
    func testRepeatedSkimsNeverAddUpToAnOpen() {
        var intent = HoverIntent()
        for pass in 0..<10 {
            let start = Double(pass)
            XCTAssertNil(hover(&intent, at: start, delay: 0.6))
            XCTAssertNil(hover(&intent, at: start + 0.5, delay: 0.6))
            XCTAssertNil(hover(&intent, at: start + 0.55, inTrigger: false, delay: 0.6))
        }
    }
    func testCustomHoverDelayIsClampedAndFallsBackToThePreset() {
        XCTAssertEqual(HoverDelay.resolved(custom: 0.6, preset: .short), 0.6)
        XCTAssertEqual(HoverDelay.resolved(custom: 0, preset: .long), 0)
        XCTAssertEqual(HoverDelay.resolved(custom: -1, preset: nil), 0)
        XCTAssertEqual(HoverDelay.resolved(custom: 9, preset: nil), 1)
        XCTAssertEqual(HoverDelay.resolved(custom: nil, preset: .long), 0.35)
        XCTAssertEqual(HoverDelay.resolved(custom: nil, preset: nil), 0.14)
        XCTAssertEqual(HoverDelay.resolved(custom: .nan, preset: .short), 0.07)
        XCTAssertEqual(HoverDelay.resolved(custom: .infinity, preset: nil), 0.14)
    }
}
