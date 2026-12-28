import Foundation

enum StudyMode: String, CaseIterable, Codable, Hashable, Identifiable, Sendable {
    case ask, page, explain, compare, words, people, hadith, summary, quiz, heirs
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
        case .heirs: return "قسمة تركة"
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
        case .heirs: return "person.3"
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
    /// the heirs as the reader set them, and the estate; missing in questions kept before there was a table for them
    var heirs: [String: Int]?
    var sum: Double?
    var unit: String?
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
        if let heirs { result["heirs"] = heirs }
        if let sum, sum > 0 { result["sum"] = ["n": sum, "unit": unit ?? ""] as JSON }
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
    /// the chapter of the book in which the passage stands
    let chapter: String
    let fatwa: Bool
    /// the page of the source on the web, and the house it was taken through
    let link: URL?
    let via: String

    init(_ item: JSON, field: String = "quote") {
        bookNumber = item.int("b")
        page = item.int("p")
        title = item.str("title")
        author = item.str("author")
        place = ar(item.str("at"))
        quote = item.str(field)
        number = item.int("n")
        here = item.flag("here")
        chapter = item.str("chapter").trimmed
        fatwa = item.str("of") == "fatwa"
        link = item.str("url").hasPrefix("https://") ? URL(string: item.str("url")) : nil
        via = item.str("via")
    }

    var inLibrary: Bool { here || (bookNumber > 0 && page > 0) }
    var opens: Bool { inLibrary || link != nil }

    /// the house and the number of the fatwa, or the author of the book
    var house: String { [author, place].filter { !$0.trimmed.isEmpty }.joined(separator: "، ") }

    var source: String {
        // the number of a page inside the library is not its printed number, so it is never shown in its place
        return [title.components(separatedBy: " - ").first ?? title, author, place.trimmed]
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
    /// rest (the part another text answers), proof, more, school, book or fatwa; empty in answers of the older kind
    var kind = ""
    var note = ""
    var verdict = ""
}

/// A verse in the drawing of the mushaf. It is shown only in the Hafs face.
struct StudyVerse: Sendable {
    let name: String
    let number: Int
    let text: String
    init(_ j: JSON) { name = j.str("name"); number = j.int("aya"); text = j.str("text") }
}

/// An heir: the share in the words of the jurists, and the parts of the whole.
struct StudyHeir: Sendable {
    let who: String
    let count: Int
    let share: String
    let why: String
    let parts: Int
    let percent: Double
    let money: String
    let moneyEach: String
    init(_ j: JSON) {
        who = j.str("who"); count = j.int("n", 1); share = j.str("share"); why = j.str("why"); parts = j.int("parts")
        percent = (j["percent"] as? NSNumber)?.doubleValue ?? 0; money = j.str("money"); moneyEach = j.str("moneyEach")
    }
}

/// One way of dividing an estate, and those whom it leaves out, each with the reason.
struct StudyDivision: Sendable {
    let name: String
    let total: Int
    let heirs: [StudyHeir]
    let barred: [String]
    init(_ j: JSON) {
        name = j.str("name"); total = j.int("total"); heirs = j.rows("table").map(StudyHeir.init)
        barred = j.rows("barred").map { "\($0.str("who")): \($0.str("why"))" }
    }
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
    /// sure: the asker's own matter; near: the nearest in the books; far: a neighbouring matter; books: passages without a fatwa
    let level: String
    /// the tool that answered: quran, hadith, saying, people, words, heirs, compare, explain, summary or page; empty for a question of law
    let kind: String
    /// it was not taken from the reader's questions
    let free: Bool
    let note: String
    let by: String
    let beyond: String
    /// a question that holds several: which of them the text answers
    let parts: [(ask: String, told: Bool)]
    let name: String
    let years: String
    let word: String
    let issue: String
    let hadith: String
    let grade: String
    let saying: String
    let own: Citation?
    let verses: [StudyVerse]
    let division: StudyDivision?
    let other: StudyDivision?
    let unit: String
    let sum: String
    let notes: [String]
    let womb: [String]
    /// the books shown differ in this matter: no one saying is called the answer
    let split: Bool
    let from: Citation?
    let asked: String
    let quiz: [StudyQuiz]
    let follow: [String]
    let seen: [Citation]
    let none: Bool
    let outside: Bool
    let plain: Bool
    let spent: Bool
    let pages: Int
    let books: Int
    /// everything that was searched: the books and the fatwas of the library
    let allBooks: Int
    let allFatwas: Int

    // The reader may have cached a response before books-only mode.
    private static let modernFatwaBooks: Set<Int> = [107,287,432,635,663,815,879,894,900,1156,1425,1436,1611,1708,2300,4382,4482,6351,6394,7470,7524,7686,7687,8380,8381,8476,8599,8612,8613,9087,9209,9924,10517,11377,11378,12064,12293,12838,14242,14260,14566,20771,21537,21576,21760,21771,21772,26332,27107,30275,30908,30944,31086,31088,31225,31226,31252,31267,31475,36570,36575,36975,96334,96784,142186]
    private static func readingCopy(_ input: JSON) -> JSON {
        guard input.str("kind").isEmpty else { return input }
        func blocked(_ c: JSON) -> Bool {
            ["author", "title", "url", "quote"].contains { field in
                let t = c.str(field).replacingOccurrences(of: "إ", with: "ا").replacingOccurrences(of: "أ", with: "ا")
                return t.contains("دار الافتاء المصرية") || t.lowercased().contains("dar-alifta.")
            }
        }
        func modern(_ c: JSON) -> Bool {
            ["web","fatwa"].contains(c.str("of")) || modernFatwaBooks.contains(c.int("b")) ||
                c.str("at").trimmed.hasPrefix("فتوى ") ||
                ["اسلام ويب","الاسلام سؤال وجواب"].contains(c.str("author").trimmed.replacingOccurrences(of: "إ", with: "ا"))
        }
        var copy = input
        var extra: JSON?
        var lost = false
        var kept: [JSON] = []
        for var p in input.rows("points") {
            let cites = p.rows("cites")
            let allowed = cites.filter { !blocked($0) && !modern($0) }
            if allowed.count != cites.count && p.str("kind") == "rest" { lost = true }
            if extra == nil { extra = cites.first { modern($0) && !blocked($0) } }
            if !allowed.isEmpty || cites.isEmpty {
                p["cites"] = allowed
                kept.append(p)
            }
        }
        if var from = input["from"] as? JSON, blocked(from) || modern(from) {
            if !blocked(from) {
                if from.str("quote").isEmpty { from["quote"] = input.str("lead") }
                extra = from
            }
            copy["from"] = nil
            copy["lead"] = ""
            copy["asked"] = ""
            copy["by"] = ""
            lost = true
        }
        if lost {
            copy["level"] = copy["from"] == nil ? "books" : "near"
            copy["split"] = false
            copy["parts"] = nil
            if copy.str("note").isEmpty { copy["note"] = "لم يثبت من الكتب جواب كامل لهذه الصورة." }
        }
        if let extra { kept.append(["kind":"fatwa", "text":"للاستئناس", "cites":[extra]]) }
        copy["points"] = kept
        return copy
    }

    init(_ input: JSON) {
        let j = Self.readingCopy(input)
        lead = j.str("lead")
        points = j.rows("points").map { p in
            StudyPoint(text: p.str("text"), sources: p.rows("cites").map { Citation($0) }, kind: p.str("kind"), note: p.str("note"), verdict: p.str("verdict"))
        }
        level = j.str("level")
        kind = j.str("kind")
        free = j.flag("free")
        note = j.str("note")
        by = j.str("by")
        beyond = j.str("beyond")
        parts = (j["parts"] as? [[Any]] ?? []).compactMap { p in (p.first as? String).map { ($0, (p.last as? Bool) ?? false) } }
        name = j.str("name")
        years = j.str("years")
        word = j.str("word")
        issue = j.str("issue")
        hadith = j.str("hadith")
        grade = j.str("grade")
        saying = j.str("saying")
        own = j["own"] is JSON ? Citation(j.obj("own")) : nil
        verses = j.rows("verse").map(StudyVerse.init)
        division = j.str("kind") == "heirs" ? StudyDivision(j) : nil
        other = j["other"] is JSON ? StudyDivision(j.obj("other")) : nil
        unit = j.str("unit")
        sum = j.str("sum")
        notes = j.strings("notes") + j.strings("took")
        womb = j.strings("womb")
        split = j.flag("split")
        from = j["from"] is JSON ? Citation(j.obj("from")) : nil
        asked = j.str("asked")
        quiz = j.rows("quiz").compactMap { item in
            let right = item.str("right")
            let list = ([right] + item.strings("wrong")).filter { !$0.trimmed.isEmpty }.unique()
            guard list.count > 1, !right.isEmpty else { return nil }
            return StudyQuiz(question: item.str("q"), right: right, answers: list.shuffled(), cite: Citation(item.obj("cite")))
        }
        follow = j.strings("follow").unique()
        seen = j.rows("seen").map { Citation($0, field: "text") }
        none = j.flag("none")
        outside = j.flag("outside")
        plain = j.flag("plain")
        spent = j.flag("spent")
        pages = j.obj("stats").int("pages")
        books = j.obj("stats").int("books")
        allBooks = j.obj("stats").obj("of").int("books")
        allFatwas = j.obj("stats").obj("of").int("fatwas")
    }

    func shared(title: String) -> String {
        let sections = points.map { p in
            ([p.text] + p.sources.map(\.shared).unique()).filter { !$0.isEmpty }.joined(separator: "\n")
        }
        let origin = from.map { "[" + [$0.title, $0.house].filter { !$0.isEmpty }.joined(separator: "، ") + "]" } ?? ""
        let quran = verses.map { "﴿\($0.text)﴾ [\($0.name): \(ar($0.number))]" }
        let shares = (division?.heirs ?? []).map { "\($0.who): \($0.share)، \(ar($0.parts)) من \(ar(division?.total ?? 0))" + ($0.money.isEmpty ? "" : " = \($0.money) \(unit)") }
        return ([title] + quran + [lead, origin] + shares + sections + ["وقتي ثمين"]).filter { !$0.isEmpty }.joined(separator: "\n\n")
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
    /// 0 the question, 1 the search, 2 the reading, 3 the review
    var step = 0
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
        case "read": title = "نقرأ ما وجدنا"
        case "write": title = sources.isEmpty ? "نختار الجواب من النصوص" : "وجدنا هذا، ونكتب الجواب"
        case "check": title = "نراجع الجواب على سؤالك"
        default: title = "نفهم سؤالك"
        }
        step = ["search": 1, "read": 2, "write": 2, "check": 3][event.str("s")] ?? step
        if !event.strings("phrases").isEmpty { detail = event.strings("phrases").prefix(4).joined(separator: "، ") }
        if event.int("pages") > 0 { detail = "\(pagesCounted(event.int("pages"))) من \(booksCounted(event.int("books")))" }
    }
}
