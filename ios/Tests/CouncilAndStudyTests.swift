import XCTest
@testable import Waqti

final class CouncilAndStudyTests: XCTestCase {
    func testEvenAndUnevenWardDistribution() throws {
        for pages in [1, 2, 13, 41, 60, 73, 219, 4000, 99_995] {
            for count in 1...min(60, pages) {
                let days = CouncilDay.split(start: "2024-02-27", first: 6, last: pages + 5, count: count)
                XCTAssertEqual(days.count, count)
                XCTAssertEqual(days.first?.first, 6)
                XCTAssertEqual(days.last?.last, pages + 5)
                let lengths = days.map { $0.last - $0.first + 1 }
                XCTAssertEqual(lengths.reduce(0, +), pages)
                XCTAssertLessThanOrEqual((lengths.max() ?? 0) - (lengths.min() ?? 0), 1)
                for (a, b) in zip(days, days.dropFirst()) {
                    XCTAssertEqual(b.first, a.last + 1)
                    XCTAssertEqual(b.day, Day.shift(a.day, 1))
                }
            }
        }
    }

    func testInvalidScheduleAndServerDay() throws {
        XCTAssertTrue(CouncilDay.split(start: "2025-02-29", first: 1, last: 10, count: 2).isEmpty)
        XCTAssertTrue(CouncilDay.split(start: "2026-05-01", first: 2, last: 2, count: 2).isEmpty)
        XCTAssertTrue(CouncilDay.split(start: "2026-05-01", first: 2, last: 100_001, count: 1).isEmpty)
        let midnight = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-01-21T21:00:00Z"))
        XCTAssertEqual(CouncilCalendar.today(midnight), "2026-01-22")
        XCTAssertEqual(CouncilCalendar.today(midnight.addingTimeInterval(-1)), "2026-01-21")
        var draft = PlanDraft(title: "كتاب", author: "مؤلف", last: "٢٠", parts: 4)
        draft.start = try XCTUnwrap(Day.date("2026-01-22"))
        XCTAssertNoThrow(try draft.validate(today: "2026-01-22", pageCount: 20))
        XCTAssertThrowsError(try draft.validate(today: "2026-01-23", pageCount: 20))
        XCTAssertThrowsError(try draft.validate(today: "2026-01-22", pageCount: 19))
        XCTAssertEqual(draft.payload(source: "sh-6").int("last"), 20)
    }

    func testCouncilMembershipAndFirstUnfinishedWard() throws {
        let days: [JSON] = [["day": "2026-02-01", "from": 7, "to": 16],
                            ["day": "2026-02-02", "from": 17, "to": 27]]
        var source: JSON = ["id": "club-a", "title": "كتاب", "days": days, "today": "2026-02-01",
                            "members": 2, "wards": [["n": 1]], "joined": true,
                            "done": [["part": 0, "choice": 0, "wrote": 1]]]
        let current = try XCTUnwrap(Council(source))
        XCTAssertEqual(current.firstOpen?.id, 1)
        XCTAssertNil(current.due)
        XCTAssertEqual(current.together, 0.25, accuracy: 0.0001)
        XCTAssertTrue(current.answered.contains(0))
        XCTAssertTrue(current.wrote.contains(0))
        source["today"] = "2026-02-02"
        XCTAssertEqual(Council(source)?.due?.first, 17)
        XCTAssertNil(Council(["id": "club-a", "days": [["day": "2026-02-01", "from": 6, "to": 5]]]))
    }

    func testWardDoesNotGuessAnUnrevealedAnswer() throws {
        var data: JSON = ["question": "ما الصواب؟", "options": ["أ", "ب"]]
        let before = try XCTUnwrap(WardQuestion(data))
        XCTAssertNil(before.choice)
        XCTAssertNil(before.correct)
        data["choice"] = 0
        data["correct"] = 1
        XCTAssertEqual(WardQuestion(data)?.choice, 0)
        XCTAssertEqual(WardQuestion(data)?.correct, 1)
    }

    func testEquivalentQuestionOnlyIgnoresPresentation() {
        let q = StudyPrompt(text: "ما العلم؟")
        XCTAssertEqual(q.cacheKey, StudyPrompt(text: "   ما    العلم! ").cacheKey)
        XCTAssertNotEqual(q.cacheKey, StudyPrompt(text: "ما العَلَم؟").cacheKey)
        XCTAssertNotEqual(q.cacheKey, StudyPrompt(text: q.text, deep: true).cacheKey)
        XCTAssertNotEqual(q.cacheKey, StudyPrompt(text: q.text, categories: [3]).cacheKey)
        XCTAssertNotEqual(q.cacheKey, q.follow(q.text, lead: "جواب سابق").cacheKey)
    }

    func testReorderedScopeAndClippedPageKeepTheSameCacheKey() {
        let first = StudyPrompt(text: "من مؤلفه؟", categories: [12, 7, 4])
        let second = StudyPrompt(text: "من مؤلفه؟", categories: [7, 4, 12, 7])
        XCTAssertEqual(first.cacheKey, second.cacheKey)
        let text = String(repeating: "ب", count: 6799) + " " + "وما بعده"
        let prompt = StudyPrompt(mode: .summary, book: Book(id: "txt-n", title: "كتاب"), page: 7, pageText: text)
        XCTAssertEqual(prompt.cacheKey, prompt.bounded.cacheKey)
        XCTAssertEqual(prompt.bounded.pageText, prompt.bounded.bounded.pageText)
    }

    @MainActor func testLocalTextRequiresConsentEvenIfACachedResponseWasEvicted() async {
        let desk = StudyDesk(offline: true)
        let q = StudyPrompt(mode: .words, book: Book(id: "pdf-personal", title: "كتابي"), page: 7, pageText: "خاطرتي")
        var problem = ""
        do { _ = try await desk.answer(q) { _ in } }
        catch { problem = (error as? Fault)?.code ?? "" }
        XCTAssertEqual(problem, "localConsent")
        problem = ""
        do { _ = try await desk.answer(q, localApproved: true) { _ in } }
        catch { problem = (error as? Fault)?.code ?? "" }
        XCTAssertEqual(problem, "offline")
        XCTAssertTrue(desk.entries.isEmpty)
    }

    func testPageRequestMinimizesTheTextSent() {
        let book = Book(id: "sh-6387", title: "الفقه الأبسط")
        let q = StudyPrompt(mode: .words, book: book, page: 5, pick: "كلمة", pageText: "نص متاح")
        XCTAssertEqual(q.body.obj("page").int("page"), 6)
        XCTAssertEqual(q.body.obj("page").int("book"), 6387)
        XCTAssertNil(q.body["text"])
        let local = StudyPrompt(mode: .summary, book: Book(id: "txt-local", title: "نصّي"), page: 2,
                                pageText: String(repeating: "ب", count: 7100))
        XCTAssertEqual(local.body.str("text").utf16.count, 6800)
        XCTAssertNil(local.body["page"])
        var changed = local
        changed.page = 3
        XCTAssertNotEqual(changed.cacheKey, local.cacheKey)
    }

    func testLongPersonalPageKeepsTheSelectionAndDropsUnsentTextFromHistory() {
        let nearEnd = "موضع تحديد القارئ"
        let longText = "بداية سرية" + String(repeating: "ب", count: 12000) + nearEnd + " آخر الصفحة"
        let q = StudyPrompt(mode: .explain, book: Book(id: "pdf-local", title: "ملف شخصي"), page: 4,
                            pick: nearEnd, pageText: longText)
        XCTAssertTrue(q.body.str("text").contains(nearEnd))
        XCTAssertFalse(q.body.str("text").contains("بداية سرية"))
        XCTAssertLessThanOrEqual(q.bounded.pageText.utf16.count, 6800)
        XCTAssertEqual(q.bounded.pageText, q.body.str("text"))
        XCTAssertEqual(q.bounded.cacheKey, q.cacheKey)
        var publicBook = q
        publicBook.book = Book(id: "sh-6387", title: "كتاب")
        XCTAssertTrue(publicBook.bounded.pageText.isEmpty)
        XCTAssertNil(publicBook.body["text"])
    }

    func testCitationDestinationsAndStreamEvents() throws {
        let event = try XCTUnwrap(StudyService.parseLine(#"data: {"t":"quote","b":6387,"p":8,"quote":"قوله"}"#))
        XCTAssertNil(StudyService.parseLine(":heartbeat"))
        var stage = StudyStage()
        stage.receive(event)
        stage.receive(event)
        XCTAssertEqual(stage.sources.count, 1)
        let target = try XCTUnwrap(Citation(event).destination(catalog: .empty, prompt: StudyPrompt()))
        XCTAssertEqual(target.spot?.page, 7)
        XCTAssertEqual(target.book.shamela, 6387)
        XCTAssertEqual(target.mark, "قوله")
        XCTAssertNil(Citation(["p": 0, "b": 0]).destination(catalog: .empty, prompt: StudyPrompt()))
    }

    func testSharedAnswerIncludesSourcesAndOnlyQuotedText() {
        let source: JSON = ["title": "وقت للقراءة", "p": 2, "author": "المبادرة", "quote": "على مهل"]
        let point: JSON = ["text": "عُد إلى السطر.", "cites": [source, source]]
        let response = StudyReply(["lead": "لنقرأ معًا.", "points": [point], "text": "سياق خاص"])
        let expected = "سؤالي\n\nلنقرأ معًا.\n\nعُد إلى السطر.\n«على مهل»\nوقت للقراءة، المبادرة، ص ٢\n\nوقتي ثمين"
        XCTAssertEqual(response.shared(title: "سؤالي"), expected)
        XCTAssertEqual(Citation(["at": "ج 1 ص 3", "p": 10]).source, "ج ١ ص ٣")
        XCTAssertEqual(Citation(["title": "نص"]).shared, "نص")
    }

    func testQuizDistractorsAreUnique() throws {
        let response = StudyReply(["quiz": [["q": "٣ + ٢", "right": "٥", "wrong": ["٤", "٤", "٥", ""]]]])
        let quiz = try XCTUnwrap(response.quiz.first)
        XCTAssertEqual(Set(quiz.answers), Set(["٤", "٥"]))
    }
}
