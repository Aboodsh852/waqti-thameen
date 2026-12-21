import Foundation

struct RecallHit: Identifiable, Sendable {
    let id: String
    let title: String
    let excerpt: String
    let score: Int
    let exact: Bool
    let entry: UUID?
    let mark: ReadingQuote?
}

/// Searches only the currently restored profile, without a network or model dependency.
/// A close match opens its original record and never supplies an answer for a new question.
enum ReadingRecall {
    private static let stops = Set("من في عن ما ماذا كيف لماذا متي اين اي هل الي علي هذا هذه ذلك هو هي لي كان كانت ان اذ بين ثم مع ماهو ماهي قال اشرح لم لن لا ولا الا غير ليس".components(separatedBy: " "))
    private static let negative = Set("لم لن لا ولا فلا ليس ليست الا غير دون ولم".components(separatedBy: " "))
    private static let prefixes = ["وال", "فال", "بال", "كال", "لل", "ال"]

    private static func folded(_ text: String) -> String {
        text.folded.latinDigits.split { !$0.isLetter && !$0.isNumber }.joined(separator: " ")
    }

    private static func keys(_ plain: String) -> [String] {
        plain.split(separator: " ").compactMap { part -> String? in
            let word = String(part)
            guard !stops.contains(word), word.count > 1 || word.first?.isNumber == true else { return nil }
            if word.count >= 5 && !word.contains(where: \.isNumber) {
                for p in prefixes where word.hasPrefix(p) && word.count - p.count >= 3 {
                    return String(word.dropFirst(p.count))
                }
            }
            return word
        }.unique()
    }

    private struct Needle {
        let phrase: String
        let words: [String]
        let numbers: [String]
        let polarity: [String]
        var available: Bool { phrase.count >= 2 && !words.isEmpty }

        init(_ value: String) {
            let plain = folded(value)
            let parts = plain.components(separatedBy: " ")
            phrase = plain
            words = Array(keys(plain).prefix(12))
            numbers = parts.filter { $0.contains(where: \.isNumber) }
            polarity = parts.filter { negative.contains($0) }
        }

        func score(_ text: String, title: Bool = false) -> Int {
            guard available, !text.isEmpty else { return 0 }
            let plain = folded(String(text.prefix(1260)))
            let all = plain.components(separatedBy: " ")
            guard numbers.allSatisfy({ all.contains($0) }) else { return 0 }
            if title && polarity != all.filter({ negative.contains($0) }) { return 0 }
            if !title && !polarity.allSatisfy({ all.contains($0) }) { return 0 }
            if plain == phrase { return 140 }
            if (" " + plain + " ").contains(" " + phrase + " ") { return 105 }
            let index = keys(plain)
            var count = 0, close = 0, last = -10
            for word in words {
                let prefix = word.count >= 4 && !word.contains(where: \.isNumber)
                if let i = index.firstIndex(where: { candidate in
                    candidate == word || (prefix && candidate.hasPrefix(word) && candidate.count <= word.count + 2)
                }) {
                    count += 1
                    if i == last + 1 { close += 1 }
                    last = i
                }
            }
            guard count > 0, words.count == 1 || count >= 2, count * 3 >= words.count * 2 else { return 0 }
            return 76 * count / words.count + min(12, close * 4)
        }
    }

    static func find(_ prompt: StudyPrompt, history: [StudyEntry], marks: [ReadingQuote]) -> [RecallHit] {
        let needle = Needle(prompt.text)
        let key = prompt.cacheKey
        let book = prompt.only?.id
        var results = [RecallHit]()
        var seen = Set<String>()
        for entry in history.prefix(60) {
            if Task.isCancelled { return [] }
            let q = entry.prompt
            let exact = !key.isEmpty && q.cacheKey == key
            guard exact || (needle.available && prompt.categories.isEmpty),
                  let data = try? JSON.decode(entry.response) else { continue }
            let r = StudyReply(data)
            guard !r.none, !r.plain else { continue }
            let sameBook = book == nil || book == q.only?.id || book == q.book?.id
            let score = sameBook ? needle.score(q.text, title: true) : 0
            var best = 0
            var line = ""
            for point in r.points.prefix(12) {
                for citation in point.sources.prefix(4) {
                    if let book, book != "sh-\(citation.bookNumber)", !(citation.here && q.book?.id == book) { continue }
                    let match = needle.score(citation.quote)
                    if match > best { best = match; line = citation.quote }
                }
            }
            guard exact || best > 0 || score > 0 else { continue }
            let excerpt = line.or(r.lead.or(r.points.first?.text ?? ""))
            guard seen.insert("r|" + excerpt.or(q.title)).inserted || exact else { continue }
            results.append(RecallHit(id: entry.id.uuidString, title: q.title, excerpt: excerpt,
                                     score: exact ? 500 : max(score + 9, best), exact: exact, entry: entry.id, mark: nil))
        }
        if needle.available && prompt.categories.isEmpty {
            for mark in marks.prefix(160) where book == nil || mark.book == book {
                if Task.isCancelled { return [] }
                let score = max(needle.score(mark.text), needle.score(mark.thought) - 5)
                if score > 0, seen.insert("m|" + mark.text).inserted {
                    results.append(RecallHit(id: "mark-" + mark.id, title: mark.title, excerpt: mark.text,
                                             score: score + 4, exact: false, entry: nil, mark: mark))
                }
            }
        }
        return Array(results.sorted { $0.score > $1.score }.prefix(3))
    }
}
