import Foundation

struct BookMatch: Hashable, Sendable, Identifiable {
    let spot: Spot
    let length: Int
    let text: String
    var remote = false
    var id: Spot { spot }
    var range: NSRange { NSRange(location: spot.offset, length: length) }
    var excerpt: (String, String, String) {
        guard let bounds = Range(range, in: text) else { return (text.clipped(120), "", "") }
        let leading = text[..<bounds.lowerBound]
        let trailing = text[bounds.upperBound...]
        return ((leading.count > 40 ? "… " : "") + leading.suffix(40), String(text[bounds]),
                String(trailing.prefix(80)) + (trailing.count > 80 ? " …" : ""))
    }
}

struct SearchTrail: Equatable {
    let origin: Spot
    let results: [BookMatch]
    var index: Int
    var current: BookMatch? { results[safe: index] }
}

enum TextSearch {
    static func key(_ text: String) -> String {
        text.folded.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    // An Arabic glyph may collapse into a base letter, or expand into several words.
    // Map every normalized UTF-16 unit back to the entire original grapheme cluster.
    static func ranges(in text: String, key needle: String, limit: Int = .max) -> [NSRange] {
        guard !needle.isEmpty, !text.isEmpty, limit > 0, key(text).contains(needle) else { return [] }
        var normalized = ""
        var offsets = [NSRange]()
        var original = 0
        var pendingSpace: NSRange?
        offsets.reserveCapacity(text.utf16.count)
        for character in text {
            let raw = String(character)
            let range = NSRange(location: original, length: raw.utf16.count)
            original += range.length
            for u in raw.lowercased().decomposedStringWithCompatibilityMapping.unicodeScalars {
                guard let folded = Arabic.fold(u) else { continue }
                if CharacterSet.whitespacesAndNewlines.contains(folded) {
                    if !normalized.isEmpty { pendingSpace = pendingSpace.map { NSUnionRange($0, range) } ?? range }
                    continue
                }
                if let space = pendingSpace {
                    normalized += " "
                    offsets.append(space)
                    pendingSpace = nil
                }
                normalized.unicodeScalars.append(folded)
                offsets.append(contentsOf: repeatElement(range, count: folded.utf16.count))
            }
        }
        let haystack = normalized as NSString
        var cursor = 0
        var output = [NSRange]()
        while cursor < haystack.length, output.count < limit {
            let span = NSRange(location: cursor, length: haystack.length - cursor)
            let hit = haystack.range(of: needle, options: .literal, range: span)
            guard hit.location != NSNotFound, hit.length > 0, NSMaxRange(hit) <= offsets.count else { break }
            cursor = NSMaxRange(hit)
            let actual = NSUnionRange(offsets[hit.location], offsets[cursor - 1])
            if output.last != actual { output.append(actual) }
        }
        return output
    }

    static func matches(_ leaf: Leaf, key: String, limit: Int) -> [BookMatch] {
        var matches: [BookMatch] = []
        for (index, paragraph) in leaf.paragraphs.enumerated() {
            if matches.count >= limit || Task.isCancelled { break }
            let text = paragraph.text
            for range in ranges(in: text, key: key, limit: limit - matches.count) {
                let spot = Spot(page: leaf.id - 1, paragraph: index, offset: range.location)
                matches.append(BookMatch(spot: spot, length: range.length, text: text))
            }
        }
        return matches
    }
}
