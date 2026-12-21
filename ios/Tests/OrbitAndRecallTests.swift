import XCTest
@testable import Waqti

final class OrbitAndRecallTests: XCTestCase {
    func testTimebaseAtLastMillisecondAndAfterPause() {
        for target in [1, 25, 180] {
            let end = Double(target) * 60
            let live = SandMotion(instant: .now, elapsed: 0, target: target, rest: 0, active: true)
            XCTAssertEqual(live.fraction(after: end / 2), 0.5)
            XCTAssertTrue(live.fraction(after: end - 0.001) < 1)
            XCTAssertEqual(live.fraction(after: end), 1)
            let pause = SandMotion(instant: .now, elapsed: end / 4, target: target, rest: 0, active: false)
            XCTAssertEqual(pause.fraction(after: 90), 0.25)
        }
        let rest = SandMotion(instant: .now, elapsed: 0, target: 25, rest: 300, active: true)
        XCTAssertEqual(rest.fraction(after: 150), 0.5)
        let open = SandMotion(instant: .now, elapsed: 0, target: 0, rest: 0, active: true)
        XCTAssertEqual(open.fraction(after: 5400), 0.5)
    }

    func testMaterialsAndStableClockIDs() {
        XCTAssertEqual(GlassFinish.displayed.map(\.id), [5,0,4,1,2,3])
        XCTAssertEqual(GlassFinish.selected(5, grains: 0), 5)
        XCTAssertEqual(GlassFinish.selected(3, grains: 4999), 0)
        XCTAssertEqual(GlassFinish.selected(1, grains: 300), 1)
        XCTAssertEqual(SandMaterial.selected(1, total: 0), 1)
        XCTAssertEqual(SandMaterial.selected(3, total: 24), 0)
        XCTAssertEqual(SandMaterial.selected(3, total: 25), 3)
        XCTAssertEqual(SandMaterial.selected(-2, total: 90), 0)
        XCTAssertEqual(SandMaterial.earned(total: 120, minutes: 111).map(\.id), [2,3,4,5])
        XCTAssertTrue(SandMaterial.earned(total: 10, minutes: 0).isEmpty)
    }

    func testDayUsesSecondsButRewardsUseSavedMinutes() {
        XCTAssertEqual(ReadingOrbit(target: 20, saved: 4, seconds: 59).stars, 0)
        for i in 1...4 {
            let value = ReadingOrbit(target: 20, saved: 4, seconds: 300 * i - 240)
            XCTAssertEqual(value.stars, i)
            XCTAssertEqual(value.dailyHit, i == 4)
            XCTAssertEqual(ReadingSky.selected(1, total: value.credited), 0)
        }
        XCTAssertEqual(ReadingOrbit(target: 20, saved: 20, seconds: 21600).fraction, 1)
    }

    func testRemainingTimeIncludesTheLastMinuteAndTheExtraFive() {
        XCTAssertEqual(ReadingOrbit(target: 20, saved: 19).session, 1)
        XCTAssertEqual(ReadingOrbit(target: 20, saved: 17).session, 3)
        XCTAssertEqual(ReadingOrbit(target: 20, saved: 20).session, 5)
        XCTAssertEqual(ReadingOrbit(target: 20, saved: 30).session, 5)
        XCTAssertEqual(ReadingOrbit(target: .max, saved: .min).session, 180)
        XCTAssertEqual(ReadingOrbit(target: .min, saved: .max, seconds: .max).stars, 4)
    }

    func testSkyIsEarnedOnceAndNeverSelectedImplicitly() {
        for (i, threshold) in [5,30,90].enumerated() {
            XCTAssertEqual(ReadingSky.unlocked(threshold - 1), i)
            XCTAssertEqual(ReadingSky.selected(i + 1, total: threshold - 1), 0)
            XCTAssertEqual(ReadingSky.unlocked(threshold), i + 1)
            XCTAssertEqual(ReadingSky.selected(0, total: threshold), 0)
            XCTAssertEqual(ReadingSky.newSky(total: threshold, earned: 1)?.id, i + 1)
            XCTAssertNil(ReadingSky.newSky(total: threshold + 1, earned: 1))
        }
        XCTAssertEqual(ReadingSky.newSky(total: 125, earned: 123)?.id, 3)
        XCTAssertNil(ReadingSky.newSky(total: 90, earned: 0))
        XCTAssertEqual(ReadingSky.selected(-1, total: 300), 0)
        XCTAssertEqual(ReadingSky.selected(5, total: 300), 0)
    }

    private func entry(_ text: String, _ evidence: String, book: Int = 81) throws -> StudyEntry {
        let cite: JSON = ["b": book, "p": 3, "title": "دفتر القراءة", "quote": evidence]
        let point: JSON = ["text": "من كلام المؤلف", "cites": [cite]]
        let obj: JSON = ["points": [point]]
        return StudyEntry(prompt: StudyPrompt(text: text), response: try obj.encoded(), day: Day.key())
    }

    func testAnExactCachedAnswerOutranksAnExcerptAndKeepsScope() throws {
        let a = try entry("ما قيمة الوقت؟", "للوقت شأن عظيم.")
        let b = try entry("كيف أحسن القراءة؟", "قيمة الوقت في القراءة.")
        var term = StudyPrompt(text: "ما قيمة الوقت")
        let hits = ReadingRecall.find(term, history: [b,a], marks: [])
        XCTAssertEqual(hits.first?.entry, a.id)
        XCTAssertEqual(hits.first?.exact, true)
        term.deep = true
        XCTAssertEqual(ReadingRecall.find(term, history: [a], marks: []).first?.exact, false)
        term.categories = [4]
        XCTAssertTrue(ReadingRecall.find(term, history: [a,b], marks: []).isEmpty)
    }

    func testSourceSpellingAndNumbersSurviveLookup() throws {
        let quote = "قرأ الطالب ٢٧ صفحة في كِتابِ الأَدَبِ."
        let a = try entry("ما الذي قرأه الطالب؟",quote)
        let hit = ReadingRecall.find(StudyPrompt(text: "27 صفحة"), history: [a], marks: [])
        XCTAssertEqual(hit.first?.excerpt, quote)
        XCTAssertEqual(hit.first?.exact, false)
        XCTAssertTrue(ReadingRecall.find(StudyPrompt(text: "٣٧ صفحة"), history: [a], marks: []).isEmpty)
        let only = StudyPrompt(text: "كتاب الادب", only: Book(id: "sh-11",title: "آخر"))
        XCTAssertTrue(ReadingRecall.find(only, history: [a], marks: []).isEmpty)
        XCTAssertEqual(ReadingRecall.find(StudyPrompt(text: "كتاب الادب"),history:[a],marks:[]).first?.entry, a.id)
    }

    func testPersonalNotesNeverBecomeSynthesizedAnswers() {
        let mark = ReadingQuote(["i": "one", "b": "txt-local", "t": "على مهل", "x": "أضيء أول مصباح في الطريق.",
                                 "k": "أهمية وقت الصباح", "p": 4, "d": Day.key()])
        let hits = ReadingRecall.find(StudyPrompt(text: "وقت الصباح"), history: [], marks: [mark, mark])
        XCTAssertEqual(hits.count, 1)
        XCTAssertEqual(hits.first?.mark?.page, 4)
        XCTAssertEqual(hits.first?.excerpt, mark.text)
        XCTAssertNil(hits.first?.entry)
        XCTAssertEqual(hits.first?.exact, false)
    }
}
