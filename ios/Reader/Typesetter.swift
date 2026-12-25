import UIKit

struct TextSettings: Equatable {
    let paper: ReadingPaper
    let title: String
    let author: String
    let quotes: [ReadingQuote]
    let mark: String
    let match: BookMatch?
    let category: UIContentSizeCategory

    @MainActor var paragraphFont: UIFont {
        let size = CGFloat(paper.pointSize)
        let font = UIFont(name: paper.fontName, size: size) ?? UIFont.systemFont(ofSize: size)
        let traits = UITraitCollection(preferredContentSizeCategory: category)
        return UIFontMetrics(forTextStyle: .body).scaledFont(for: font, maximumPointSize: 70, compatibleWith: traits)
    }
}

struct TypesetPage {
    let text: NSAttributedString
    let positions: RunIndex
    let leaves: [Int: Leaf]
    let mark: NSRange?
    /// Where each highlight lies in the text, so that a touch on it chooses all of it.
    var inks: [String: NSRange] = [:]

    /// The end of the text itself, before the notes at the foot of its last page.
    var bodyEnd: Int {
        positions.runs.last { leaves[$0.page]?.paragraphs[safe: $0.paragraph]?.footnote == false }.map { NSMaxRange($0.range) } ?? text.length
    }

    func selection(_ range: NSRange) -> PassageSelection? {
        guard range.location != NSNotFound, range.length > 0, range.location < text.length,
              range.location >= 0, range.length <= text.length - range.location else { return nil }
        var selected: PassageSelection?
        let lastPage = positions.runs.last { $0.range.location < NSMaxRange(range) }?.page
        for run in positions.runs {
            if run.range.location >= NSMaxRange(range) { break }
            let overlap = NSIntersectionRange(run.range, range)
            guard overlap.length > 0, let leaf = leaves[run.page],
                  let paragraph = leaf.paragraphs[safe: run.paragraph]?.text else { continue }
            // The notes of a page are not part of the text that goes on after it.
            if let selected, run.page != lastPage, leaf.paragraphs[run.paragraph].footnote,
               selected.leaf.paragraphs[safe: selected.paragraph]?.footnote != true { continue }
            let local = NSRange(location: overlap.location - run.range.location, length: overlap.length)
            let part = paragraph.slice(local).trimmed
            guard !part.isEmpty else { continue }
            if selected == nil {
                selected = PassageSelection(leaf: leaf, paragraph: run.paragraph, range: local)
            } else {
                selected?.continuation.append(QuoteFragment(page: run.page, paragraph: run.paragraph,
                                                            start: local.location, end: NSMaxRange(local), text: part))
            }
        }
        return selected
    }

    func spot(_ offset: Int) -> Spot? { positions.run(at: offset)?.spot(at: offset) }
}

@MainActor
enum Typesetter {
    static func compose(_ leaves: [Leaf], settings: TextSettings, flow: Bool = false, markPage: Int? = nil) -> TypesetPage {
        let source = NSMutableAttributedString(string: "")
        let font = settings.paragraphFont
        let style = settings.paper.style
        var byPage: [Int: Leaf] = [:]
        var runs: [ComposedRun] = []
        var mark: NSRange?
        var inks: [String: NSRange] = [:]
        let highlights = Dictionary(grouping: settings.quotes.reversed().flatMap { quote in // the newest is laid last, so two colours never mix
            quote.fragments.map { (part: $0, color: quote.color, id: quote.id) }
        }, by: { $0.part.page })
        for leaf in leaves {
            let page = leaf.id - 1
            byPage[page] = leaf
            if flow {
                let line = NSMutableParagraphStyle()
                line.alignment = .center
                line.paragraphSpacingBefore = 17
                line.paragraphSpacing = 14
                source.append(NSAttributedString(string: "◈   \(leaf.place)   ◈\n", attributes: [
                    .font: UIFont(name: "IBMPlexSansArabic-SemiBold", size: 14) ?? .boldSystemFont(ofSize: 14),
                    .foregroundColor: UIColor(rgb: style.muted), .paragraphStyle: line
                ]))
            }
            let firstNote = leaf.paragraphs.firstIndex(where: \.footnote)
            for (index, para) in leaf.paragraphs.enumerated() {
                let start = source.length
                let small = para.footnote
                let heading = para.heading
                let scaled = font.pointSize * (small ? 0.83 : heading ? 1.08 : 1)
                let face = font.withSize(scaled)
                let bold = boldFont(face, paper: settings.paper)
                let format = NSMutableParagraphStyle()
                format.baseWritingDirection = .rightToLeft
                format.alignment = heading ? .center : settings.paper.justified ? .justified : .right
                format.lineBreakMode = .byWordWrapping
                format.paragraphSpacingBefore = index == firstNote ? 14 : heading ? 8 : 0
                format.paragraphSpacing = heading ? 12 : 7
                format.minimumLineHeight = max(face.lineHeight, scaled * CGFloat(settings.paper.tall) / 10)
                let foreground = small ? style.muted : heading ? style.lead : style.ink
                let row = NSMutableAttributedString(string: para.text + "\n", attributes: [
                    .font: heading ? bold : face, .foregroundColor: UIColor(rgb: foreground), .paragraphStyle: format
                ])
                let count = para.text.utf16.count
                let valid = NSRange(location: 0, length: count)
                for span in para.styles {
                    guard span.start >= 0 && span.end <= count && span.end > span.start else { continue }
                    let range = span.range
                    switch span.kind {
                    case "c1": row.addAttribute(.foregroundColor, value: UIColor(rgb: style.speech), range: range)
                    case "c2", "c3": row.addAttribute(.foregroundColor, value: UIColor(rgb: style.quote), range: range)
                    case "c4", "c5", "title":
                        row.addAttributes([.font: bold, .foregroundColor: UIColor(rgb: style.lead)], range: range)
                    case "bold": row.addAttribute(.font, value: bold, range: range)
                    default:
                        if span.kind.hasPrefix("n") {
                            row.addAttributes([.foregroundColor: UIColor(rgb: style.lead),
                                               .underlineStyle: NSUnderlineStyle.single.union(.patternDot).rawValue], range: range)
                        }
                    }
                }
                for match in expressions.verse.matches(in: para.text, range: valid) {
                    row.addAttributes([.font: bold, .foregroundColor: UIColor(rgb: style.quote)], range: match.range)
                }
                if let alternate = UIFont(name: "NotoNaskhArabic-Regular", size: scaled) {
                    for match in expressions.special.matches(in: para.text, range: valid) {
                        row.addAttribute(.font, value: alternate, range: match.range)
                    }
                }
                if !small {
                    for ref in expressions.note.matches(in: para.text, range: valid) {
                        row.addAttributes([.foregroundColor: UIColor(rgb: style.lead),
                                           .font: font.withSize(scaled * 0.76), .baselineOffset: scaled * 0.16], range: ref.range)
                    }
                }
                for highlightPart in highlights[page] ?? [] where highlightPart.part.paragraph == index {
                    let q = highlightPart.part
                    let highlight: NSRange?
                    if q.start < 0 { highlight = valid }
                    else if q.end > q.start && q.end <= count &&
                                para.text.slice(NSRange(location: q.start, length: q.end - q.start)).trimmed.hasPrefix(q.text) {
                        highlight = NSRange(location: q.start, length: q.end - q.start)
                    } else { highlight = PassageTools.locate(q.text, in: para.text) }
                    if let highlight {
                        row.addAttribute(.backgroundColor, value: UIColor(rgb: Ink.swatches[highlightPart.color], alpha: 0.32), range: highlight)
                        let place = NSRange(location: start + highlight.location, length: highlight.length)
                        inks[highlightPart.id] = inks[highlightPart.id].map { NSUnionRange($0, place) } ?? place
                    }
                }
                let match: NSRange?
                if let hit = settings.match, !hit.remote, hit.spot.page == page, hit.spot.paragraph == index,
                   hit.spot.offset >= 0, hit.length > 0, hit.spot.offset + hit.length <= count {
                    match = hit.range
                } else if !settings.mark.isEmpty && (markPage == nil || page == markPage) {
                    match = PassageTools.locate(settings.mark, in: para.text)
                } else { match = nil }
                if let match {
                    row.addAttributes([.backgroundColor: UIColor(rgb: 0xFFD778), .foregroundColor: UIColor(rgb: 0x263637)], range: match)
                    if mark == nil { mark = NSRange(location: start + match.location, length: match.length) }
                }
                runs.append(ComposedRun(page: page, paragraph: index, range: NSRange(location: start, length: count)))
                source.append(row)
            }
        }
        if source.length > 0 { source.deleteCharacters(in: NSRange(location: source.length - 1, length: 1)) }
        return TypesetPage(text: source.copy() as? NSAttributedString ?? source,
                           positions: RunIndex(runs: runs), leaves: byPage, mark: mark, inks: inks)
    }

    static func boldFont(_ face: UIFont, paper: ReadingPaper) -> UIFont {
        if let name = [0: "KFGQPCUthmanTahaNaskh-Bold", 3: "IBMPlexSansArabic-SemiBold"][paper.face],
           let bold = UIFont(name: name, size: face.pointSize) { return bold }
        if let descriptor = face.fontDescriptor.withSymbolicTraits(.traitBold) {
            return UIFont(descriptor: descriptor, size: face.pointSize)
        }
        return face
    }

    private static let expressions = TextExpressions()

    // TextKit produces fragments for the actual typeface and the measured area on this device.
    // The final overflow fragment remains scrollable on exceptionally small accessibility layouts.
    static func paginate(_ page: TypesetPage, area: CGSize) -> [NSRange] {
        let whole = NSRange(location: 0, length: page.text.length)
        guard page.text.length > 0, area.width >= 60, area.height >= 80 else { return [whole] }
        let text = NSTextStorage(attributedString: page.text)
        let layout = NSLayoutManager()
        text.addLayoutManager(layout)
        var result = [NSRange]()
        var start = 0
        while start < page.text.length && result.count < 256 {
            let container = NSTextContainer(size: area)
            container.lineFragmentPadding = 0
            container.lineBreakMode = .byWordWrapping
            layout.addTextContainer(container)
            layout.ensureLayout(for: container)
            let glyphs = layout.glyphRange(for: container)
            let chars = layout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
            guard chars.location != NSNotFound else { break }
            let end = min(page.text.length, NSMaxRange(chars))
            guard end > start else { break }
            result.append(NSRange(location: start, length: end - start))
            start = end
        }
        if start < page.text.length { result.append(NSRange(location: start, length: page.text.length - start)) }
        return result.isEmpty ? [whole] : result
    }
}

private struct TextExpressions {
    let verse = Expression("﴿[^﴾]*﴾")
    let special = Expression("[\u{fd40}-\u{fd4f}\u{fdfe}\u{fdff}]+")
    let note = Expression(PassageTools.referencePattern)
}

private struct Expression {
    let regex: NSRegularExpression?
    init(_ pattern: String) { regex = try? NSRegularExpression(pattern: pattern) }
    func matches(in text: String, range: NSRange) -> [NSTextCheckingResult] {
        regex?.matches(in: text, range: range) ?? []
    }
}
