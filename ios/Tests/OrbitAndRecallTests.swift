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
        XCTAssertEqual(Pick.parse("1969\t0\t1\tسطر\nسطر ناقص\n12718\t3\t2\tسطر آخر").map(\.number), [1969, 12718])
        XCTAssertEqual(Set(Pick.all.map(\.level)), [1, 2, 3])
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

/// «ركوة ومحبرة»: the hours go by the clock of Irbid. The same cases as on Android (RakwaTest.kt).
final class PlaceTests: XCTestCase {
    private var facts: JSON { (try? JSON.decode(Data(Assets.text("rakwa", "json").utf8))) ?? [:] }
    /// The day after Sunday 27 December 2026, at an hour of the given zone.
    private func at(_ day: Int, _ hour: Int, _ minute: Int, zone: String = "Asia/Amman") -> Date {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: zone)!
        return c.date(from: DateComponents(year: 2026, month: 12, day: 27 + day, hour: hour, minute: minute))!
    }

    func testFactsAndPicturesAreInTheBundle() throws {
        let place = try XCTUnwrap(Place(facts))
        XCTAssertEqual(place.corners.count, 8)
        for corner in place.corners { XCTAssertNotNil(RakwaArt.photo(corner.photo, 300), corner.photo) }
        XCTAssertNotNil(RakwaArt.mark)
        XCTAssertNotNil(RakwaArt.word)
        XCTAssertNotNil(URL(string: place.map))
        XCTAssertNil(Place(["none": true]))
    }

    func testHoursAndDaysAreSaidAsPeopleSayThem() throws {
        XCTAssertEqual([810, 1050, 1440, 540, 720, 960, 1265].map(Place.hour), ["١:٣٠ ظهرًا", "٥:٣٠ مساءً", "١٢ ليلًا", "٩ صباحًا", "١٢ ظهرًا", "٤ عصرًا", "٩:٠٥ ليلًا"])
        XCTAssertEqual(Place.days([6, 7, 1, 2, 4]), "السبت إلى الثلاثاء، والخميس")
        XCTAssertEqual(Place.days([7, 6]), "السبت والأحد")
        let rows = try XCTUnwrap(Place(facts)).timetable
        XCTAssertEqual(rows.map(\.time), ["من ١:٣٠ ظهرًا إلى ١٢ ليلًا", "من ٥:٣٠ مساءً إلى ١٢ ليلًا", "للنساء، من الصباح حتى المساء"])
        XCTAssertEqual(rows.map { Place.days($0.days) }, ["السبت إلى الثلاثاء، والخميس", "الجمعة", "الأربعاء"])
    }

    func testTheDoorFollowsTheClockOfIrbid() throws {
        let place = try XCTUnwrap(Place(facts)), open = DoorState(door: .open, text: "مفتوح الآن، حتى ١٢ ليلًا")
        XCTAssertEqual(place.door(at: at(0, 13, 30)), open)
        XCTAssertEqual(place.door(at: at(0, 23, 59)), open)
        XCTAssertEqual(place.door(at: at(0, 13, 29)), DoorState(door: .shut, text: "مغلق الآن، يفتح ١:٣٠ ظهرًا"))
        XCTAssertEqual(place.door(at: at(1, 0, 0)), DoorState(door: .shut, text: "مغلق الآن، يفتح ١:٣٠ ظهرًا"))
        XCTAssertEqual(place.door(at: at(5, 17, 0)), DoorState(door: .shut, text: "مغلق الآن، يفتح ٥:٣٠ مساءً"))
        XCTAssertEqual(place.door(at: at(3, 10, 0)), DoorState(door: .women, text: "اليوم للنساء"))
        XCTAssertEqual(place.door(at: at(1, 2, 0, zone: "Asia/Tokyo")), open)
    }

    func testAnEarlyOrUnexpectedCloseIsExplained() throws {
        let short: JSON = ["1": [600, 720], "2": [600, 720], "4": [600, 720]]
        let early = try XCTUnwrap(Place(facts.merging(["hours": short]) { _, new in new }))
        XCTAssertEqual(early.door(at: at(1, 12, 0)).text, "مغلق الآن، يفتح غدًا ١٠ صباحًا")
        XCTAssertEqual(early.door(at: at(2, 15, 0)).text, "مغلق الآن، وغدًا للنساء")
        XCTAssertEqual(early.door(at: at(4, 15, 0)).text, "مغلق الآن، يفتح الاثنين ١٠ صباحًا")
        let closed = try XCTUnwrap(Place(facts.merging(["closed": "مغلق اليوم للصيانة"]) { _, new in new }))
        XCTAssertEqual(closed.door(at: at(0, 15, 0)), DoorState(door: .closed, text: "مغلق اليوم للصيانة"))
    }
}

/// The books offered to a reader follow what he told, and they are the same on Android (TasteTest.kt).
@MainActor final class TasteTests: XCTestCase {
    private var catalog: Catalog!
    override func setUp() async throws { catalog = try Catalog.load() }
    private func minutes(_ pick: Pick) -> Int { Pick.minutes(pages: catalog.book(pick.number)?.length ?? 0) }
    private func offered(_ taste: Taste, _ turn: Int) -> [Int] { taste.offers(from: Pick.all, turn: turn, count: 8, minutes: minutes).map(\.number) }

    func testBothAppsOfferTheSame() {
        XCTAssertEqual(Pick.all.count, 145)
        XCTAssertTrue(Pick.all.allSatisfy { (catalog.book($0.number)?.length ?? 0) > 0 })
        XCTAssertEqual(offered(Taste(likes: [2, 4], reader: 1, span: 1), 6900), [11068, 20364, 26382, 21564, 5418, 9821, 6583, 7528])
        XCTAssertEqual(offered(Taste(likes: [5, 6], reader: 3, span: 2), 6900), [12096, 12997, 8180, 7564, 21719, 6465, 124336, 8642])
        XCTAssertEqual(offered(Taste(likes: [], reader: 1, span: 0), 6901), [17665, 22726, 12718, 12991, 1407, 9820, 13296, 38185])
    }

    func testABeginnerIsNotGivenDenseBooks() {
        for turn in 6900..<6920 {
            for hall in Liking.all.indices {
                let new = Taste(likes: [hall], reader: 1).offers(from: Pick.all, turn: turn, count: 8, minutes: minutes)
                XCTAssertEqual(new.count, 8)
                XCTAssertEqual(new.first?.hall, hall)
                XCTAssertFalse(new.contains { $0.level == 3 })
            }
        }
    }

    func testWhatIsKeptIsReadWithCare() {
        let taste = Taste(["taste-likes": "2,4,9,x", "taste-reader": 7, "taste-span": "1"])
        XCTAssertEqual(taste, Taste(likes: [2, 4], reader: 3, span: 1))
        XCTAssertEqual(taste.said, "اخترناها من السيرة والتاريخ، والأدب واللغة")
        XCTAssertFalse(Taste([:]).told)
    }

    /// Asked once after signing in; what was said before goes with the reader.
    func testTheQuestionsAfterSigningIn() {
        let store = Store(sample: ["صفحة"])
        store.welcome(Taste())
        XCTAssertEqual(store.path, [.tastes])
        store.pop()
        store.welcome(Taste())
        XCTAssertTrue(store.path.isEmpty)
        let other = Store(sample: ["صفحة"])
        other.welcome(Taste(likes: [5], reader: 3))
        XCTAssertTrue(other.path.isEmpty)
        XCTAssertEqual(other.taste, Taste(likes: [5], reader: 3))
    }
}

/// What was read without an account moves into it whole, and is not counted twice. The same example is in Android's ArrivalTest.
@MainActor final class ArrivalTests: XCTestCase {
    private func shelf(_ text: String) throws -> JSON { try JSON.decode(Data(text.utf8)) }
    private func same(_ a: JSON, _ b: JSON, line: UInt = #line) { XCTAssertEqual(a as NSDictionary, b as NSDictionary, line: line) }
    private let mine = #"""
    {"bonus":10,"cat-23":20,"custom":[{"id":"sh-1","title":"أ"},{"id":"sh-3","title":"ج"}],"done-sh-2":true,"goal":30,"hello":true,"last":"sh-1","long-2026-12-28":15,"longest":900,"marks-sh-1":"3,9","min-2026-12-01":20,"min-2026-12-02":1400,"note-sh-1":"أولى","pg-2026-12-01":8,"pos-sh-1":10,"pos-sh-3":50,"quotes":[{"b":"sh-1","i":"a","p":3,"q":0,"x":"نص"}],"racks":[{"b":["sh-1"],"n":"رفّي"}],"recent":"sh-1,sh-3","saved-sh-1":true,"spot-sh-1":{"p":10,"q":2},"taste-asked":true,"taste-likes":"2","theme":1,"total-sh-1":100,"total-sh-3":100}
    """#
    private let guest = #"""
    {"bonus":5,"cat-23":25,"custom":[{"id":"sh-1","title":"أ"},{"id":"pdf-9","title":"ملفي"},{"id":"sh-4","title":"د"}],"done-sh-1":false,"glass":3,"goal":20,"goals":1,"hello":true,"last":"pdf-9","long-2026-12-28":22,"longest":600,"marks-sh-1":"2,9","min-2026-12-02":60,"min-2026-12-03":25,"note-sh-1":"ثانية","note-sh-4":"رابعة","own-g1":true,"pg-2026-12-03":9,"plan-sh-4":{"d":10,"s":"2026-12-28","t":99},"pos-pdf-9":4,"pos-sh-1":40,"pos-sh-3":20,"quest-2026-12-28-0":true,"quotes":[{"b":"sh-4","i":"b","p":7,"q":1,"x":"آخر"},{"b":"sh-1","i":"a","p":3,"q":0,"x":"نص"}],"racks":[{"b":["sh-4","sh-1"],"n":"رفّي"},{"b":["pdf-9"],"n":"ثانٍ"}],"recent":"pdf-9,sh-1","rustle":0,"saved-sh-4":true,"spot-sh-3":{"p":20,"q":0},"taste-likes":"5","taste-reader":1,"theme":2,"total-pdf-9":12,"total-sh-1":100,"total-sh-3":100}
    """#
    private let both = #"""
    {"bonus":15,"cat-23":45,"custom":[{"id":"sh-1","title":"أ"},{"id":"sh-3","title":"ج"},{"id":"pdf-9","title":"ملفي"},{"id":"sh-4","title":"د"}],"done-sh-1":false,"done-sh-2":true,"glass":3,"goal":30,"goals":1,"hello":true,"last":"pdf-9","long-2026-12-28":22,"longest":900,"marks-sh-1":"2,3,9","min-2026-12-01":20,"min-2026-12-02":1440,"min-2026-12-03":25,"note-sh-1":"أولى\nثانية","note-sh-4":"رابعة","own-g1":true,"pg-2026-12-01":8,"pg-2026-12-03":9,"plan-sh-4":{"d":10,"s":"2026-12-28","t":99},"pos-pdf-9":4,"pos-sh-1":40,"pos-sh-3":50,"quest-2026-12-28-0":true,"quotes":[{"b":"sh-4","i":"b","p":7,"q":1,"x":"آخر"},{"b":"sh-1","i":"a","p":3,"q":0,"x":"نص"}],"racks":[{"b":["sh-1","sh-4"],"n":"رفّي"},{"b":["pdf-9"],"n":"ثانٍ"}],"recent":"pdf-9,sh-1,sh-3","rustle":0,"saved-sh-1":true,"saved-sh-4":true,"taste-asked":true,"taste-likes":"2","theme":1,"total-pdf-9":12,"total-sh-1":100,"total-sh-3":100}
    """#

    func testTwoShelvesBecomeOne() throws {
        let joined = Arrival.joined(try shelf(mine), try shelf(guest))
        same(joined, try shelf(both))
        XCTAssertTrue(ShelfSnapshot.valid(joined))
    }

    func testANewAccountReceivesEverything() throws { same(Arrival.joined([:], try shelf(guest)), try shelf(guest)) }

    func testNothingIsLeftToBeCountedAgain() throws {
        let left = Arrival.emptied(try shelf(guest))
        same(left, try shelf(#"""
        {"goal":20,"hello":true,"rustle":0,"theme":2}
        """#))
        XCTAssertFalse(Arrival.hasReading(left))
        XCTAssertTrue(Arrival.hasReading(try shelf(guest)))
        same(Arrival.joined(try shelf(both), left), try shelf(both))
        XCTAssertEqual(Arrival.trace(try shelf(guest)), "85-3-2")
    }
}
