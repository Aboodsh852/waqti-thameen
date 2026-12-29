import UserNotifications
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

    func testTheClockSaysItsMinutesInRightArabic() {
        func line(_ target: Int, _ seconds: Int) -> String {
            ClockFace(seconds: seconds, rest: 0, target: target, running: true, begun: true, completed: 0, rounds: 1).description
        }
        XCTAssertEqual(line(2, 5), "المتبقّي من دقيقتين")
        XCTAssertEqual(line(4, 5), "المتبقّي من ٤ دقائق")
        XCTAssertEqual(line(25, 5), "المتبقّي من ٢٥ دقيقة")
        XCTAssertEqual(line(4, 260), "وقت إضافي بعد ٤ دقائق")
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

    /// What would be told if the app were never opened again. The days are found as iOS finds them.
    private func told(_ plan: [Reminder], from now: Date, days: Int, _ calendar: Calendar) -> [(at: Date, words: Reminder.Words)] {
        let end = calendar.date(byAdding: .day, value: days, to: now) ?? now
        var all = [(at: Date, words: Reminder.Words)]()
        for item in plan {
            var last = now
            while let next = calendar.nextDate(after: last, matching: item.when, matchingPolicy: .nextTime), next < end {
                all.append((at: next, words: item.words))
                if !item.repeats { break }
                last = next
            }
        }
        return all.sorted { $0.at < $1.at }
    }

    /// Three in the afternoon of 28 December 2026 in Berlin, where the clocks are moved twice a year.
    private func afternoon() throws -> (now: Date, calendar: Calendar) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/Berlin"))
        return (try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 15))), calendar)
    }

    func testReminderComesOnceADayHoweverLongTheAppStaysClosed() throws {
        let (now, calendar) = try afternoon()
        let plan = Reminder.plan(now: now, calendar: calendar, at: 1200, goal: 20, done: 0, streaks: [], book: "صيد الخاطر")
        let days = told(plan, from: now, days: 400, calendar)
        XCTAssertEqual(days.count, 400)
        XCTAssertEqual(Set(days.map { calendar.startOfDay(for: $0.at) }).count, 400)
        XCTAssertTrue(days.allSatisfy { calendar.component(.hour, from: $0.at) == 20 && calendar.component(.minute, from: $0.at) == 0 })
        XCTAssertTrue(Reminder.plan(now: now, calendar: calendar, at: -1, goal: 20, done: 0, streaks: [9, 9, 9], book: "").isEmpty)
    }

    func testNothingIsSaidOnADayWhoseGoalIsDone() throws {
        let (now, calendar) = try afternoon()
        let plan = Reminder.plan(now: now, calendar: calendar, at: 1200, goal: 20, done: 20, streaks: [6, 6, 6], book: "صيد الخاطر")
        XCTAssertLessThan(plan.count, 60) // iOS keeps 64 at most, and the clock needs one of them
        XCTAssertEqual(Set(plan.map(\.id)).count, plan.count)
        let days = told(plan, from: now, days: 57, calendar)
        XCTAssertEqual(days.count, 56) // every day of the eight weeks but today
        XCTAssertEqual(Set(days.map { calendar.startOfDay(for: $0.at) }).count, 56)
        XCTAssertFalse(days.contains { calendar.isDate($0.at, inSameDayAs: now) })
        XCTAssertGreaterThan(told(plan, from: now, days: 365, calendar).count, 200) // later still it is not forgotten
        // the goal was reached after the hour: the notice of today has come, and nothing of the days after it is lost
        let late = now.addingTimeInterval(6 * 3600)
        let next = told(Reminder.plan(now: late, calendar: calendar, at: 1200, goal: 20, done: 20, streaks: [3, 3, 3], book: ""), from: late, days: 30, calendar)
        XCTAssertEqual(next.count, 30)
    }

    func testEveryReminderIsTrueOnItsOwnDay() throws {
        let (now, calendar) = try afternoon()
        let usual = Reminder.Words(left: 20, book: "صيد الخاطر"), run = Reminder.Words(left: 20, streak: 6, book: "صيد الخاطر")
        func said(done: Int, streaks: [Int]) -> [Reminder.Words] {
            told(Reminder.plan(now: now, calendar: calendar, at: 1200, goal: 20, done: done, streaks: streaks, book: "صيد الخاطر"),
                 from: now, days: 5, calendar).map { $0.words }
        }
        // what is left of today is said today only
        XCTAssertEqual(said(done: 12, streaks: [6, 6, 6]), [Reminder.Words(left: 8, begun: true, book: "صيد الخاطر"), run, run, usual, usual])
        XCTAssertEqual(said(done: 0, streaks: [6, 6, 0]), [run, run, usual, usual, usual])
        XCTAssertEqual(said(done: 20, streaks: [6, 6, 6]), [run, run, usual, usual])
    }

    /// The days in a row of a notice are those that the app itself would count on its day, the day of grace among them.
    func testDaysInARowOfAReminderAreTheOnesTheAppCounts() throws {
        let noon = Day.calendar.date(bySettingHour: 12, minute: 0, second: 0, of: Date()), now = try XCTUnwrap(noon), today = Day.key(now)
        for (first, times) in [2, 2, 1].enumerated() { // read today too, or until yesterday, or with a day missed since
            var shelf: JSON = [:]
            for back in first...(first + 5) { shelf["min-" + Day.shift(today, -back)] = 12 }
            let plan = Reminder.plan(now: now, calendar: Day.calendar, at: 1200, goal: 20, done: shelf.int("min-" + today),
                                     streaks: Reminder.streaks(shelf, from: today), book: "")
            let claims = told(plan, from: now, days: 20, Day.calendar).filter { $0.words.title.hasPrefix("تتابعك") }
            XCTAssertEqual(claims.count, times)
            for claim in claims {
                XCTAssertEqual(ReadingTotals(shelf, today: Day.key(claim.at)).streak, 6)
                XCTAssertEqual(claim.words.title, "تتابعك ٦ أيام، أكمله اليوم")
            }
        }
    }

    /// The same words as on Android (Outside.kt).
    func testWordsOfTheNotices() {
        XCTAssertEqual([1, 5, 11, 20].map { Reminder.Words(left: $0, begun: true, book: "أ").body },
                       ["بقي دقيقة مع «أ»", "بقي ٥ دقائق مع «أ»", "بقي ١١ دقيقة مع «أ»", "بقي ٢٠ دقيقة مع «أ»"])
        XCTAssertEqual(Reminder.Words(left: 5, book: "").body, "٥ دقائق تكفي لتبدأ كتابًا")
        XCTAssertEqual(Reminder.Words(left: 5, begun: true, book: "").body, "بقي من وِردك ٥ دقائق")
        XCTAssertEqual([1, 2, 5, 12, 100].map { Reminder.Words(left: 20, streak: $0, book: "").title },
                       ["حان وِردك", "تتابعك يومان، أكمله اليوم", "تتابعك ٥ أيام، أكمله اليوم", "تتابعك ١٢ يومًا، أكمله اليوم", "تتابعك ١٠٠ يوم، أكمله اليوم"])
        XCTAssertEqual(Reminder.Words(left: 8, begun: true, streak: 6, book: "").title, "أكمل وِردك اليوم")
        func end(rest: Int = 0, completed: Int, rounds: Int) -> String {
            Reminder.Words(ending: ClockFace(seconds: 0, rest: rest, target: 25, running: rest == 0, begun: true, completed: completed, rounds: rounds)).title
        }
        XCTAssertEqual(end(completed: 0, rounds: 1), "أتممت جلستك")
        XCTAssertEqual(end(completed: 0, rounds: 3), "أتممت الجولة ١ من ٣")
        XCTAssertEqual(end(completed: 2, rounds: 3), "أتممت جلستك")
        XCTAssertEqual(end(rest: 300, completed: 1, rounds: 3), "حان وقت العودة للكتاب")
    }

    @MainActor func testNobodyIsRemindedInTheMiddleOfASession() async throws {
        let (now, calendar) = try afternoon()
        func today(reading: Date?) -> Int {
            told(Reminder.plan(now: now, calendar: calendar, at: 1200, goal: 20, done: 0, streaks: [], book: "", reading: reading), from: now, days: 1, calendar).count
        }
        XCTAssertEqual(today(reading: nil), 1)
        XCTAssertEqual(today(reading: now.addingTimeInterval(3600)), 1) // over long before the hour
        XCTAssertEqual(today(reading: now.addingTimeInterval(5.5 * 3600)), 0)
        try withStore { _, defaults in
            let clock = FocusClock(defaults: defaults, notify: false)
            clock.configure(minutes: 25, rounds: 2)
            XCTAssertNil(clock.until)
            clock.start()
            XCTAssertEqual(try XCTUnwrap(clock.until).timeIntervalSinceNow, 2100, accuracy: 3)
            clock.pause()
            XCTAssertNil(clock.until)
        }
    }

    /// The system is asked for the hour by itself, so it goes with the reader to another country. Only a date names its calendar.
    func testRequestsKeepTheirHourAndTheirPlace() throws {
        let now = Date()
        for item in Reminder.plan(now: now, calendar: Day.calendar, at: 1200, goal: 20, done: 20, streaks: [3, 3, 3], book: "صيد الخاطر") {
            let request = item.request
            XCTAssertEqual(request.identifier, item.id)
            XCTAssertEqual(request.content.userInfo["open"] as? String, "read")
            XCTAssertFalse(request.content.threadIdentifier.isEmpty)
            XCTAssertNil(item.when.timeZone)
            let trigger = try XCTUnwrap(request.trigger as? UNCalendarNotificationTrigger)
            XCTAssertEqual(trigger.repeats, item.repeats)
            if item.when.year != nil { XCTAssertEqual(trigger.dateComponents.calendar?.identifier, .gregorian) }
            let next = try XCTUnwrap(trigger.nextTriggerDate(), item.id)
            XCTAssertGreaterThan(next, now)
            XCTAssertEqual(Day.calendar.component(.hour, from: next), 20)
        }
    }

    func testANoticeThatComesWhileTheAppIsOpen() {
        XCTAssertEqual(Reminder.shown("focus", front: true, clock: true, reading: true), []) // the clock itself says so, and rings
        XCTAssertEqual(Reminder.shown("focus", front: true, clock: false, reading: true), [.banner, .list])
        XCTAssertEqual(Reminder.shown("read", front: true, clock: false, reading: true), [])
        XCTAssertEqual(Reminder.shown("read", front: true, clock: false, reading: false), [.banner, .list, .sound])
        XCTAssertEqual(Reminder.shown("focus", front: false, clock: true, reading: true), [.banner, .list, .sound])
    }

    @MainActor func testAReminderOpensTheBookAndPreviewsSaveNoHour() async throws {
        try withStore { s, _ in
            let book = Book(id: "txt-one", title: "كتاب")
            s.setPosition(book, spot: Spot(page: 2), count: 9)
            s.harvest = Harvest(book: book, seconds: 600, pages: 3, words: 0, earned: 10, goalHit: false)
            s.visit("read")
            XCTAssertNil(s.harvest)
            XCTAssertEqual(s.path, [.read(ReadingRequest(book: book))])
            let before = Reminders.dailyValue
            Reminders.setDaily(before == 615 ? 616 : 615, store: s)
            XCTAssertEqual(Reminders.dailyValue, before)
        }
    }
}

/// The notification centre of the system itself takes the notices and brings them, in their time and with their words.
/// A quiet leave is enough for its list, and nobody has to touch a question for it. With the app closed: BellTests.
@MainActor final class NoticeTests: XCTestCase {
    private struct Missing: Error {}
    private let center = UNUserNotificationCenter.current()

    private func leave() async throws {
        guard try await center.requestAuthorization(options: [.alert, .sound, .provisional]) else { throw XCTSkip("the system gives no leave here") }
        clear()
    }

    private func clear() {
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
    }

    /// what came, and how many seconds after its time
    private func brought(_ id: String, due: Date) async throws -> (content: UNNotificationContent, late: TimeInterval) {
        while Date() < due.addingTimeInterval(40) {
            if let told = await center.deliveredNotifications().first(where: { $0.request.identifier == id }) {
                return (told.request.content, told.date.timeIntervalSince(due))
            }
            try await Task.sleep(nanoseconds: 500_000_000)
        }
        throw Missing()
    }

    func testTheSystemKeepsTheWholePlanAndBringsTheFirst() async throws {
        try await leave()
        defer { clear() }
        let calendar = Day.calendar
        let due = try XCTUnwrap(calendar.nextDate(after: Date().addingTimeInterval(12), matching: DateComponents(second: 0), matchingPolicy: .nextTime))
        try XCTSkipUnless(calendar.isDate(due, inSameDayAs: Date()), "a minute before midnight")
        let at = calendar.component(.hour, from: due) * 60 + calendar.component(.minute, from: due)
        let plan = Reminder.plan(now: Date(), calendar: calendar, at: at, goal: 20, done: 5, streaks: [3, 3, 0], book: "صيد الخاطر")
        for item in plan { try await center.add(item.request) }
        let held = await center.pendingNotificationRequests()
        XCTAssertEqual(Set(held.map(\.identifier)), Set(plan.map(\.id)), "the system has dropped a day")
        let next = held.compactMap { ($0.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() }.min()
        XCTAssertEqual(try XCTUnwrap(next).timeIntervalSince(due), 0, accuracy: 1)
        let told = try await brought(plan[0].id, due: due)
        XCTAssertEqual(told.content.title, "أكمل وِردك اليوم")
        XCTAssertEqual(told.content.body, "بقي ١٥ دقيقة مع «صيد الخاطر»")
        XCTAssertEqual(told.content.userInfo["open"] as? String, "read")
        XCTAssertEqual(told.late, 0, accuracy: 3)
    }

    func testTheEndOfASessionIsBroughtInItsTime() async throws {
        try await leave()
        defer { clear() }
        let due = Date().addingTimeInterval(8)
        let words = Reminder.Words(left: 8, book: "صيد الخاطر")
        let request = Reminders.request(words, due: due)
        try await center.add(request)
        let told = try await brought(request.identifier, due: due)
        XCTAssertEqual(told.content.title, words.title)
        XCTAssertEqual(told.content.userInfo["open"] as? String, "focus")
        XCTAssertEqual(told.late, 0, accuracy: 3)
    }
}
