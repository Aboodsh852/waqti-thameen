import Foundation

enum StudyMode: String, CaseIterable, Codable, Hashable, Identifiable, Sendable {
    case ask, page, explain, compare, words, people, hadith, summary, quiz
    var id: String { rawValue }
    var label: String {
        switch self {
        case .ask: return "اسأل الكتب"
        case .page: return "اسأل عن هذه الصفحة"
        case .explain: return "اشرح الصفحة"
        case .compare: return "قارن بكتب أخرى"
        case .words: return "معاني الكلمات"
        case .people: return "من الأعلام هنا؟"
        case .hadith: return "خرّج الأحاديث"
        case .summary: return "لخّص الصفحة"
        case .quiz: return "اختبر فهمي"
        }
    }
    var icon: String {
        switch self {
        case .ask: return "books.vertical"
        case .page: return "questionmark.bubble"
        case .explain: return "text.magnifyingglass"
        case .compare: return "arrow.left.arrow.right"
        case .words: return "character.book.closed"
        case .people: return "person.2"
        case .hadith: return "scroll"
        case .summary: return "text.alignright"
        case .quiz: return "checklist"
        }
    }
}

struct StudyPrompt: Hashable, Codable, Sendable {
    var text: String = ""
    var mode: StudyMode = .ask
    var deep = false
    var categories: [Int] = []
    var only: Book?
    var before = ""
    var book: Book?
    var page: Int = -1
    var pick = ""
    var pageText = ""
    var title: String { text.trimmed.or(mode.label) }
    var local: Bool { book?.local == true }

    // Keep an excerpt near the selected passage for long PDFs. Neither the request
    // nor its history entry needs to hold the rest of the document.
    private var pageExcerpt: String {
        let limit = 6800
        let text = pageText.trimmed
        let needle = pick.trimmed.clipped(220)
        guard text.utf16.count > limit, !needle.isEmpty, let hit = text.range(of: needle) else {
            return text.clipped(limit).trimmed
        }
        let ns = text as NSString
        let position = NSRange(hit, in: text).location
        let left = min(ns.length - limit, max(0, position - (limit - 900) / 2))
        let start = ns.rangeOfComposedCharacterSequence(at: left).location
        return ns.substring(from: start).clipped(limit).trimmed
    }

    var bounded: StudyPrompt {
        var copy = self
        copy.text = text.trimmed.clipped(600)
        copy.before = before.clipped(700)
        copy.pick = pick.clipped(900)
        copy.pageText = local ? pageExcerpt : ""
        copy.categories = Array(categories.prefix(12))
        return copy
    }

    var body: JSON {
        var result: JSON = ["q": text.trimmed.clipped(600), "mode": mode.rawValue]
        if deep { result["deep"] = true }
        if !categories.isEmpty { result["scope"] = ["cats": Array(categories.prefix(12))] }
        if let only, only.shamela > 0 { result["scope"] = ["books": [only.shamela]] }
        if !before.trimmed.isEmpty { result["before"] = before.clipped(700) }
        if let book {
            result["title"] = book.title.clipped(120)
            result["author"] = book.author.clipped(80)
            if book.shamela > 0, page >= 0 { result["page"] = ["book": book.shamela, "page": page + 1] }
            else if local && !pageText.isEmpty { result["text"] = pageExcerpt }
        }
        if !pick.trimmed.isEmpty { result["pick"] = pick.clipped(900) }
        return result
    }

    // Retain vowels, dates, scope, the previous answer and the selected passage.
    var cacheKey: Data {
        var payload = body
        var q = payload.str("q").trimmed
        while let last = q.last, "؟?!.".contains(last) { q.removeLast() }
        payload["q"] = q.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let categories = payload.obj("scope").ints("cats")
        if !categories.isEmpty {
            payload["scope"] = ["cats": categories.unique().sorted()]
        }
        if local {
            payload["localBook"] = book?.id ?? ""
            payload["localPage"] = page
        }
        return (try? payload.encoded()) ?? Data()
    }

    func follow(_ question: String, lead: String) -> StudyPrompt {
        var next = self
        next.text = question
        next.before = (title + ". " + lead).clipped(700)
        next.mode = book == nil ? .ask : .page
        return next
    }
}

struct Citation: Hashable, Sendable {
    let bookNumber: Int
    let page: Int
    let title: String
    let author: String
    let place: String
    let quote: String
    let number: Int
    let here: Bool

    init(_ item: JSON, field: String = "quote") {
        bookNumber = item.int("b")
        page = item.int("p")
        title = item.str("title")
        author = item.str("author")
        place = ar(item.str("at"))
        quote = item.str(field)
        number = item.int("n")
        here = item.flag("here")
    }

    var source: String {
        let label = place.trimmed.or(page > 0 ? "ص " + ar(page) : "")
        return [title.components(separatedBy: " - ").first ?? title, author, label]
            .filter { !$0.trimmed.isEmpty }.joined(separator: "، ")
    }

    var shared: String {
        let excerpt = quote.trimmed.isEmpty ? "" : "«\(quote.trimmed)»"
        return [excerpt, source].filter { !$0.isEmpty }.joined(separator: "\n")
    }

    func destination(catalog: Catalog, prompt: StudyPrompt) -> ReadingRequest? {
        if here, let book = prompt.book, prompt.page >= 0 {
            return ReadingRequest(book: book, spot: Spot(page: prompt.page), mark: quote)
        }
        guard bookNumber > 0, page > 0 else { return nil }
        let book = catalog.book(bookNumber) ?? Book(id: "sh-\(bookNumber)", title: title, author: author)
        return ReadingRequest(book: book, spot: Spot(page: page - 1), mark: quote)
    }
}

struct StudyPoint: Sendable {
    let text: String
    let sources: [Citation]
}

struct StudyQuiz: Sendable {
    let question: String
    let right: String
    let answers: [String]
    let cite: Citation
}

struct StudyReply: Sendable {
    let lead: String
    let points: [StudyPoint]
    let quiz: [StudyQuiz]
    let follow: [String]
    let seen: [Citation]
    let none: Bool
    let outside: Bool
    let plain: Bool
    let spent: Bool
    let pages: Int
    let books: Int

    init(_ j: JSON) {
        lead = j.str("lead")
        points = j.rows("points").map { p in
            StudyPoint(text: p.str("text"), sources: p.rows("cites").map { Citation($0) })
        }
        quiz = j.rows("quiz").compactMap { item in
            let right = item.str("right")
            let list = ([right] + item.strings("wrong")).filter { !$0.trimmed.isEmpty }.unique()
            guard list.count > 1, !right.isEmpty else { return nil }
            return StudyQuiz(question: item.str("q"), right: right, answers: list.shuffled(), cite: Citation(item.obj("cite")))
        }
        follow = j.strings("follow")
        seen = j.rows("seen").map { Citation($0, field: "text") }
        none = j.flag("none")
        outside = j.flag("outside")
        plain = j.flag("plain")
        spent = j.flag("spent")
        pages = j.obj("stats").int("pages")
        books = j.obj("stats").int("books")
    }

    func shared(title: String) -> String {
        let sections = points.map { p in
            ([p.text] + p.sources.map(\.shared).unique()).filter { !$0.isEmpty }.joined(separator: "\n")
        }
        return ([title, lead] + sections + ["وقتي ثمين"]).filter { !$0.isEmpty }.joined(separator: "\n\n")
    }
}

struct StudyEntry: Codable, Identifiable, Sendable {
    var id = UUID()
    var prompt: StudyPrompt
    var response: Data
    var day: String
}

struct StudyStage: Sendable {
    var title = "نفهم سؤالك"
    var detail = ""
    var sources: [Citation] = []

    mutating func receive(_ event: JSON) {
        if event.str("t") == "quote" {
            let cite = Citation(event)
            if sources.count < 8, !sources.contains(cite) { sources.append(cite) }
            return
        }
        switch event.str("s") {
        case "page": title = "نقرأ الصفحة"
        case "search": title = "نبحث في الكتب"
        case "read": title = "نقرأ المواضع"
        case "write": title = "نكتب الجواب من النصوص"
        case "check": title = "نطابق الاقتباسات بنصوص الصفحات"
        default: title = "نفهم سؤالك"
        }
        if !event.strings("phrases").isEmpty { detail = event.strings("phrases").prefix(4).joined(separator: "، ") }
        if event.int("pages") > 0 { detail = "\(ar(event.int("pages"))) صفحة من \(ar(event.int("books"))) كتاب" }
    }
}
