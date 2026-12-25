import Foundation

enum PassageTools {
    static let referencePattern = #"[\(（\[]\s*[0-9٠-٩۰-۹]{1,4}\s*[\)）\]]"#

    static func footnote(in page: Leaf, paragraph: Int, offset: Int) -> String? {
        guard let p = page.paragraphs[safe: paragraph], !p.footnote,
              let regex = try? NSRegularExpression(pattern: referencePattern) else { return nil }
        let range = NSRange(location: 0, length: p.text.utf16.count)
        guard let marker = regex.matches(in: p.text, range: range).first(where: {
            offset >= $0.range.location - 1 && offset <= NSMaxRange($0.range) + 1
        }) else { return nil }
        let number = p.text.slice(marker.range).latinDigits.filter(\.isNumber)
        var lines: [String] = []
        for note in page.paragraphs where note.footnote {
            let text = note.text.trimmed
            if let ref = regex.firstMatch(in: text, options: .anchored, range: NSRange(location: 0, length: text.utf16.count)) {
                if !lines.isEmpty { break }
                if text.slice(ref.range).latinDigits.filter(\.isNumber) == number { lines.append(text) }
            } else if !lines.isEmpty { lines.append(text) }
        }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }

    static func scope(_ text: String, at offset: Int, level: Int) -> NSRange {
        let full = NSRange(location: 0, length: text.utf16.count)
        guard !text.isEmpty, level != 2 else { return full }
        let chars = text as NSString
        let pos = offset.bounded(0...(chars.length - 1))
        let delimiters: CharacterSet = level == 0
            ? CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters)
            : CharacterSet(charactersIn: ".!؟?؛\n")
        let before = chars.rangeOfCharacter(from: delimiters, options: .backwards, range: NSRange(location: 0, length: pos))
        let after = chars.rangeOfCharacter(from: delimiters, range: NSRange(location: pos, length: chars.length - pos))
        let from = before.location == NSNotFound ? 0 : NSMaxRange(before)
        let to = after.location == NSNotFound ? chars.length : after.location
        guard from < to else { return chars.rangeOfComposedCharacterSequence(at: pos) }
        let range = chars.rangeOfComposedCharacterSequences(for: NSRange(location: from, length: to - from))
        let selected = chars.substring(with: range).trimmed
        return selected.isEmpty ? range : chars.range(of: selected, options: .literal, range: range)
    }

    // Match the longest continuous sequence when the cited edition uses other punctuation.
    static func locate(_ quote: String, in text: String) -> NSRange? {
        let key = TextSearch.key(quote)
        guard !key.isEmpty else { return nil }
        if let exact = TextSearch.ranges(in: text, key: key, limit: 1).first { return exact }
        guard let token = try? NSRegularExpression(pattern: #"[\p{L}\p{Mn}\p{N}ـ]+"#) else { return nil }
        func words(_ string: String) -> [(String, NSRange)] {
            let ns = string as NSString
            return token.matches(in: string, range: NSRange(location: 0, length: ns.length)).compactMap { m in
                let word = ns.substring(with: m.range).folded
                return word.isEmpty ? nil : (word, m.range)
            }
        }
        let q = Array(words(quote).prefix(180))
        let body = words(text)
        guard !q.isEmpty && !body.isEmpty else { return nil }
        var best = 0
        var from = 0
        var previous = Array(repeating: 0, count: q.count + 1)
        for i in body.indices {
            for j in q.indices.reversed() {
                let n = body[i].0 == q[j].0 ? previous[j] + 1 : 0
                previous[j + 1] = n
                if n > best { best = n; from = i + 1 - n }
            }
        }
        guard best >= min(4, q.count) else { return nil }
        return NSUnionRange(body[from].1, body[from + best - 1].1)
    }
}

struct ComposedRun: Equatable {
    let page: Int
    let paragraph: Int
    let range: NSRange

    func spot(at index: Int) -> Spot {
        Spot(page: page, paragraph: paragraph, offset: (index - range.location).bounded(0...max(0, range.length - 1)))
    }

    func index(at spot: Spot) -> Int { range.location + spot.offset.bounded(0...max(0, range.length - 1)) }
}

// Offsets returned by PDFKit include breaks and empty lines. The reader's paragraph
// indices omit them, so preserve a reversible map for repeated phrases on a page.
struct LocalTextIndex {
    let leaf: Leaf
    let runs: [ComposedRun]

    init(_ source: String, page: Int) {
        let leaf = Leaf.local(source, page: page)
        self.leaf = leaf
        let text = source as NSString
        var cursor = 0
        var mapped: [ComposedRun] = []
        for (i, paragraph) in leaf.paragraphs.enumerated() {
            let range = text.range(of: paragraph.text, options: .literal,
                                   range: NSRange(location: cursor, length: text.length - cursor))
            guard range.location != NSNotFound else { break }
            mapped.append(ComposedRun(page: page, paragraph: i, range: range))
            cursor = NSMaxRange(range)
        }
        runs = mapped
    }

    func sourceRange(paragraph: Int, start: Int, end: Int, matching text: String) -> NSRange? {
        guard let run = runs[safe: paragraph], let body = leaf.paragraphs[safe: paragraph]?.text else { return nil }
        if start < 0 && body.trimmed.clipped(ReadingQuote.limit) == text { return run.range }
        if start >= 0 && end > start && end <= run.range.length {
            let local = NSRange(location: start, length: end - start)
            if body.slice(local).trimmed.clipped(ReadingQuote.limit) == text.clipped(ReadingQuote.limit) {
                return NSRange(location: run.range.location + start, length: end - start)
            }
        }
        guard let match = PassageTools.locate(text, in: body) else { return nil }
        return NSRange(location: run.range.location + match.location, length: match.length)
    }

    func fragments(in range: NSRange) -> [QuoteFragment] {
        guard range.location != NSNotFound, range.location >= 0, range.length > 0,
              range.length <= Int.max - range.location else { return [] }
        var parts = [QuoteFragment]()
        for run in runs {
            if run.range.location >= NSMaxRange(range) { break }
            let overlap = NSIntersectionRange(run.range, range)
            guard overlap.length > 0 else { continue }
            let span = NSRange(location: overlap.location - run.range.location, length: overlap.length)
            let text = leaf.paragraphs[run.paragraph].text.slice(span).trimmed
            if !text.isEmpty {
                parts.append(QuoteFragment(page: run.page, paragraph: run.paragraph,
                                           start: span.location, end: NSMaxRange(span), text: text))
            }
        }
        return parts
    }
}

struct RunIndex {
    let runs: [ComposedRun]

    func run(at offset: Int) -> ComposedRun? {
        runs.first { NSMaxRange($0.range) > offset } ?? runs.last
    }

    func index(at spot: Spot) -> Int {
        if let run = runs.first(where: { $0.page == spot.page && $0.paragraph == spot.paragraph }) {
            return run.index(at: spot)
        }
        return runs.first { $0.page == spot.page }?.range.location ?? 0
    }
}
