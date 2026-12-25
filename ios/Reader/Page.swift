import Foundation

struct PassageStyle: Hashable, Sendable {
    let start: Int
    let end: Int
    let kind: String
    var range: NSRange { NSRange(location: start, length: max(0, end - start)) }
}

struct Paragraph: Hashable, Sendable {
    let text: String
    var styles: [PassageStyle] = []
    var footnote = false
    var heading = false
}

struct Leaf: Hashable, Sendable {
    let id: Int                 // The public library numbers its pages from one.
    var part = ""
    var printed = 0
    var title = ""
    var paragraphs: [Paragraph]

    var words: Int {
        paragraphs.filter { !$0.footnote }.reduce(0) { $0 + $1.text.split(whereSeparator: \.isWhitespace).count }
    }

    var text: String { paragraphs.map(\.text).joined(separator: "\n") }
    var place: String {
        var parts = [String]()
        if !["", "0", "null"].contains(part) {
            parts.append(part.number == nil ? part : "ج " + ar(part))
        }
        if printed > 0 { parts.append("ص " + ar(printed)) }
        return parts.joined(separator: " · ").or("ص " + ar(id))
    }

    /// The home card should start at the word the reader reached. Offsets are UTF-16,
    /// so advance over whole graphemes even for a stale offset within a vowel mark.
    func resumeExcerpt(at spot: Spot) -> String? {
        guard !paragraphs.isEmpty else { return nil }
        let exact = paragraphs.indices.contains(spot.paragraph) && (spot.paragraph > 0 || spot.offset > 0)
        let first = paragraphs.firstIndex { !$0.heading && !$0.footnote && $0.text.utf16.count > 32 }
        let index = exact ? spot.paragraph : first ?? paragraphs.firstIndex { !$0.heading && !$0.footnote } ?? 0
        let text = paragraphs[index].text
        var start = text.startIndex
        if exact && spot.offset > 0 && spot.offset < text.utf16.count {
            var units = 0
            for i in text.indices {
                let c = text[i]
                if c.isWhitespace { start = text.index(after: i) }
                units += String(c).utf16.count
                if units > spot.offset { break }
            }
            if start == text.endIndex { start = text.startIndex }
        }
        var result = (start == text.startIndex ? "" : "… ") + String(text[start...]).trimmed
        if result.utf16.count < 40 {
            for next in paragraphs.dropFirst(index + 1) where !next.heading && !next.footnote {
                result += " " + next.text.trimmed
                if result.utf16.count >= 40 { break }
            }
        }
        let value = result.trimmed.clipped(240)
        return value.isEmpty ? nil : value
    }

    static func local(_ text: String, page: Int) -> Leaf {
        let paras = text.components(separatedBy: .newlines).filter { !$0.trimmed.isEmpty }.map { Paragraph(text: $0) }
        return Leaf(id: page + 1, printed: page + 1, paragraphs: paras)
    }
}

enum ReadingWindow {
    // A short final page can be completely visible without ever reaching the top.
    // Only the end of the actual book qualifies, never the end of a partial download.
    static func scrollPosition(top: Spot, loadedThrough: Int, count: Int, offset: CGFloat, range: CGFloat) -> Spot {
        guard range > 1, offset >= range - 0.5, count > 0, loadedThrough == count, top.page < count - 1 else { return top }
        return Spot(page: count - 1)
    }

    static func pages(_ window: [Int: Leaf], around selected: Int, continuous: Bool) -> [Leaf] {
        guard let current = window[selected] else { return [] }
        guard continuous else { return [current] }
        var start = selected
        var end = selected
        while start > 0, window[start - 1] != nil { start -= 1 }
        while end < Int.max, window[end + 1] != nil { end += 1 }
        return (start...end).compactMap { window[$0] }
    }
}

struct Chapter: Codable, Hashable, Sendable, Identifiable {
    let page: Int
    let title: String
    var branch = 0
    var depth = 0
    var id: String { "\(page)-\(title)-\(branch)-\(depth)" }
}

struct BookCard: Codable, Hashable, Sendable {
    let pages: Int
    var about = ""
    var chapters: [Chapter] = []
    var volumes: [Chapter] = []
    var saved = Date()
}

struct PassageHit: Hashable, Sendable {
    let book: Int
    let page: Int
    let title: String
    let author: String
    let place: String
    let snippet: String
    let terms: [String]

    func source(_ catalog: Catalog) -> Book {
        catalog.book(book) ?? Book(id: "sh-\(book)", title: title, author: author)
    }
}

struct FoundPassages: Sendable {
    let hits: [PassageHit]
    let more: Bool
}

enum PlainPages {
    // Retain the Android app's logical page boundaries when loading the same UTF-8 book.
    static func split(_ source: String) -> [String] {
        var pages = [String]()
        var page = ""
        var size = 0
        func append(_ line: String) {
            let count = line.utf16.count
            if size + count > 1500 {
                let ready = page.trimmed
                if !ready.isEmpty { pages.append(ready) }
                page = ""
                size = 0
            }
            if page.isEmpty && line.allSatisfy(\.isWhitespace) { return }
            page += line + "\n"
            size += count + 1
        }
        // Walk one line at a time. Even a 3 MB file can contain millions of blank lines.
        var remaining = source[...]
        while !remaining.isEmpty {
            let end = remaining.firstIndex(where: \.isNewline) ?? remaining.endIndex
            let raw = remaining[..<end]
            remaining = remaining[end...].dropFirst()
            if raw.utf16.count <= 1400 { append(String(raw)); continue }
            var chunk = ""
            var count = 0
            // Keep Arabic vowel marks and multi-scalar glyphs with their base letter.
            for character in raw {
                let length = String(character).utf16.count
                if count > 0 && count + length > 1300 {
                    append(chunk)
                    chunk = ""
                    count = 0
                }
                chunk.append(character)
                count += length
            }
            if !chunk.isEmpty { append(chunk) }
        }
        if !page.trimmed.isEmpty { pages.append(page.trimmed) }
        return pages
    }
}

enum HTML {
    static func groups(_ text: String, _ pattern: String, limit: Int = Int.max) -> [[String]] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators, .caseInsensitive]) else { return [] }
        let content = text as NSString
        var result = [[String]]()
        regex.enumerateMatches(in: text, range: NSRange(location: 0, length: content.length)) { match, _, stop in
            guard let match else { return }
            let captured = (0..<match.numberOfRanges).map { index -> String in
                let range = match.range(at: index)
                return range.location == NSNotFound ? "" : content.substring(with: range)
            }
            result.append(captured)
            if result.count >= limit { stop.pointee = true }
        }
        return result
    }

    static func first(_ text: String, _ pattern: String) -> String {
        groups(text, pattern, limit: 1).first?[safe: 1] ?? ""
    }

    static func decode(_ text: String) -> String {
        guard text.contains("&") else { return text }
        let entities: [String: String] = [
            "nbsp": " ", "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'",
            "laquo": "«", "raquo": "»", "ndash": "–", "mdash": "—", "hellip": "…",
            "rlm": "\u{200F}", "lrm": "\u{200E}"
        ]
        var output = ""
        var tail = text[...]
        while let i = tail.firstIndex(of: "&") {
            output += tail[..<i]
            let rest = tail[tail.index(after: i)...]
            guard let end = rest.prefix(14).firstIndex(of: ";"), !rest[..<end].contains("&") else {
                output += "&"
                tail = rest
                continue
            }
            let code = String(rest[..<end])
            if let entity = entities[code] { output += entity }
            else if code.hasPrefix("#") {
                let hex = code.hasPrefix("#x") || code.hasPrefix("#X")
                if let n = UInt32(code.dropFirst(hex ? 2 : 1), radix: hex ? 16 : 10),
                   let scalar = Unicode.Scalar(n), n > 0 { output.unicodeScalars.append(scalar) }
            } else { output += "&" + code + ";" }
            tail = rest[rest.index(after: end)...]
        }
        output += tail
        return output
    }

    static func plain(_ text: String) -> String {
        decode(text.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)).trimmed
    }

    static func paragraphs(_ html: String, vowels: Bool = true) -> [Paragraph] {
        let input = html.replacingOccurrences(of: #"(?is)<a [^>]*btn_tag[^>]*>.*?</a>"#, with: "", options: .regularExpression)
        var result = [Paragraph]()
        var text = ""
        var spans = [PassageStyle]()
        var stack = [(String, Int)]()
        var footnote = false
        func close(_ entry: (String, Int)) {
            let (kind, start) = entry
            if !kind.isEmpty, kind != "anchor", start < text.utf16.count {
                spans.append(PassageStyle(start: start, end: text.utf16.count, kind: kind))
            }
        }
        func flush() {
            while text.last?.isWhitespace == true { text.removeLast() }
            stack.forEach { close($0) }
            let length = text.utf16.count
            if text.unicodeScalars.contains(where: { CharacterSet.letters.contains($0) || (0xFD40...0xFDFF).contains($0.value) }) {
                let good = spans.filter { $0.start < min(length, $0.end) }.map {
                    PassageStyle(start: $0.start, end: min(length, $0.end), kind: $0.kind)
                }
                let heading = !footnote && length < 110 && good.contains {
                    ($0.kind == "c4" || $0.kind == "title") && $0.end - $0.start >= length - 2
                }
                result.append(Paragraph(text: text, styles: good, footnote: footnote, heading: heading))
            }
            text = ""
            spans.removeAll(keepingCapacity: true)
            stack = stack.map { ($0.0, 0) }
        }
        for m in groups(input, "<[^>]+>|[^<]+") {
            let raw = m[0]
            if !raw.hasPrefix("<") {
                var s = decode(raw).replacingOccurrences(of: "\n", with: " ")
                    .replacingOccurrences(of: "\r", with: " ")
                    .replacingOccurrences(of: "⦗", with: "[").replacingOccurrences(of: "⦘", with: "]")
                if !vowels { s = Arabic.unvowel(s) }
                text += text.isEmpty ? String(s.drop(while: \.isWhitespace)) : s
                continue
            }
            let tag = raw.lowercased()
            if tag.hasPrefix("<p") || tag.hasPrefix("</p") {
                flush()
                stack.removeAll()
                if tag.contains("hamesh") { footnote = true }
            } else if tag.hasPrefix("<hr") {
                flush()
                footnote = true
            } else if tag.hasPrefix("<br") {
                flush()
            } else if tag.hasPrefix("<span") {
                stack.append((first(tag, #"class=["']([a-z0-9]+)"#), text.utf16.count))
            } else if tag.hasPrefix("<h") {
                stack.append(("title", text.utf16.count))
            } else if tag == "<b>" || tag.hasPrefix("<strong") {
                stack.append(("bold", text.utf16.count))
            } else if tag.hasPrefix("<a") {
                let id = first(tag, #"/narrator/(\d+)"#)
                stack.append((id.isEmpty ? "" : "n" + id, text.utf16.count))
            } else if ["</span", "</h", "</b>", "</a", "</strong"].contains(where: { tag.hasPrefix($0) }),
                      let last = stack.popLast() {
                close(last)
            }
        }
        flush()
        return result
    }

    static func leaf(_ data: Data, number: Int, vowels: Bool) throws -> Leaf {
        let j = try JSON.decode(data)
        guard let html = j["nass"] as? String else { throw Fault("missing") }
        return Leaf(id: number, part: j.str("part"), printed: j.int("pageNum"),
                    title: plain(j.str("title")), paragraphs: paragraphs(html, vowels: vowels))
    }

    static func chapters(_ html: String, depth: Int = 0) -> [Chapter] {
        let pattern = #"(?:<button[^>]*data-id=["'](\d+)["'][^>]*>\s*</button>\s*)?<a [^>]*href=["'][^"']*/book/\d+/(\d+)[^"']*["'][^>]*>(.*?)</a>"#
        return groups(html, pattern).compactMap { m -> Chapter? in
            guard let page = Int(m[2]), (1...10_000_000).contains(page) else { return nil }
            return Chapter(page: page, title: plain(m[3]), branch: Int(m[1]) ?? 0, depth: depth)
        }
    }

    static func card(_ home: String, firstPage: String) throws -> BookCard {
        let last = first(firstPage, #"/(\d+)#p1["'][^>]*aria-label=["']الصفحة الأخيرة"#)
        let content = home.between("فهرس الموضوعات</h2>", "<hr>").components(separatedBy: "<div class=\"betaka-index\"").first ?? ""
        let about = plain(content.replacingOccurrences(of: "<br ?/?>", with: "\n", options: .regularExpression))
        let toc = chapters(home.between("betaka-index", "</article>"))
        let parts = firstPage.between("رقم الجزء</li>", "</ul>")
        let volumes = groups(parts, #"<li>\s*<a href=["'][^"']*/(\d+)#p1["'][^>]*>(.*?)</a>\s*</li>"#).compactMap { m -> Chapter? in
            guard let n = Int(m[1]), (1...10_000_000).contains(n) else { return nil }
            return Chapter(page: n, title: plain(m[2]))
        }
        guard !last.isEmpty || firstPage.contains("رقم الصفحة") || (!about.isEmpty && firstPage.contains("#p1")) else {
            throw Fault("books")
        }
        let count = max(Int(last) ?? 1, toc.map(\.page).max() ?? 1)
        guard (1...10_000_000).contains(count) else { throw Fault("pages") }
        return BookCard(pages: count, about: about, chapters: toc, volumes: volumes)
    }

    static func hits(_ html: String) -> FoundPassages {
        let rows = html.components(separatedBy: "<article class=\"srch-result\">").dropFirst()
        let hits = rows.compactMap { article -> PassageHit? in
            guard let ref = groups(article, #"/book/(\d+)/(\d+)"#, limit: 1).first,
                  let b = Int(ref[1]), let p = Int(ref[2]), b > 0, (1...10_000_000).contains(p) else { return nil }
            let head = article.components(separatedBy: "</div>").first ?? ""
            let snippet = article.between("srch-snippet-text\">", "</span> <button").components(separatedBy: "</p>").first ?? ""
            let terms = groups(snippet, #"<em>(.*?)</em>"#).map { plain($0[1]) }
            return PassageHit(book: b, page: p, title: plain(head.between("text-primaryy\">", "</span>")),
                              author: plain(head.between("text-gray\">", "</span>")).trimmingCharacters(in: CharacterSet(charactersIn: "[]")),
                              place: ar(plain(head.between("srch-page-ref\">", "</span>")).trimmingCharacters(in: CharacterSet(charactersIn: "()"))),
                              snippet: String(plain(snippet).replacingOccurrences(of: "***", with: " … ").drop { " :،.؛-*)]".contains($0) }), terms: terms)
        }
        return FoundPassages(hits: hits, more: html.contains("bu_srch_more"))
    }
}
