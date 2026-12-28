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
