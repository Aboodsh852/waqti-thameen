import XCTest
@testable import Waqti

final class ReadingStateTests: XCTestCase {
    @MainActor private func withStore(_ test: (Store, UserDefaults) throws -> Void) throws {
        let suite = "WaqtiTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let s = Store(defaults: defaults, offline: true)
        s.passed = { 1440 } // the tests also run just after midnight
        defer {
            s.flush()
            defaults.removePersistentDomain(forName: suite)
        }
        try test(s, defaults)
    }

    @MainActor func testProgressAndHighlightsSurviveRelaunch() async throws {
        try withStore { store, defaults in
            let book = Book(id: "txt-first", title: "اختبار")
            let place = Spot(page: 5, paragraph: 3, offset: 19)
            store.setPosition(book, spot: place, count: 50, vowels: 1)
            store.toggleMark(book, page: 5)
            let id = store.quote(book, spot: place, place: "ص ٦", text: "فقرة", color: 0, start: 19, end: 23)
            store.thought(id, text: "فكرة")
            let second = store.quote(book, spot: place, place: "ص ٦", text: "فقرة", color: 2, start: 19, end: 23)
            XCTAssertEqual(id, second)
            XCTAssertEqual(store.data.int("qt-" + store.day), 1)
            store.note(book, "ملاحظاتي")
            store.toggleRack("دراسات", book: book)
            store.flush()
            let loaded = Store(defaults: defaults, offline: true)
            XCTAssertEqual(loaded.current, book)
            XCTAssertEqual(loaded.readerSpot(book, vowels: 1), place)
            XCTAssertEqual(loaded.readerSpot(book, vowels: 0), Spot(page: 5, paragraph: 3))
            XCTAssertEqual(loaded.progress(book), 0.12, accuracy: 0.0001)
            XCTAssertEqual(loaded.markers(book), [5])
            XCTAssertEqual(loaded.quotes.first?.thought, "فكرة")
            XCTAssertEqual(loaded.quotes.first?.color, 2)
            XCTAssertEqual(loaded.racks.first?.books, [book.id])
            XCTAssertEqual(loaded.data.str("note-" + book.id), "ملاحظاتي")
        }
    }

    @MainActor func testReviewSpacingAndReset() async throws {
        try withStore { s, _ in
            let id = s.quote(Book(id: "txt-sample", title: "كتاب"), spot: Spot(page: 0), place: "ص ١", text: "فائدة", color: 1)
            XCTAssertEqual(s.quotes.first?.nextReview, Day.shift(s.day, 1))
            for days in [3, 7, 16, 35, 90, 90] {
                s.reviewed(id, kept: true)
                XCTAssertEqual(s.quotes.first?.nextReview, Day.shift(s.day, days))
            }
            s.reviewed(id, kept: false)
            XCTAssertEqual(s.quotes.first?.level, 0)
            XCTAssertEqual(s.quotes.first?.nextReview, Day.shift(s.day, 1))
            s.dropQuote(id)
            XCTAssertTrue(s.quotes.isEmpty)
        }
    }

    @MainActor func testReadingSessionDeduplicatesPagesAndAwards() async throws {
        try withStore { store, _ in
            let b = Book(id: "sh-6387", title: "الفقه الأبسط")
            store.set("goal", 5)
            store.beginReading(b)
            for _ in 0..<300 { store.tick(b) }
            store.turned(b, page: 1, words: 240)
            store.turned(b, page: 1, words: 240)
            store.endReading(b)
            store.endReading(b)
            XCTAssertEqual(store.minutes, 5)
            XCTAssertEqual(store.data.int("goals"), 1)
            XCTAssertEqual(store.pages(on: store.day), 1)
            XCTAssertEqual(store.harvest?.words, 240)
            XCTAssertTrue(store.harvest?.goalHit == true)
            store.claim(0)
            store.claim(0)
            XCTAssertEqual(store.grains, 15)
            XCTAssertEqual(store.data.int("quests"), 1)
        }
    }

    /// A longer highlight takes in the ones under it, but never one with a thought written about it.
    @MainActor func testHighlightsMeltIntoALongerOne() async throws {
        try withStore { s, _ in
            let book = Book(id: "txt-ink", title: "حبر")
            let leaf = Leaf.local("في أول السطر كلام طويل يُظلَّل بعضه ثم كله\nوسطر بعده", page: 0)
            @MainActor func ink(_ from: Int, _ to: Int, _ color: Int) -> String {
                let c = PassageSelection(leaf: leaf, paragraph: 0, range: NSRange(location: from, length: to - from))
                return s.quote(book, spot: c.spot, place: "", text: c.text, color: color, start: from, end: to, fragments: c.fragments)
            }
            let one = ink(3, 12, 0), two = ink(13, 22, 3)
            XCTAssertEqual(s.quotes.first?.color, 3)
            s.thought(two, text: "أعود إليها")
            _ = ink(0, 30, 1)
            XCTAssertEqual(Set(s.quotes.map(\.id)).contains(one), false)
            XCTAssertEqual(Set(s.quotes.map(\.id)).contains(two), true)
            XCTAssertEqual(s.quotes(under: PassageSelection(leaf: leaf, paragraph: 0, range: NSRange(location: 14, length: 3)), in: book).count, 2)
            let long = String(repeating: "كلمة ", count: 300).trimmed
            s.quote(book, spot: Spot(page: 3), place: "", text: long, color: 0, start: 0, end: long.utf16.count)
            XCTAssertEqual(s.quotes.first?.text, long)
        }
    }

    /// The time is not lengthened by setting the clock, by forgetting it, or by midnight.
    @MainActor func testTimeIsCountedHonestly() async throws {
        let start = Date(timeIntervalSinceReferenceDate: 1000), wall = start.addingTimeInterval(86_400)
        var r = FocusRecord(target: 15, held: 60, started: start, begun: true); r.mark = 500; r.boot = "a"
        XCTAssertEqual(r.resumed(now: wall, device: 800, run: "a"), 360) // the time of day was moved on by a day: it changes nothing
        XCTAssertEqual(r.resumed(now: wall, device: 20, run: "b"), 900) // started again: no more than the chosen measure
        r.target = 0
        XCTAssertEqual(r.resumed(now: wall, device: 20, run: "b"), 3600)
        XCTAssertGreaterThan(DeviceClock.now(), 0)
        try withStore { s, defaults in
            s.passed = { 10 }
            s.log(30, show: false)
            XCTAssertEqual(s.minutes, 10)
            XCTAssertEqual(s.data.int("min-" + Day.shift(s.day, -1)), 20)
            s.log(5, show: false) // nothing is left of the day, and yesterday still has room
            XCTAssertEqual(s.minutes, 10)
            let clock = FocusClock(defaults: defaults, notify: false)
            defaults.set(try JSONEncoder().encode(FocusRecord(target: 15, held: 2400, begun: true)), forKey: "focus-guest")
            clock.restore(owner: "guest")
            XCTAssertTrue(clock.forgotten)
            s.passed = { 1440 }
            clock.finish(in: s, show: false, most: clock.allowed)
            XCTAssertEqual(s.minutes, 25)
        }
    }

    @MainActor func testTimerReceiptAndSplitRounds() async throws {
        try withStore { s, defaults in
            s.log(12, show: false, receipt: "same")
            s.log(12, show: false, receipt: "same")
            XCTAssertEqual(s.minutes, 12)
            let saved = FocusRecord(target: 5, rounds: 2, held: 300, begun: true)
            defaults.set(try JSONEncoder().encode(saved), forKey: "focus-guest")
            let clock = FocusClock(defaults: defaults, notify: false)
            clock.restore(owner: "guest")
            XCTAssertTrue(clock.face().canBreak)
            clock.finish(in: s, takeBreak: true)
            XCTAssertEqual(s.minutes, 17)
            XCTAssertEqual(clock.record.completed, 1)
            XCTAssertGreaterThan(clock.face().rest, 0)
            clock.reset()
            XCTAssertFalse(clock.hasSession)
            XCTAssertEqual(clock.face().rest, 0)
        }
    }

    @MainActor func testAndroidBackupRoundTripAndValidation() async throws {
        try withStore { s, _ in
            s.log(25, show: false)
            s.set("preserve-foreign-key", "نسخة قديمة")
            let backup = try s.export()
            let restored = try Store.backup(from: backup)
            XCTAssertEqual(restored.int("min-" + s.day), 25)
            XCTAssertEqual(restored.str("preserve-foreign-key"), "نسخة قديمة")
            XCTAssertNil(restored["token"])
            XCTAssertThrowsError(try Store.backup(from: Data("{}".utf8)))
            XCTAssertThrowsError(try Store.backup(from: Data(#"{"app":"waqti","data":{"custom":[{"id":"../../bad"}]}}"#.utf8)))
            XCTAssertThrowsError(try Store.backup(from: Data(repeating: 0, count: 4_000_001)))
        }
    }

    @MainActor func testInvalidBackupsLeaveExistingLibraryUntouched() async throws {
        try withStore { s, _ in
            s.log(31, show: false)
            let broken: [JSON] = [
                [:], ["custom": "not a collection"], ["quotes": [1, 2]], ["racks": [["n": "كتب", "b": ["../book"]]]],
                ["custom": [["id": "txt-same", "title": "أ"], ["id": "txt-same", "title": "ب"]]],
                ["quotes": [["b": "sh-1", "i": "a", "p": -1, "q": 0, "x": "نص"]]],
                ["spot-sh-5": 12], ["last": 5], ["min-2026-05-31": -1]
            ]
            for invalid in broken {
                let input: JSON = ["app": "waqti", "data": invalid]
                XCTAssertThrowsError(try Store.backup(from: input.encoded()))
                XCTAssertEqual(s.minutes, 31)
            }
            XCTAssertTrue(ShelfSnapshot.valid([:]))
        }
    }

    @MainActor func testCrossParagraphQuoteRoundTripsAsOneEntry() async throws {
        try withStore { store, _ in
            let pieces = [
                QuoteFragment(page: 0, paragraph: 2, start: 3, end: 6, text: "علم"),
                QuoteFragment(page: 1, paragraph: 0, start: 0, end: 4, text: "نافع")
            ]
            let book = Book(id: "txt-local", title: "مقتطف")
            store.quote(book, spot: Spot(page: 0, paragraph: 2, offset: 3), place: "ص ١",
                        text: "علم\nنافع", color: 1, start: 3, end: 6, fragments: pieces)
            let saved = try Store.backup(from: store.export())
            let items = saved.rows("quotes")
            XCTAssertEqual(items.count, 1)
            let first = try XCTUnwrap(items.first)
            XCTAssertEqual(first.str("x"), "علم\nنافع")
            XCTAssertEqual(first.int("p"), 0)
            XCTAssertEqual(ReadingQuote(first).fragments, pieces)
        }
    }

    @MainActor func testOverlappingSelectionsDoNotOverwriteNotesOrLeakAfterRestore() async throws {
        try withStore { store, _ in
            let book = Book(id: "txt-overlap", title: "وقت للقراءة")
            let spot = Spot(page: 0)
            let first = QuoteFragment(page: 0, paragraph: 0, start: 0, end: 3, text: "علم")
            let second = QuoteFragment(page: 0, paragraph: 1, start: 0, end: 4, text: "نافع")
            let short = store.quote(book, spot: spot, place: "ص ١", text: "علم", color: 0,
                                    start: 0, end: 3, fragments: [first])
            store.thought(short, text: "فكرتي")
            let original = try Store.backup(from: store.export())
            let longer = store.quote(book, spot: spot, place: "ص ١", text: "علم\nنافع", color: 2,
                                     start: 0, end: 3, fragments: [first, second])
            XCTAssertNotEqual(short, longer)
            XCTAssertEqual(store.quotes.count, 2)
            XCTAssertEqual(store.quotes.first(where: { $0.id == short })?.thought, "فكرتي")
            XCTAssertEqual(store.quotes.first(where: { $0.id == longer })?.thought, "")
            let recolored = store.quote(book, spot: spot, place: "ص ١", text: "علم\nنافع", color: 1,
                                        start: 0, end: 3, fragments: [first, second])
            XCTAssertEqual(longer, recolored)
            XCTAssertEqual(store.quotes.first?.color, 1)
            store.save(Book(id: "txt-another", title: "تجربة"))
            XCTAssertEqual(store.books.count, 2)
            store.restore(original)
            XCTAssertEqual(store.books.map(\.id), [book.id])
            XCTAssertEqual(store.quotes.map(\.id), [short])
        }
    }

    func testTrimmedMultiParagraphQuoteStopsHighlightAtStoredBoundary() throws {
        let input = [
            QuoteFragment(page: 1, paragraph: 0, start: 0, end: 3, text: "علم"),
            QuoteFragment(page: 1, paragraph: 1, start: 7, end: 11, text: "نافع")
        ]
        let partial = QuoteFragment.decode(input.map(\.metadata), text: "علم\nنا")
        XCTAssertEqual(partial.count, 2)
        XCTAssertEqual(partial.last?.text, "نا")
        XCTAssertEqual(partial.last?.end, 9)
    }

    func testLockScreenUsesExtraTimeAfterACompletedGoal() {
        guard #available(iOS 16.2, *) else { return }
        let start = Date(timeIntervalSinceReferenceDate: 1_000_000)
        let end = start.addingTimeInterval(1500)
        let state = SessionAttributes.ContentState(start: start, end: end, countdown: true,
                                                   resting: false, overtime: false, paused: nil, round: 1, rounds: 2)
        XCTAssertEqual(state.displayed(stale: false), state)
        let extra = state.displayed(stale: true)
        XCTAssertTrue(extra.overtime)
        XCTAssertFalse(extra.countdown)
        XCTAssertEqual(extra.start, end)
        XCTAssertEqual(extra.end.timeIntervalSince(start), 21_600)
        let rest = SessionAttributes.ContentState(start: start, end: start.addingTimeInterval(300),
                                                  countdown: true, resting: true, overtime: false, paused: nil,
                                                  round: 2, rounds: 2)
        XCTAssertEqual(rest.displayed(stale: true).label, "انتهت الاستراحة")
        XCTAssertEqual(rest.displayed(stale: true).paused, "٠٠:٠٠")
    }

    func testDailyTotalsAndGrace() {
        let data: JSON = ["min-2025-12-29": 15, "min-2025-12-30": 20, "min-2026-01-01": 30, "pg-2026-01-01": 5,
                          "min-2025-13-50": 10, "min-a": 400]
        let totals = ReadingTotals(data, today: "2026-01-01")
        XCTAssertEqual(totals.minutes, 65)
        XCTAssertEqual(totals.days, 3)
        XCTAssertEqual(totals.streak, 3)
        XCTAssertEqual(totals.pages, 5)
        XCTAssertEqual(totals.best, 30)
        XCTAssertTrue(totals.graceUsed)
    }

    func testClockFitsShortPortraitAndLandscapeWithMeasuredButtons() {
        let sizes = [
            CGSize(width: 320, height: 520), CGSize(width: 375, height: 647),
            CGSize(width: 393, height: 765), CGSize(width: 680, height: 320),
            CGSize(width: 840, height: 375), CGSize(width: 1024, height: 720),
            CGSize(width: 375, height: 960)
        ]
        for size in sizes {
            let short = size.height < 735
            let caption: CGFloat = size.height < 400 ? 102 : short ? 132 : 154
            let controls: CGFloat = short ? 202 : 245
            let clock = ClockLayout(size: size, accessible: false, calm: false, header: 44,
                                    caption: caption, controls: controls)
            XCTAssertTrue(clock.compact == short)
            XCTAssertGreaterThan(clock.diameter, 90)
            XCTAssertLessThanOrEqual(clock.diameter, clock.columnWidth)
            if clock.wide {
                XCTAssertLessThanOrEqual(2 * clock.columnWidth + 14, size.width)
                XCTAssertGreaterThanOrEqual(clock.middleHeight, controls)
            }
            let dialArea = clock.diameter + clock.gap + caption
            XCTAssertLessThanOrEqual(dialArea, clock.middleHeight)
            let total = 2 * clock.inset + 44 + clock.gap + clock.middleHeight +
                (clock.wide ? 0 : controls + clock.gap)
            XCTAssertLessThanOrEqual(total, size.height)
        }
    }

    func testClockReclaimsHiddenSpaceAndKeepsLargeTextInOneColumn() {
        let size = CGSize(width: 760, height: 354)
        let calm = ClockLayout(size: size, accessible: false, calm: true, header: 44, caption: 100, controls: 204)
        let enlarged = ClockLayout(size: size, accessible: true, calm: false, header: 70, caption: 154, controls: 281)
        XCTAssertFalse(calm.wide)
        XCTAssertFalse(enlarged.wide)
        XCTAssertEqual(calm.middleHeight, size.height - 2 * calm.inset)
        XCTAssertTrue(calm.diameter > enlarged.diameter)
        XCTAssertGreaterThanOrEqual(enlarged.diameter, 100)
    }

    func testClockBoundsAndReverseTime() {
        let start = Date(timeIntervalSince1970: 10_000)
        var record = FocusRecord(target: 500, rounds: 0, held: 15, started: start, restUntil: start.addingTimeInterval(90))
        record.sanitize()
        XCTAssertEqual(record.elapsed(at: start.addingTimeInterval(-600)), 15)
        XCTAssertEqual(record.elapsed(at: start.addingTimeInterval(60)), 75)
        XCTAssertEqual(record.elapsed(at: start.addingTimeInterval(86_400)), 21_600)
        XCTAssertNil(record.restUntil)
        XCTAssertEqual(record.target, 180)
        XCTAssertEqual(record.rounds, 1)
    }

    func testReadingPlanAndMarkerBounds() throws {
        let plan = try XCTUnwrap(ReadingPlan(["s": "2026-04-01", "t": 99, "d": 10]))
        XCTAssertEqual(plan.target(day: "2026-04-01", opened: 0), 10)
        XCTAssertEqual(plan.target(day: "2026-04-05", opened: 39), 49)
        XCTAssertEqual(plan.target(day: "2026-04-12", opened: 57), 99)
        XCTAssertEqual(plan.finish, "2026-04-10")
        XCTAssertNil(ReadingPlan(["s": "2026-02-29", "t": 5, "d": 1]))
    }
}
