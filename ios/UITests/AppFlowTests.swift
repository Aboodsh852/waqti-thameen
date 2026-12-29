import XCTest

final class AppFlowTests: XCTestCase {
    @MainActor private func launch(largeText: Bool = false, reader: Bool = false, answer: String = "", firstLook: Bool = false, admin: Bool = false, full: Bool = false, newcomer: Bool = false, place: Bool = false, offers: Bool = false) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["WAQTI_OFFLINE_TESTS"] = "1"
        if reader { app.launchEnvironment["WAQTI_READER_SAMPLE"] = "1" }
        if !answer.isEmpty { app.launchEnvironment["WAQTI_ANSWER_SAMPLE"] = answer }
        if firstLook { app.launchEnvironment["WAQTI_FIRST_LOOK"] = "1" }
        if admin { app.launchEnvironment["WAQTI_ADMIN_SAMPLE"] = "1" }
        if newcomer { app.launchEnvironment["WAQTI_INTRO_SAMPLE"] = "1" }
        if place { app.launchEnvironment["WAQTI_RAKWA_SAMPLE"] = "1" }
        if offers { app.launchEnvironment["WAQTI_OFFERS_SAMPLE"] = "1" }
        app.launchArguments = ["-AppleLanguages", "(ar)", "-AppleLocale", "ar_JO"]
        if largeText { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"] }
        if full { app.launchArguments += ["-focus.full", "YES"] } // the clock hides its buttons after a while, and a slow machine comes too late to touch one
        app.launch()
        let first = admin ? app.staticTexts["قرؤوا اليوم"] : newcomer ? app.buttons["intro.next"] : place ? app.buttons["الطريق إليها"] : offers ? app.staticTexts["كتب تناسبك"] : answer.isEmpty ? app.buttons[firstLook ? "reader.first" : reader ? "reader.next" : "dock.today"]
            : app.staticTexts[Self.told[answer] ?? "للاستئناس: من الفتاوى المعاصرة"]
        XCTAssertTrue(first.waitForExistence(timeout: 30))
        return app
    }

    /// A slow machine may not have drawn the button yet. Wait for it, then touch the place itself.
    @MainActor private func press(_ app: XCUIApplication, _ id: String, line: UInt = #line) {
        let button = app.buttons[id]
        XCTAssertTrue(button.waitForExistence(timeout: 40), id, line: line)
        button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    @MainActor private func keep(_ name: String) {
        Thread.sleep(forTimeInterval: 2.5)
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
    }

    /// Pictures of the real screens. They come back with the results.
    @MainActor func testGallery() {
        var app = launch()
        keep("01-today")
        app.swipeUp()
        keep("02-today-more")
        app.swipeUp()
        keep("02b-today-end")
        press(app, "dock.library")
        XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 30))
        keep("03-library")
        app.swipeUp()
        keep("04-library-more")
        press(app, "dock.ask")
        XCTAssertTrue(app.buttons["question.send"].waitForExistence(timeout: 30))
        keep("05-ask")
        app.buttons["معنى كلمة"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["ما معنى كلمة مغبون؟"].waitForExistence(timeout: 15))
        keep("05b-ask-start")
        app.terminate()
        app = launch()
        press(app, "dock.library")
        press(app, "choose.open")
        XCTAssertTrue(app.buttons["choose.another"].waitForExistence(timeout: 30))
        keep("05c-choose")
        press(app, "choose.another")
        keep("05d-choose-other")
        app.terminate()
        app = launch()
        press(app, "dock.account")
        keep("06-account")
        press(app, "account.journey")
        XCTAssertTrue(app.buttons["segment.1"].waitForExistence(timeout: 20))
        keep("06b-journey")
        press(app, "segment.1")
        keep("06c-medals")
        press(app, "segment.2")
        keep("06d-cabinet")
        app.terminate()
        app = launch()
        press(app, "dock.focus")
        XCTAssertTrue(app.buttons["focus.play"].waitForExistence(timeout: 30))
        keep("07-focus")
        press(app, "focus.studio")
        XCTAssertTrue(app.buttons["studio.sands"].waitForExistence(timeout: 30))
        keep("08-studio")
        app.terminate()
        let book = launch(reader: true)
        keep("09-reader-tools")
        press(book, "reader.next")
        keep("10-reader-page")
        book.terminate()
        let new = launch(reader: true, firstLook: true)
        XCTAssertTrue(new.buttons["reader.first"].waitForExistence(timeout: 20))
        keep("11-first-look")
        press(new, "reader.first")
        XCTAssertTrue(new.buttons["reader.first"].waitForNonExistence(timeout: 10))
        keep("12-bound-page")
    }

    /// The first start: the initiative, the café, the goal. Then the café's own page and its pictures.
    @MainActor func testPlaceGallery() {
        let new = launch(newcomer: true)
        keep("20-intro-initiative")
        press(new, "intro.next")
        Thread.sleep(forTimeInterval: 1)
        keep("21-intro-place")
        press(new, "intro.next")
        press(new, "taste.like.2")
        press(new, "taste.like.4")
        keep("21b-intro-likes")
        press(new, "intro.next")
        press(new, "taste.reader.1")
        press(new, "taste.span.1")
        keep("21c-intro-reader")
        press(new, "intro.next")
        XCTAssertTrue(new.sliders.firstMatch.waitForExistence(timeout: 20))
        XCTAssertTrue(new.buttons["intro.next"].waitForNonExistence(timeout: 10))
        keep("22-intro-goal")
        new.buttons["ابدأ"].firstMatch.tap()
        XCTAssertTrue(new.buttons["dock.today"].waitForExistence(timeout: 20))
        XCTAssertTrue(new.staticTexts["كتب تناسبك"].waitForExistence(timeout: 40))
        keep("22b-new-home")
        new.swipeUp()
        keep("22c-new-home-more")
        new.terminate()
        let app = launch(place: true)
        keep("23-rakwa")
        for i in 1...3 { app.swipeUp(); keep("23-rakwa-\(i)") }
        app.swipeDown(velocity: .fast)
        app.swipeDown(velocity: .fast)
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.22)).tap()
        XCTAssertTrue(app.buttons["أغلق الصور"].waitForExistence(timeout: 20))
        keep("24-rakwa-album")
        app.windows.firstMatch.swipeRight()
        XCTAssertTrue(app.staticTexts["٢ من ٨"].waitForExistence(timeout: 10))
        keep("24-rakwa-album-2")
        app.buttons["أغلق الصور"].tap()
        press(app, "رجوع")
        XCTAssertTrue(app.buttons["dock.today"].waitForExistence(timeout: 20))
        // a reader who was never asked: the invitation on the first page, then his books in its place
        app.swipeUp(velocity: .slow) // out from under the raised clock
        press(app, "taste.open")
        press(app, "taste.like.3")
        press(app, "intro.next")
        press(app, "intro.next")
        XCTAssertTrue(app.staticTexts["كتب تناسبك"].waitForExistence(timeout: 20))
        keep("25-offers")
    }

    /// The pictures of the App Store. Run on a large iPhone and a large iPad by scripts/ios.sh store-phone store-pad.
    @MainActor func testStorePictures() {
        let app = launch()
        press(app, "dock.library")
        XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 30))
        keep("s5-library")
        press(app, "dock.ask")
        XCTAssertTrue(app.buttons["question.send"].waitForExistence(timeout: 30))
        keep("s7-ask")
        press(app, "dock.focus")
        XCTAssertTrue(app.buttons["focus.play"].waitForExistence(timeout: 30))
        press(app, "focus.studio")
        XCTAssertTrue(app.buttons["studio.sands"].waitForExistence(timeout: 30))
        keep("s6-studio")
        app.terminate()
        let answer = launch(answer: "hadith")
        keep("s4-answer")
        answer.terminate()
        let clock = launch(full: true)
        press(clock, "dock.focus")
        press(clock, "focus.play")
        Thread.sleep(forTimeInterval: 8)
        keep("s3-clock")
        clock.terminate()
        let book = launch(reader: true, firstLook: true)
        press(book, "reader.first")
        XCTAssertTrue(book.buttons["reader.first"].waitForNonExistence(timeout: 10))
        keep("s2-page")
        // the last paragraph, from its first word to its last
        if UIDevice.current.userInterfaceIdiom == .pad { select(in: book, from: CGVector(dx: 0.845, dy: 0.187), to: CGVector(dx: 0.55, dy: 0.232)) }
        else { select(in: book, from: CGVector(dx: 0.91, dy: 0.467), to: CGVector(dx: 0.22, dy: 0.585)) }
        keep("s8-picked")
        book.buttons["بطاقة"].firstMatch.tap()
        XCTAssertTrue(book.buttons["منظر آخر"].waitForExistence(timeout: 20))
        keep("s9-card")
        book.terminate()
        let guide = launch()
        press(guide, "dock.library")
        press(guide, "choose.open")
        XCTAssertTrue(guide.buttons["choose.another"].waitForExistence(timeout: 30))
        keep("s10-choose")
        guide.terminate()
    }

    /// The store's pictures of the first page: a reader's own, a new reader's with the books offered to him, the question they come from, and the café's page.
    @MainActor func testStoreNews() {
        let mine = launch()
        keep("s1-today")
        mine.terminate()
        let new = launch(offers: true)
        keep("s11-offers")
        new.buttons["غيّر ميولك"].firstMatch.tap()
        XCTAssertTrue(new.buttons["taste.like.2"].waitForExistence(timeout: 20))
        keep("s13-likes")
        new.terminate()
        let place = launch(place: true)
        keep("s12-rakwa")
        place.terminate()
    }

    /// Chooses words by a long press and a drag, as a finger does. The page itself must have come first.
    @MainActor private func select(in book: XCUIApplication, from: CGVector = CGVector(dx: 0.62, dy: 0.40), to: CGVector = CGVector(dx: 0.36, dy: 0.47)) {
        Thread.sleep(forTimeInterval: 2)
        let page = book.windows.firstMatch
        page.coordinate(withNormalizedOffset: from)
            .press(forDuration: 1.1, thenDragTo: page.coordinate(withNormalizedOffset: to), withVelocity: .slow, thenHoldForDuration: 0.4)
        XCTAssertTrue(book.buttons["pick.color.1"].waitForExistence(timeout: 20))
    }

    /// what is certainly on the screen when each kind of answer is open
    private static let told = ["heirsTwo": "قسمة التركة", "quran": "من المصحف وتفاسيره", "saying": "اختلف فيه العلماء", "hadith": "معنى الحديث", "people": "ترجمته", "pageCompare": "بين هذه الصفحة وغيرها"]
    @MainActor func testToldGallery() {
        for name in Self.told.keys.sorted() {
            let app = launch(answer: name)
            keep("30-\(name)-1")
            app.swipeUp(); keep("30-\(name)-2")
            app.swipeUp(); keep("30-\(name)-3")
            app.terminate()
        }
        // the table of heirs opens from the ask page
        let app = launch()
        press(app, "dock.ask")
        press(app, "ask.estate")
        XCTAssertTrue(app.steppers.firstMatch.waitForExistence(timeout: 20))
        app.steppers.element(boundBy: 1).buttons.element(boundBy: 1).tap()
        keep("31-estate-table")
    }

    /// What the finger does: it chooses words and colours them, makes a card of them, and gives the clock the whole screen. Then the administration.
    @MainActor func testHandsGallery() {
        let book = launch(reader: true, firstLook: true)
        press(book, "reader.first")
        XCTAssertTrue(book.buttons["reader.first"].waitForNonExistence(timeout: 10))
        let from = book.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.62, dy: 0.40))
        let colour = book.buttons["pick.color.1"]
        select(in: book)
        keep("40-picked")
        press(book, "pick.color.1")
        XCTAssertTrue(colour.waitForNonExistence(timeout: 10))
        keep("41-inked")
        from.tap()
        XCTAssertTrue(colour.waitForExistence(timeout: 20), "a touch on a highlight chooses it")
        keep("42-chosen-again")
        book.buttons["بطاقة"].firstMatch.tap()
        XCTAssertTrue(book.buttons["منظر آخر"].waitForExistence(timeout: 20))
        keep("43-card")
        book.buttons["منظر آخر"].tap()
        keep("44-card-other")
        book.terminate()
        let clock = launch()
        press(clock, "dock.focus")
        press(clock, "focus.play")
        press(clock, "focus.full")
        Thread.sleep(forTimeInterval: 7)
        keep("45-clock-whole")
        clock.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(clock.buttons["focus.full"].waitForExistence(timeout: 10))
        keep("46-clock-tools")
        clock.terminate()
        let admin = launch(admin: true)
        keep("47-admin")
        admin.swipeUp()
        keep("48-admin-questions")
        admin.swipeDown(); admin.swipeDown()
        admin.buttons["البلاغات"].firstMatch.tap()
        XCTAssertTrue(admin.staticTexts["ما أفضل أوقات الحفظ عند المتقدمين؟"].waitForExistence(timeout: 10))
        keep("49-admin-reports")
    }

    /// The answer from the books: the sure one by day, the near one by night.
    @MainActor func testAnswerGallery() {
        let sure = launch(answer: "sure")
        keep("20-answer")
        XCTAssertTrue(sure.staticTexts["للاستئناس: من الفتاوى المعاصرة"].waitForExistence(timeout: 15))
        XCTAssertFalse(sure.staticTexts["جواب مسألتك"].exists)
        for i in 2...4 { sure.swipeUp(); keep("20-answer-\(i)") }
        sure.terminate()
        let near = launch(answer: "near")
        keep("21-answer-near")
        near.swipeUp()
        keep("21-answer-near-2")
    }

    @MainActor func testChangeSandWithoutStartingClock() {
        let app = launch()
        press(app, "dock.focus") // a busy app does not answer the tests' own search for the place to touch
        let studio = app.buttons["focus.studio"]
        XCTAssertTrue(studio.waitForExistence(timeout: 6))
        studio.tap()
        press(app, "studio.sands")
        // On a slow machine the panel may still be rising under the first touch.
        if !app.buttons["studio.sand.1"].waitForExistence(timeout: 15) { keep("11-sands-not-yet"); press(app, "studio.sands") }
        keep("12-sands")
        press(app, "studio.sand.1")
        app.buttons["studio.apply"].tap()
        XCTAssertTrue(studio.waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["focus.duration"].isEnabled)
    }

    @MainActor func testMainDestinations() {
        let app = launch()
        press(app, "dock.library")
        XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 30))
        press(app, "dock.ask")
        let send = app.buttons["question.send"]
        XCTAssertTrue(send.waitForExistence(timeout: 30))
        XCTAssertFalse(send.isEnabled)
        press(app, "dock.account")
        XCTAssertTrue(app.staticTexts["قارئ بلا حساب"].waitForExistence(timeout: 30))
        press(app, "dock.today")
        XCTAssertTrue(app.buttons["today.session"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["dock.focus"].isHittable)
    }

    /// To the very foot of a page and back, and the page answers all the way. On 2026-12-29 «حسابي» was found to stand still for ever there, now and then:
    /// a lazy stack went round between two guesses of its height (PageScreen). No test had ever gone so far.
    @MainActor private func foot(_ app: XCUIApplication, _ name: String, swipes: Int = 5, line: UInt = #line) {
        let dock = app.buttons["dock.today"], back = app.buttons["رجوع"].firstMatch
        for n in 1...swipes {
            app.swipeUp()
            XCTAssertTrue(dock.exists || back.exists, "\(name) does not answer after \(n) swipes", line: line)
        }
        keep("40-\(name)-foot")
        for _ in 1...swipes { app.swipeDown() }
        XCTAssertTrue(dock.exists || back.exists, "\(name) does not answer on the way back", line: line)
    }

    /// A row far down «حسابي», opened from there: this is where it stood still.
    @MainActor private func open(_ app: XCUIApplication, _ row: String, line: UInt = #line) {
        press(app, "dock.account")
        let button = app.buttons.matching(NSPredicate(format: "identifier == %@ OR label CONTAINS %@", row, row)).firstMatch
        for _ in 0..<9 where !button.exists || button.frame.maxY > app.frame.height - 120 { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(button.waitForExistence(timeout: 20), row, line: line)
        button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        Thread.sleep(forTimeInterval: 1.5)
    }

    @MainActor func testMainPagesToTheirFeet() {
        let app = launch()
        for page in ["account", "today", "library", "ask"] { press(app, "dock." + page); foot(app, page) }
    }

    @MainActor func testMainPagesToTheirFeetWhileTheClockRuns() {
        let app = launch()
        press(app, "dock.focus")
        press(app, "focus.play")
        let close = app.buttons["focus.close"]
        for _ in 0..<4 where !close.isHittable { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).tap() } // the clock hides its buttons after a while
        close.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        for page in ["account", "today", "library"] { press(app, "dock." + page); foot(app, page + "-running") }
    }

    @MainActor func testRowsFarDownTheAccountPageOpen() {
        let app = launch()
        for round in 1...4 {
            open(app, "account.tastes")
            XCTAssertTrue(app.buttons["intro.skip"].waitForExistence(timeout: 25), "round \(round)")
            press(app, "intro.skip")
            open(app, "موعد القراءة")
            XCTAssertTrue(app.switches["ذكّرني كل يوم"].waitForExistence(timeout: 25), "round \(round)")
            press(app, "رجوع")
        }
    }

    @MainActor func testInnerPagesToTheirFeet() {
        let app = launch()
        for (row, name) in [("account.journey", "journey"), ("كتبي ورفوفي", "shelf"), ("دفتر القراءة", "notebook"), ("التنزيلات", "downloads"), ("عن وقتي ثمين", "about")] {
            open(app, row)
            foot(app, name, swipes: 4)
            press(app, "رجوع")
        }
    }

    @MainActor func testUnsentQuestionSurvivesLibraryVisit() {
        let app = launch()
        press(app, "dock.ask")
        let send = app.buttons["question.send"]
        XCTAssertTrue(send.waitForExistence(timeout: 30))
        XCTAssertFalse(send.isEnabled)
        press(app, "question.example.0")
        XCTAssertTrue(send.wait(for: \.isEnabled, toEqual: true, timeout: 20))
        press(app, "dock.library")
        XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 30))
        press(app, "dock.ask")
        XCTAssertTrue(send.waitForExistence(timeout: 30))
        XCTAssertTrue(send.isEnabled)
    }

    @MainActor func testTimerCanOpenAndClose() {
        let app = launch()
        press(app, "dock.focus") // a busy app does not answer the tests' own search for the place to touch
        let close = app.buttons["focus.close"]
        XCTAssertTrue(close.waitForExistence(timeout: 8))
        let start = app.buttons["focus.play"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        XCTAssertTrue(start.isHittable)
        defer { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        XCTAssertTrue(start.isHittable)
        close.tap()
        XCTAssertTrue(app.buttons["dock.today"].waitForExistence(timeout: 5))
    }

    @MainActor func testReaderRemembersBookmarkWhenPagingAndRotating() {
        let app = launch(reader: true)
        let mark = app.buttons["reader.mark"]
        mark.tap()
        XCTAssertEqual(mark.label, "أزل الفاصل")
        app.buttons["reader.next"].tap()
        let controls = app.buttons["reader.controls"]
        XCTAssertTrue(controls.waitForExistence(timeout: 6))
        controls.tap()
        XCTAssertTrue(mark.waitForExistence(timeout: 6))
        XCTAssertEqual(mark.label, "احفظ فاصلًا")
        defer { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        let previous = app.buttons["reader.previous"]
        XCTAssertTrue(previous.waitForExistence(timeout: 8))
        previous.tap()
        XCTAssertTrue(controls.waitForExistence(timeout: 6))
        controls.tap()
        XCTAssertTrue(mark.waitForExistence(timeout: 6))
        XCTAssertEqual(mark.label, "أزل الفاصل")
        app.buttons["reader.close"].tap()
        XCTAssertTrue(app.buttons["dock.today"].waitForExistence(timeout: 6))
    }

    @MainActor func testHomeResumesTheLastPageWithItsBookmark() {
        let app = launch()
        let resume = app.buttons["today.resume"]
        XCTAssertTrue(resume.waitForExistence(timeout: 8))
        resume.tap()
        let next = app.buttons["reader.next"]
        XCTAssertTrue(next.waitForExistence(timeout: 8))
        next.tap()
        let controls = app.buttons["reader.controls"]
        XCTAssertTrue(controls.waitForExistence(timeout: 6))
        controls.tap()
        let mark = app.buttons["reader.mark"]
        XCTAssertTrue(mark.waitForExistence(timeout: 6))
        mark.tap()
        XCTAssertEqual(mark.label, "أزل الفاصل")
        app.buttons["reader.close"].tap()
        // A slow machine holds the book open for more than a minute, and then the harvest page comes first.
        let done = app.buttons["harvest.done"]
        if done.waitForExistence(timeout: 10) { done.tap() }
        press(app, "today.resume")
        XCTAssertTrue(mark.waitForExistence(timeout: 40))
        XCTAssertEqual(mark.label, "أزل الفاصل")
    }

    @MainActor func testLargeTypeAndRotation() {
        let app = launch(largeText: true)
        defer { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.buttons["dock.library"].waitForExistence(timeout: 8))
        app.buttons["dock.library"].tap()
        XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 8))
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(app.buttons["dock.account"].waitForExistence(timeout: 8))
    }
}

/// Do the notices arrive? Here the app is as a reader has it: it speaks to the real notification centre, and it is closed when they are due.
/// Every other test keeps silent towards the system (Reminders.silent), so only these two can tell.
final class BellTests: XCTestCase {
    @MainActor private var home: XCUIApplication { XCUIApplication(bundleIdentifier: "com.apple.springboard") }

    @MainActor private func open(_ arguments: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ar)", "-AppleLocale", "ar_JO"] + arguments
        app.launch()
        // the first opening has its film and its pages, the second has none of them
        let next = app.buttons["intro.next"], dock = app.buttons["dock.focus"]
        for _ in 0..<120 where !next.exists && !(dock.exists && dock.isHittable) { Thread.sleep(forTimeInterval: 1) }
        for _ in 0..<8 where next.exists { touch(next); Thread.sleep(forTimeInterval: 1.5) }
        // the last page asks how long he wants to read every day, and has a button of its own
        let begin = app.buttons["ابدأ"]
        for _ in 0..<4 where begin.exists { touch(begin); Thread.sleep(forTimeInterval: 2) }
        XCTAssertTrue(dock.waitForExistence(timeout: 90))
        for _ in 0..<40 where !dock.isHittable { Thread.sleep(forTimeInterval: 1) }
        XCTAssertTrue(dock.isHittable, "something still lies over the pages")
        return app
    }

    @MainActor private func touch(_ element: XCUIElement, x: CGFloat = 0.5) {
        element.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.5)).tap()
    }

    /// Touches until [there] is seen: on a slow machine the first touch may fall on a page that is still fading away.
    @MainActor private func go(_ button: XCUIElement, until there: XCUIElement, line: UInt = #line) {
        XCTAssertTrue(button.waitForExistence(timeout: 90), "\(button)", line: line)
        for _ in 0..<5 where !there.exists {
            if button.exists { touch(button) }
            _ = there.waitForExistence(timeout: 25)
        }
        XCTAssertTrue(there.exists, "\(button) leads nowhere", line: line)
    }

    @MainActor private func keep(_ name: String) {
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
    }

    /// the system's own question
    @MainActor private func allow(_ name: String, wait: TimeInterval) -> Bool {
        let yes = home.alerts.buttons.matching(NSPredicate(format: "label IN %@", ["Allow", "السماح", "سماح"])).firstMatch
        guard yes.waitForExistence(timeout: wait) else { return false }
        keep(name)
        yes.tap()
        return true
    }

    /// The reader has left and the app is closed. The banner on the home screen, how late it came, and where it leads.
    @MainActor private func arrives(_ words: String, due: Date, _ name: String, _ app: XCUIApplication, line: UInt = #line) {
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 2)
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 20), line: line)
        XCTAssertGreaterThan(due.timeIntervalSinceNow, 5, "the machine was too slow to leave in time", line: line)
        let notice = home.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
        // the banner is gone in five seconds, and a slow machine may look too late: the notice then waits in the list
        func list() {
            home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.004))
                .press(forDuration: 0.2, thenDragTo: home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8)))
            _ = notice.waitForExistence(timeout: 40)
        }
        if !notice.waitForExistence(timeout: due.timeIntervalSinceNow + 20) { list() }
        XCTAssertTrue(notice.exists, "it never came", line: line)
        let late = Date().timeIntervalSince(due)
        keep(name)
        let note = XCTAttachment(string: String(format: "%@: %.1f s after its time, the app %@", name, late, app.state == .notRunning ? "closed" : "running"))
        note.name = name + "-late"
        note.lifetime = .keepAlways
        add(note)
        XCTAssertGreaterThan(late, -5, "too early", line: line)
        XCTAssertLessThan(late, 100, "too late", line: line) // to the second: NoticeTests
        if !notice.exists { list() }
        notice.tap()
        let touched = Date()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 150), "the notice did not open the app", line: line)
        let came = XCTAttachment(string: String(format: "%@ opened the app in %.0f s", name, Date().timeIntervalSince(touched)))
        came.name = name + "-opened"
        came.lifetime = .keepAlways
        add(came)
    }

    /// The system asks at the first session that has an end; four minutes later its end is told, though the app is closed.
    @MainActor func test1SessionEndWhileClosed() {
        let app = open()
        go(app.buttons["dock.focus"], until: app.buttons["focus.duration"])
        let field = app.textFields["عدد الدقائق"], set = app.buttons["ضبط المدة"]
        go(app.buttons["focus.duration"], until: set)
        XCTAssertTrue(field.waitForExistence(timeout: 60))
        field.tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 4) + "4")
        keep("bell-1-length")
        for _ in 0..<4 where set.exists { touch(set); Thread.sleep(forTimeInterval: 3) }
        let play = app.buttons["focus.play"]
        XCTAssertTrue(play.waitForExistence(timeout: 60))
        var due = Date(), asked = false
        for _ in 0..<4 where !asked {
            if play.exists && play.label == "ابدأ" { touch(play); due = Date().addingTimeInterval(240) }
            asked = allow("bell-2-asked", wait: 30)
        }
        XCTAssertTrue(asked, "the system did not ask")
        Thread.sleep(forTimeInterval: 2)
        keep("bell-3-running")
        arrives("أتممت جلستك", due: due, "bell-4-session", app)
        XCTAssertTrue(app.buttons["focus.close"].waitForExistence(timeout: 40), "the notice leads to the clock")
        Thread.sleep(forTimeInterval: 2)
        keep("bell-5-opened")
    }

    /// The reader chooses his hour, nine minutes from now, and closes the app. The slowest machines need most of them to get there.
    /// No session is running: whoever is reading is not told to read, and the one of the test before would still be going on.
    @MainActor func test2ReminderWhileClosed() {
        let now = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: Date().addingTimeInterval(540))
        let due = Calendar.current.date(from: now)!
        let app = open(["-daily.time", "<integer>\(now.hour! * 60 + now.minute!)</integer>", "-focus-guest", "none"])
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "موعد القراءة")).firstMatch
        go(app.buttons["dock.account"], until: row)
        for _ in 0..<8 where !row.isHittable || row.frame.maxY > app.frame.height - 110 { app.swipeUp(velocity: .slow) }
        let on = app.switches["ذكّرني كل يوم"]
        go(row, until: on)
        Thread.sleep(forTimeInterval: 1.5)
        for place in [0.07, 0.93, 0.5] where on.value as? String != "1" { touch(on, x: place); Thread.sleep(forTimeInterval: 1) }
        keep("bell-6-hour")
        let save = app.buttons["حفظ الموعد"]
        XCTAssertTrue(save.waitForExistence(timeout: 60))
        for _ in 0..<4 where save.exists { touch(save); _ = allow("bell-6-asked", wait: 12) }
        Thread.sleep(forTimeInterval: 2)
        keep("bell-7-kept")
        arrives("وِردك", due: due, "bell-8-reminder", app)
        Thread.sleep(forTimeInterval: 4)
        keep("bell-9-opened")
    }
}
