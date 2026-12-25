import XCTest
import UIKit
@testable import Waqti

final class ReaderLayoutTests: XCTestCase {
    private func settings(size: Int = 23, mark: String = "",
                          category: UIContentSizeCategory = .large,
                          quotes: [ReadingQuote] = []) -> TextSettings {
        TextSettings(paper: ReadingPaper(["size": size]), title: "فوائد", author: "",
                     quotes: quotes, mark: mark, match: nil, category: category)
    }

    @MainActor func testTextKitNeverLosesCharactersOnRotationOrLargeType() async throws {
        let s = String(repeating: "في القراءةِ مَسرَّةٌ، وفي التعلم حياة. 📖 ", count: 64)
        let leaf = Leaf.local(s + "\n﴿وَقُلْ رَبِّ زِدْنِي عِلْمًا﴾", page: 25)
        let sizes: [CGSize] = [
            CGSize(width: 270, height: 390), CGSize(width: 572, height: 170),
            CGSize(width: 720, height: 860), CGSize(width: 55, height: 70)
        ]
        for category in [UIContentSizeCategory.large, .accessibilityExtraExtraExtraLarge] {
            let page = Typesetter.compose([leaf], settings: settings(category: category))
            for size in sizes {
                let ranges = Typesetter.paginate(page, area: size)
                var cursor = 0
                for piece in ranges {
                    XCTAssertEqual(cursor, piece.location)
                    XCTAssertGreaterThan(piece.length, 0)
                    cursor = NSMaxRange(piece)
                    XCTAssertLessThanOrEqual(cursor, page.text.length)
                }
                XCTAssertEqual(cursor, page.text.length)
                let saved = Spot(page: 25, paragraph: 1, offset: 0)
                let position = page.positions.index(at: saved)
                XCTAssertEqual(page.spot(position), saved)
                XCTAssertEqual(ranges.filter { NSLocationInRange(position, $0) }.count, 1)
            }
        }
    }

    @MainActor func testFlowJumpsToRequestedPageDespiteIdenticalPhrase() async throws {
        let first = Leaf.local("في مجالس القراءة", page: 7)
        let second = Leaf.local("في مجالس القراءة", page: 8)
        let page = Typesetter.compose([first, second], settings: settings(mark: "مجالس القراءة"), flow: true, markPage: 8)
        let hit = try XCTUnwrap(page.mark)
        XCTAssertEqual(page.text.string.slice(hit), "مجالس القراءة")
        XCTAssertEqual(page.spot(hit.location)?.page, 8)
    }

    @MainActor func testSelectionAndRestoredHighlightCanSpanParagraphsAndPageHeaders() async throws {
        let a = Leaf.local("أول سطر\nمنتصف المقتطف", page: 0)
        let b = Leaf.local("النهاية هنا", page: 1)
        let page = Typesetter.compose([a, b], settings: settings(), flow: true)
        let start = page.positions.index(at: Spot(page: 0, paragraph: 0, offset: 4))
        let end = page.positions.index(at: Spot(page: 1, paragraph: 0, offset: 7))
        let selection = try XCTUnwrap(page.selection(NSRange(location: start, length: end - start)))
        XCTAssertEqual(selection.text, "سطر\nمنتصف المقتطف\nالنهاية")
        XCTAssertEqual(selection.fragments.map(\.page), [0, 0, 1])
        let first = try XCTUnwrap(selection.fragments.first)
        let quote = ReadingQuote(["i": "a", "b": "txt-a", "p": 0, "q": 0, "s": first.start, "e": first.end,
                                  "x": selection.text, "anchors": selection.fragments.map(\.metadata)])
        XCTAssertEqual(quote.fragments, selection.fragments)
        let highlighted = Typesetter.compose([a, b], settings: settings(quotes: [quote]), flow: true)
        for anchor in quote.fragments {
            let index = highlighted.positions.index(at: Spot(page: anchor.page, paragraph: anchor.paragraph, offset: anchor.start))
            XCTAssertNotNil(highlighted.text.attribute(.backgroundColor, at: index, effectiveRange: nil))
        }
        XCTAssertNil(page.selection(NSRange(location: NSNotFound, length: 3)))
        XCTAssertNil(page.selection(NSRange(location: start, length: Int.max)))
    }

    /// A selection goes on through leaves of one page and then to the next page, without the notes between them.
    @MainActor func testSelectionGoesOnToTheNextLeaf() async throws {
        let a = Leaf(id: 1, printed: 1, paragraphs: [Paragraph(text: "أول الكلام في الصفحة"), Paragraph(text: "ثم بقيته"), Paragraph(text: "(١) حاشية", footnote: true)])
        let b = Leaf(id: 2, printed: 2, paragraphs: [Paragraph(text: "وتمامه هنا. ثم غيره")])
        let one = Typesetter.compose([a], settings: settings()), two = Typesetter.compose([b], settings: settings())
        let start = one.positions.index(at: Spot(page: 0, paragraph: 0, offset: 4))
        XCTAssertEqual(one.text.string.slice(NSRange(location: 0, length: one.bodyEnd)), "أول الكلام في الصفحة\nثم بقيته")
        let carry = Carry(before: nil, content: one, start: start)
        XCTAssertEqual(carry.joined(one, end: one.positions.index(at: Spot(page: 0, paragraph: 1, offset: 2)))?.text, "الكلام في الصفحة\nثم")
        let whole = try XCTUnwrap(carry.joined(two, end: 10))
        XCTAssertEqual(whole.text, "الكلام في الصفحة\nثم بقيته\nوتمامه هنا")
        XCTAssertEqual(whole.fragments.map(\.page), [0, 0, 1])
        XCTAssertEqual(carry.onward(two).joined(two, end: 10)?.text, whole.text)
        let flow = Typesetter.compose([a, b], settings: settings(), flow: true)
        let all = try XCTUnwrap(flow.selection(NSRange(location: flow.positions.index(at: Spot(page: 0, paragraph: 1, offset: 0)), length: flow.text.length - flow.positions.index(at: Spot(page: 0, paragraph: 1, offset: 0)))))
        XCTAssertEqual(all.fragments.map(\.page), [0, 1])
    }

    func testPDFTextMappingDisambiguatesRepeatedLinesAndSkipsBlankLines() throws {
        let text = "📖 هذا هو النص\r\n\r\nهذا هو النص\nهذا هو النص"
        let map = LocalTextIndex(text, page: 4)
        let last = (text as NSString).range(of: "النص", options: .backwards)
        let fragments = map.fragments(in: last)
        let selected = try XCTUnwrap(fragments.first)
        XCTAssertEqual(fragments.count, 1)
        XCTAssertEqual(selected.page, 4)
        XCTAssertEqual(selected.paragraph, 2)
        XCTAssertEqual(selected.text, "النص")
        XCTAssertEqual(map.sourceRange(paragraph: 2, start: selected.start, end: selected.end, matching: selected.text), last)
        XCTAssertTrue(map.fragments(in: NSRange(location: NSNotFound, length: 55)).isEmpty)
        XCTAssertTrue(map.fragments(in: NSRange(location: 1, length: Int.max)).isEmpty)
    }
}
