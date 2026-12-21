import XCTest
import UIKit
@testable import Waqti

final class ReaderTests: XCTestCase {
    func testBundledCatalogAndSamples() throws {
        let catalog = try Catalog.load()
        XCTAssertEqual(catalog.books.count, 8_598)
        XCTAssertEqual(catalog.gems.count, 34)
        XCTAssertEqual(Set(catalog.books.map(\.id)).count, catalog.books.count)
        XCTAssertEqual(catalog.book(6387)?.title, "الفقه الأبسط")
        XCTAssertTrue(catalog.find("الفقه الابسط").contains { $0.shamela == 6387 })
        XCTAssertEqual(catalog.directory.halls.count, 8)
        for item in catalog.gems {
            XCTAssertNotNil(catalog.book(item.book))
            XCTAssertFalse(item.text.trimmed.isEmpty)
            XCTAssertGreaterThanOrEqual(item.page, 0)
        }
    }

    @MainActor func testFontsAndArtwork() async throws {
        for name in ReadingPaper.fonts { XCTAssertNotNil(UIFont(name: name, size: 20), name) }
        XCTAssertNotNil(Brand.emblem)
        XCTAssertNotNil(Brand.word)
        XCTAssertNotNil(Brand.charity)
        for i in GlassFinish.all.indices {
            XCTAssertNotNil(GlassImages.shared.get("m\(i)_front", 8))
            XCTAssertNotNil(GlassImages.shared.get("m\(i)_back", 8))
            XCTAssertNotNil(GlassImages.shared.get(GlassImages.turn(i, 15), 8))
        }
        XCTAssertNotNil(GlassImages.shared.get(GlassImages.sand(48), 8))
    }

    func testSearchReturnsExactOriginalArabicAndUTF16Ranges() throws {
        let text = "📚 عِلْمٌ  نَافِعٌ، عـلم نافع"
        let found = TextSearch.ranges(in: text, key: TextSearch.key("علم نافع"))
        XCTAssertEqual(found.count, 2)
        XCTAssertEqual(text.slice(try XCTUnwrap(found.first)), "عِلْمٌ  نَافِعٌ")
        XCTAssertEqual(text.slice(try XCTUnwrap(found.last)), "عـلم نافع")
        XCTAssertEqual(TextSearch.ranges(in: text, key: TextSearch.key("علم"), limit: 1).count, 1)
        XCTAssertTrue(TextSearch.ranges(in: text, key: "").isEmpty)
    }

    func testContinueCardUsesTheWordUnderTheSavedOffset() {
        let prefix = "من كتابٍ جميل 📚 "
        let body = prefix + "تَعَلَّمْ أن تقرأ بتأنٍّ وأن تحفظ المعاني التي تلمس قلبك."
        let leaf = Leaf.local("مقدمة\n\n" + body, page: 3)
        XCTAssertEqual(leaf.resumeExcerpt(at: Spot(page: 3)), body)
        let spot = Spot(page: 3, paragraph: 1, offset: prefix.utf16.count + 1)
        XCTAssertEqual(leaf.resumeExcerpt(at: spot), "… تَعَلَّمْ أن تقرأ بتأنٍّ وأن تحفظ المعاني التي تلمس قلبك.")
        XCTAssertEqual(leaf.resumeExcerpt(at: Spot(page: 3, paragraph: 1, offset: Int.max)), body)
        XCTAssertEqual(leaf.resumeExcerpt(at: Spot(page: 3, paragraph: Int.max)), body)
    }

    func testContinueCardSkipsRunningHeadAndFootnoteButCanResumeOne() {
        let body = "على القارئ أن يختار وقتًا تسكن فيه نفسه وتصفو فيه خواطره."
        let leaf = Leaf(id: 1, paragraphs: [Paragraph(text: "الباب", heading: true),
            Paragraph(text: "حاشية", footnote: true), Paragraph(text: body)])
        XCTAssertEqual(leaf.resumeExcerpt(at: Spot(page: 0)), body)
        XCTAssertTrue(leaf.resumeExcerpt(at: Spot(page: 0, paragraph: 1))?.hasPrefix("حاشية") == true)
        XCTAssertNil(Leaf.local("  \n", page: 1).resumeExcerpt(at: Spot(page: 1)))
    }

    func testArabicNumbersAndBoundedClipping() {
        XCTAssertEqual("١۲٣".number, 123)
        XCTAssertEqual(ar(204), "٢٠٤")
        XCTAssertEqual("ب📖ت".clipped(2), "ب")
        XCTAssertEqual("ب📖ت".clipped(3), "ب📖")
        XCTAssertEqual("قِ".clipped(1), "")
        XCTAssertEqual("abc".slice(NSRange(location: NSNotFound, length: 5)), "")
        XCTAssertEqual("abc".slice(NSRange(location: 0, length: Int.max)), "")
    }

    func testSelectionAcrossArabicSentences() throws {
        let text = "متى تبدأ؟ بالقراءةِ اليوم. ثم غدًا!"
        let cursor = (text as NSString).range(of: "اليوم").location + 1
        XCTAssertEqual(text.slice(PassageTools.scope(text, at: cursor, level: 0)), "اليوم")
        XCTAssertEqual(text.slice(PassageTools.scope(text, at: cursor, level: 1)), "بالقراءةِ اليوم")
        XCTAssertEqual(text.slice(PassageTools.scope(text, at: cursor, level: 2)), text)
        let original = "بالعلم، وفي القراءة حياة للقلوب."
        let range = try XCTUnwrap(PassageTools.locate("وفي القراءة حياة للقلوب", in: original))
        XCTAssertEqual(original.slice(range), "وفي القراءة حياة للقلوب")
    }

    func testShamelaPageStylesAndFootnotes() throws {
        let input: JSON = ["nass": "<p><span class=\"c4\">الباب الأول</span></p><p>اقرأ <b>الكتاب</b> (٢)</p><hr><p>(٢) هامش.</p><p>بقيّته.</p><p>(٣) غيره.</p>",
                           "part": "1", "title": "الباب", "pageNum": 20]
        let page = try HTML.leaf(input.encoded(), number: 11, vowels: true)
        XCTAssertEqual(page.paragraphs.count, 5)
        XCTAssertTrue(try XCTUnwrap(page.paragraphs.first).heading)
        let line = try XCTUnwrap(page.paragraphs[safe: 1])
        let bold = try XCTUnwrap(line.styles.first { $0.kind == "bold" })
        XCTAssertEqual(line.text.slice(bold.range), "الكتاب")
        let index = (line.text as NSString).range(of: "(٢)").location
        XCTAssertEqual(PassageTools.footnote(in: page, paragraph: 1, offset: index), "(٢) هامش.\nبقيّته.")
        let hit = try XCTUnwrap(TextSearch.matches(page, key: TextSearch.key("الكتاب"), limit: 3).first)
        XCTAssertEqual(hit.spot.page, 10)
        XCTAssertEqual(hit.spot.paragraph, 1)
        XCTAssertEqual(hit.text.slice(hit.range), "الكتاب")
        XCTAssertThrowsError(try HTML.leaf(Data("{}".utf8), number: 1, vowels: false))
    }

    func testImportedTextIsBoundedAndPreservesContent() throws {
        let text = String(repeating: "أ", count: 1_300) + "\r\n" + String(repeating: "ب", count: 250)
        let pages = try LibraryFiles.plain(Data(("\u{feff}" + text).utf8))
        XCTAssertEqual(pages.count, 2)
        XCTAssertEqual(pages.joined(), text.replacingOccurrences(of: "\r\n", with: ""))
        XCTAssertThrowsError(try LibraryFiles.plain(Data([0xff, 0x00])))
        XCTAssertThrowsError(try LibraryFiles.plain(Data(" \n".utf8)))
        XCTAssertFalse("../test".fileKey)
        XCTAssertThrowsError(try LibraryFiles.url(owner: "../guest", book: Book(id: "txt-a", title: "كتاب")))
    }

    func testTextPaginationKeepsDiacriticsAndComposedCharactersTogether() throws {
        let first = String(repeating: "ا", count: 1299)
        let word = "قِراءة"
        let last = String(repeating: "ب", count: 360)
        let pages = try LibraryFiles.plain(Data((first + word + last).utf8))
        XCTAssertEqual(pages.first, first)
        XCTAssertEqual(pages.last, word + last)
        let emoji = "👩🏽‍💻"
        let rich = try LibraryFiles.plain(Data((first + emoji + last).utf8))
        XCTAssertEqual(rich.last, emoji + last)
        let lines = try LibraryFiles.plain(Data("أ\r\nب\nج\rd".utf8))
        XCTAssertEqual(lines, ["أ\nب\nج\nd"])
        let emptyLines = String(repeating: " \t\n", count: 10_000)
        XCTAssertEqual(PlainPages.split(emptyLines + "ورقة" + "\n" + emptyLines), ["ورقة"])
        XCTAssertTrue(PlainPages.split(emptyLines).isEmpty)
    }

    func testReconnectingDifferentFilesRequiresReview() {
        let url = URL(fileURLWithPath: "/sample.pdf")
        let book = Book(id: "pdf-existing", title: "مكتبتي")
        let matching = BookDraft(id: "pdf-import", title: book.title, pdf: true, file: url, pages: 120)
        XCTAssertNil(matching.review(for: book, knownPages: 120))
        XCTAssertNil(matching.review(for: book, knownPages: 0))
        let changed = matching.review(for: book, knownPages: 125) ?? ""
        XCTAssertTrue(changed.contains("١٢٠") && changed.contains("١٢٥"))
        let other = BookDraft(id: "pdf-new", title: "عنوان آخر", pdf: true, file: url, pages: 120)
        XCTAssertNotNil(other.review(for: book, knownPages: 120))
    }

    func testReadingStylesAreAlwaysIndexable() {
        let style = ReadingPaper(["paper": -31, "type": 57, "tall": 0, "size": 300, "side": -50])
        XCTAssertTrue(ReadingPaper.fonts.indices.contains(style.face))
        XCTAssertTrue(PaperStyle.all.indices.contains(style.tone))
        XCTAssertTrue(ReadingPaper.valid(style.values))
        XCTAssertTrue(ReadingPaper.presets.allSatisfy { ReadingPaper.valid($0.1) })
    }

    func testShortLastPageCountsOnlyAtTheRealEndOfContinuousScrolling() {
        let top = Spot(page: 7, paragraph: 6, offset: 58)
        XCTAssertEqual(ReadingWindow.scrollPosition(top: top, loadedThrough: 9, count: 9, offset: 700, range: 700), Spot(page: 8))
        XCTAssertEqual(ReadingWindow.scrollPosition(top: top, loadedThrough: 9, count: 11, offset: 700, range: 700), top)
        XCTAssertEqual(ReadingWindow.scrollPosition(top: top, loadedThrough: 9, count: 9, offset: 600, range: 700), top)
        XCTAssertEqual(ReadingWindow.scrollPosition(top: top, loadedThrough: 9, count: 9, offset: 0, range: 0), top)
        XCTAssertEqual(ReadingWindow.scrollPosition(top: top, loadedThrough: 8, count: 8, offset: 700, range: 700), top)
    }

    func testConnectedReadingDoesNotJumpOverAMissingPage() {
        var window = [0: Leaf.local("أ", page: 0), 2: Leaf.local("ج", page: 2)]
        XCTAssertEqual(ReadingWindow.pages(window, around: 0, continuous: true).map(\.id), [1])
        XCTAssertTrue(ReadingWindow.pages(window, around: 1, continuous: true).isEmpty)
        window[1] = Leaf.local("ب", page: 1)
        XCTAssertEqual(ReadingWindow.pages(window, around: 1, continuous: true).map(\.id), [1, 2, 3])
        XCTAssertEqual(ReadingWindow.pages(window, around: 1, continuous: false).map(\.id), [2])
    }

    @MainActor func testSearchingAndReturningDoesNotReplaceOriginalReadingPosition() async throws {
        let store = Store(sample: ["هذا النص", "فقرة ثانية", "الصفحة الثالثة"])
        let book = Book(id: "txt-preview", title: "نص")
        let reader = ReaderModel(ReadingRequest(book: book))
        reader.enter(store)
        defer { reader.leave(store) }
        await reader.prepare(store)
        XCTAssertNotNil(reader.window[1])
        XCTAssertTrue(reader.ready)
        let origin = Spot(page: 0, paragraph: 0, offset: 4)
        reader.go(origin, store: store)
        let hit = BookMatch(spot: Spot(page: 1), length: 4, text: "فقرة ثانية")
        reader.startSearch([hit], index: 0, store: store)
        XCTAssertEqual(reader.page, 1)
        reader.save(store)
        XCTAssertEqual(store.readerSpot(book, vowels: 1), origin)
        reader.endSearch(back: true, store: store)
        XCTAssertEqual(reader.spot, origin)
        reader.save(store)
        XCTAssertEqual(store.readerSpot(book, vowels: 1), origin)
    }

    @MainActor func testOldReaderCannotEndNewReaderForTheSameBook() async {
        let store = Store(sample: ["أ", "ب"])
        let book = Book(id: "txt-preview", title: "نص")
        let older = ReaderModel(ReadingRequest(book: book))
        let newer = ReaderModel(ReadingRequest(book: book, spot: Spot(page: 1)))
        older.enter(store)
        newer.enter(store)
        store.tick(book)
        older.leave(store)
        XCTAssertEqual(store.sitting?.seconds, 1)
        newer.leave(store)
        XCTAssertNil(store.sitting)
    }

    @MainActor func testReadLinkKeepsReaderAndDoesNotDoubleCountClock() async {
        let store = Store(sample: ["توقّفت هنا", "غدًا أتابع"])
        let book = Book(id: "txt-preview", title: "كتاب")
        store.open(book, at: Spot(page: 1))
        let path = store.path
        let reader = ReaderModel(ReadingRequest(book: book, spot: Spot(page: 1)))
        reader.enter(store)
        reader.active = true
        defer { reader.leave(store) }
        await reader.prepare(store)
        reader.tick(store)
        XCTAssertEqual(store.sitting?.seconds, 1)
        store.visit("focus")
        store.clock.start()
        reader.tick(store)
        XCTAssertEqual(store.sitting?.seconds, 1)
        store.visit("read")
        XCTAssertEqual(store.path, path)
        XCTAssertFalse(store.focusVisible)
        XCTAssertFalse(store.clock.isRunning)
        reader.tick(store)
        XCTAssertEqual(store.sitting?.seconds, 2)
    }

    @MainActor func testWidgetLinksHandleEmptyShelfAndUnknownDestinations() {
        let store = Store(sample: [])
        store.visit("read")
        XCTAssertEqual(store.tab, .library)
        store.visit("focus")
        store.visit("unknown")
        XCTAssertTrue(store.focusVisible)
        store.visit("council")
        store.visit("council")
        XCTAssertFalse(store.focusVisible)
        XCTAssertEqual(store.path, [.council])
        store.visit("ask")
        XCTAssertEqual(store.tab, .ask)
        XCTAssertTrue(store.path.isEmpty)
    }

    func testParagraphPositionRoundTrip() {
        let run = ComposedRun(page: 42, paragraph: 7, range: NSRange(location: 115, length: 100))
        let index = RunIndex(runs: [run])
        let spot = run.spot(at: 146)
        XCTAssertEqual(spot, Spot(page: 42, paragraph: 7, offset: 31))
        XCTAssertEqual(index.index(at: spot), 146)
        XCTAssertEqual(index.index(at: Spot(page: 42, paragraph: 7, offset: 9999)), 214)
    }
}
