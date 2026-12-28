import Metal
import XCTest
@testable import Waqti

final class OrbitAndRecallTests: XCTestCase {
    func testOpeningFitsSafeAreasAndKeepsTheGoalClear() {
        for w: CGFloat in [296, 320, 375, 411, 580, 744, 852, 1024, 1366] {
            for h: CGFloat in [231, 312, 480, 540, 765, 810, 1130, 1280] {
                let size = CGSize(width: w, height: h)
                let title = OpeningLayout(size: size, fontScale: 1, setup: false)
                let end = title.top + title.side + title.gap + title.word * 582 / 1050
                XCTAssertLessThan(end, h - title.creditMargin - 32)
                for scale: CGFloat in [1, 1.4, 2] {
                    let setup = OpeningLayout(size: size, fontScale: scale, setup: true)
                    XCTAssertLessThanOrEqual(setup.shift + setup.side / 2, w / 2)
                    XCTAssertLessThanOrEqual(setup.shift + setup.controlsWidth / 2, w / 2)
                    if setup.wide {
                        XCTAssertGreaterThan(2 * setup.shift, (setup.side + setup.controlsWidth) / 2)
                    } else {
                        let bottom = setup.top + setup.side + setup.gap + setup.word * 582 / 1050
                        XCTAssertGreaterThan(setup.controlsTop, bottom)
                    }
                }
            }
        }
    }

    /// every phone and tablet, and every moment of the drawing: the hourglass at first and the whole mark at last are never cut
    func testOpeningKeepsTheWholeMarkInSight() {
        XCTAssertNotNil(Assets.url("opening_night", "webp", folder: "Brand"))
        XCTAssertGreaterThan(OpeningMark.path(Assets.text("opening_word", "path", folder: "Brand")).boundingBox.width, 100)
        for (w, h) in [(320.0, 568.0), (375, 667), (430, 932), (834, 1194), (1366, 1024), (852, 393)] {
            for moment in [0, 1.5, 1.8, 2.2, 2.6, 2.95, 3.3, 5] {
                let eye = OpeningEye(width: w, height: h, at: moment), whole = moment >= 2.95
                XCTAssertGreaterThanOrEqual(eye.py(40), 0)
                XCTAssertLessThanOrEqual(eye.py(whole ? 1520 : 770), h)
                XCTAssertGreaterThanOrEqual(eye.px(whole ? 75 : 375), 0)
                XCTAssertLessThanOrEqual(eye.px(whole ? 1190 : 830), w)
            }
        }
    }

    func testOpeningSandIsBuiltWhereThereIsAGraphicsCard() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw XCTSkip("no graphics card here") }
        XCTAssertNoThrow(try device.makeLibrary(source: SandEngine.source, options: nil))
        XCTAssertNotNil(SandEngine(device: device, clock: OpeningClock()))
    }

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
        for glass in GlassFinish.all {
            XCTAssertEqual(Prize.of("g\(glass.id)").name, glass.name)
            XCTAssertEqual(Prize.of("g\(glass.id)").amount, glass.threshold)
        }
        for sand in SandMaterial.all { XCTAssertEqual(Prize.of("s\(sand.id)").name, sand.name) }
        XCTAssertEqual(Set(Prize.all.map(\.key)).count, 12)
    }

    func testEveryStepOfTheLadderIsLongerThanTheOneBefore() {
        for side in ["g", "s"] {
            let road = Prize.all.filter { $0.key.hasPrefix(side) }.map(\.amount)
            XCTAssertEqual(road.first, 0)
            for i in 2..<road.count { XCTAssertGreaterThan(road[i] - road[i - 1], road[i - 1] - road[i - 2]) }
        }
        let moon = Prize.of("g4")
        XCTAssertFalse(moon.met(Feats(minutes: 5000, grains: 5000)))
        XCTAssertTrue(moon.met(Feats(minutes: 900, grains: 1000, streak: 7)))
        XCTAssertFalse(Prize.of("s1").met(Feats(minutes: 119, grains: 9000)))
        XCTAssertEqual(moon.left(Feats(minutes: 500, grains: 660, streak: 2)), "٣٤٠ حبّة، وتتابع ٧ أيام")
        XCTAssertEqual(Prize.of("g1").left(Feats(minutes: 4000, grains: 4000)), "ختم كتاب كامل")
        XCTAssertEqual(Prize.of("s2").left(Feats(minutes: 900, grains: 900)), "إتمام وِردك ٢٠ مرة")
    }

    func testWhatWasOpenStaysOpen() {
        XCTAssertTrue(Prize.keptBefore(minutes: 0, grains: 0).isEmpty)
        XCTAssertEqual(Prize.keptBefore(minutes: 9, grains: 9), ["g0", "g4", "s1"])
        XCTAssertEqual(Prize.keptBefore(minutes: 1462, grains: 1600), ["g0", "g4", "g1", "g2", "s1", "s2", "s3", "s4", "s5"])
    }

    @MainActor func testOldReaderKeepsAndNewReaderEarns() {
        let old = Store(offline: true, sample: ["ص"])
        old.set("glass", 5)
        old.set("readingSand", 0)
        old.edit(totalsChanged: true) { $0["ladder"] = nil; $0["min-" + old.day] = 60 }
        old.settle()
        XCTAssertTrue(old.owns("g4") && old.owns("s4"))
        XCTAssertFalse(old.owns("g1") || old.owns("s5"))
        XCTAssertTrue(old.won.isEmpty)

        let new = Store(offline: true, sample: ["ص"])
        new.edit(totalsChanged: true) { shelf in
            for key in Array(shelf.keys) where key.hasPrefix("min-") || key.hasPrefix("own-") { shelf[key] = nil }
            shelf["ladder"] = nil
        }
        new.passed = { 1439 }
        new.log(30, show: false)
        new.settle()
        XCTAssertFalse(new.owns("g0") || new.owns("s1"))
        for i in 1...4 { new.edit(totalsChanged: true) { $0["min-" + Day.shift(new.day, -i)] = 30 } }
        new.settle()
        XCTAssertEqual(new.won.map(\.key), new.grains >= 150 ? ["g0", "s1"] : ["s1"])
        new.dressClock(5, sand: 1)
        XCTAssertEqual(new.readingSand, 1)
        new.dressClock(3, sand: 0)
        XCTAssertNotEqual(new.glass, 3)
    }

    func testChosenBooks() {
        XCTAssertEqual(Pick.parse("1969\t0\tسطر\nسطر ناقص\n12718\t3\tسطر آخر").map(\.number), [1969, 12718])
        XCTAssertEqual([28, 150, 300, 301].map { Pick.length($0) }, [1, 1, 2, 3])
        XCTAssertEqual(Pick.minutes(pages: 230), 287)
        XCTAssertEqual(Pick.days(287, goal: 20), 15)
        XCTAssertEqual(Pick.daysText(2), "يومين")
        let list = Array(0..<40)
        XCTAssertEqual(Pick.shuffled(list, seed: 9), Pick.shuffled(list, seed: 9))
        XCTAssertNotEqual(Pick.shuffled(list, seed: 9), Pick.shuffled(list, seed: 10))
        XCTAssertEqual(Pick.shuffled(list, seed: 9).sorted(), list)
    }

    func testEveryChosenBookIsInTheLibrary() throws {
        let catalog = try Catalog.load()
        XCTAssertGreaterThan(Pick.all.count, 60)
        for pick in Pick.all {
            let book = try XCTUnwrap(catalog.book(pick.number), "\(pick.number)")
            XCTAssertGreaterThan(book.length, 0, book.title)
            XCTAssertTrue((0..<8).contains(pick.hall))
        }
        for hall in 0..<8 { XCTAssertGreaterThan(Pick.all.filter { $0.hall == hall }.count, 3) }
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
