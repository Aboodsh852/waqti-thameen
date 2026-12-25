import Foundation

extension Store {
    var books: [Book] {
        if let cachedBooks { return cachedBooks }
        var seen = Set<String>()
        let parsed = data.rows("custom").compactMap { entry -> Book? in
            guard let b = Book.from(entry), b.readable || b.paper || b.id.hasPrefix("club-"),
                  seen.insert(b.id).inserted else { return nil }
            return catalog.book(b.id) ?? b
        }
        cachedBooks = parsed
        return parsed
    }

    func find(_ id: String) -> Book? {
        guard !id.isEmpty else { return nil }
        return catalog.book(id) ?? books.first { $0.id == id }
    }

    var recent: [Book] {
        ([data.str("last")] + data.str("recent").split(separator: ",").map(String.init))
            .unique().compactMap { find($0) }
    }

    var current: Book? { recent.first { $0.readable && !done($0) } }
    var finished: Int { books.filter { done($0) }.count }

    func saved(_ book: Book) -> Bool { data.flag("saved-" + book.id) }
    func done(_ book: Book) -> Bool { data.flag("done-" + book.id) }
    func position(_ book: Book) -> Int { max(0, data.int("pos-" + book.id)) }
    func total(_ book: Book) -> Int { max(0, data.int("total-" + book.id)) }
    func progress(_ book: Book) -> Double {
        let n = total(book)
        guard n > 0, data["pos-" + book.id] != nil else { return 0 }
        return min(1, Double(position(book) + 1) / Double(n))
    }

    func pace(_ book: Book) -> Int {
        let n = data.int("bp-" + book.id)
        return n >= 4 ? max(0, data.int("bs-" + book.id)) / n : 0
    }

    func markers(_ book: Book) -> [Int] {
        data.str("marks-" + book.id).split(separator: ",").compactMap { Int($0) }
            .filter { $0 >= 0 && $0 < 2_147_483_647 }.unique().sorted()
    }

    func toggleMark(_ book: Book, page: Int) {
        var set = markers(book)
        if set.contains(page) { set.removeAll { $0 == page } } else { set.append(page) }
        edit { shelf in
            shelf.include(book)
            shelf["marks-" + book.id] = set.suffix(100).map { String($0) }.joined(separator: ",")
        }
    }

    func save(_ book: Book, on: Bool? = nil) {
        edit { shelf in
            shelf.include(book)
            shelf["saved-" + book.id] = on ?? !saved(book)
        }
    }

    func finish(_ book: Book, on: Bool) {
        edit { shelf in
            shelf.include(book)
            shelf["done-" + book.id] = on
        }
    }

    func note(_ book: Book, _ text: String) {
        edit { shelf in
            shelf.include(book)
            shelf["note-" + book.id] = text.clipped(6000)
        }
    }

    func setPosition(_ book: Book, spot: Spot, count: Int, vowels: Int = 1) {
        guard count > 0 else { return }
        let p = spot.page.bounded(0...(count - 1))
        let q = max(0, spot.paragraph)
        let offset = max(0, spot.offset)
        let previous = data.obj("spot-" + book.id)
        if data.str("last") == book.id && position(book) == p && total(book) == count &&
            previous.int("p", -1) == p && previous.int("q", -1) == q &&
            previous.int("at", -1) == offset && previous.int("v", -1) == vowels { return }
        edit { shelf in
            shelf.touch(book)
            shelf["pos-" + book.id] = p
            shelf["total-" + book.id] = count
            shelf["spot-" + book.id] = ["p": p, "q": q, "at": offset, "v": vowels]
        }
    }

    func readerSpot(_ book: Book, vowels: Int) -> Spot {
        let p = position(book)
        let j = data.obj("spot-" + book.id)
        guard j.int("p", -1) == p else { return Spot(page: p) }
        return Spot(page: p, paragraph: max(0, j.int("q")), offset: j.int("v") == vowels ? max(0, j.int("at")) : 0)
    }

    func plan(_ book: Book) -> ReadingPlan? { ReadingPlan(data.obj("plan-" + book.id)) }

    func setPlan(_ book: Book, days: Int, count: Int) {
        guard count > 0, days > 0 else { return }
        edit { shelf in
            shelf.touch(book)
            shelf["total-" + book.id] = count
            shelf["plan-" + book.id] = ["s": day, "t": count - 1, "d": days] as JSON
            shelf["open-\(day)-\(book.id)"] = position(book)
        }
    }

    func removePlan(_ book: Book) { edit { $0["plan-" + book.id] = nil } }

    func target(_ book: Book) -> Int? {
        plan(book)?.target(day: day, opened: max(0, data.int("open-\(day)-\(book.id)", position(book))))
    }

    func paperBook(title: String, author: String, pages: Int) -> Book {
        let b = Book(id: "own-" + UUID().uuidString.lowercased(), title: title.trimmed.clipped(140),
                     author: author.trimmed.clipped(100), topic: "كتاب ورقي", length: max(0, pages))
        edit { shelf in
            shelf.touch(b)
            if pages > 0 { shelf["total-" + b.id] = pages }
        }
        return b
    }

    func reach(_ book: Book, page: Int) {
        refreshDay()
        guard book.paper, page > 0 else { return }
        let count = book.length > 0 ? book.length : max(page, total(book))
        let now = min(page, count)
        let before = data["pos-" + book.id] == nil ? 0 : position(book) + 1
        edit(totalsChanged: true) { shelf in
            shelf.touch(book)
            shelf["pos-" + book.id] = now - 1
            shelf["total-" + book.id] = count
            if now > before {
                shelf.increment("pg-" + day, by: min(400, now - before))
                shelf.increment("bp-" + book.id, by: now - before)
            }
            if book.length > 0 && now >= book.length { shelf["done-" + book.id] = true }
        }
    }

    var racks: [Rack] {
        data.rows("racks").map { Rack(name: $0.str("n"), books: $0.strings("b").unique()) }
    }

    func toggleRack(_ name: String, book: Book) {
        let title = name.trimmed.clipped(42)
        guard !title.isEmpty else { return }
        var list = racks
        if !list.contains(where: { $0.name == title }) {
            guard list.count < 30 else { show("يمكنك إنشاء ٣٠ رفًّا."); return }
            list.append(Rack(name: title, books: []))
        }
        guard let i = list.firstIndex(where: { $0.name == title }) else { return }
        if list[i].books.contains(book.id) { list[i].books.removeAll { $0 == book.id } }
        else if list[i].books.count < 200 { list[i].books.append(book.id) }
        else { show("يمتلئ الرف عند ٢٠٠ كتاب."); return }
        edit { shelf in
            shelf.include(book)
            shelf["racks"] = list.map(\.json)
        }
    }

    func dropRack(_ name: String) {
        edit { $0["racks"] = racks.filter { $0.name != name }.map(\.json) }
    }

    var quotes: [ReadingQuote] {
        if let cachedQuotes { return cachedQuotes }
        let parsed = data.rows("quotes").map(ReadingQuote.init)
        cachedQuotes = parsed
        return parsed
    }

    func matchingQuote(_ book: Book, spot: Spot, start: Int, end: Int, text: String) -> ReadingQuote? {
        let excerpt = text.clipped(ReadingQuote.limit)
        return quotes.first { quote in
            guard quote.book == book.id, quote.page == spot.page, quote.paragraph == spot.paragraph,
                  quote.start == start, quote.end == end else { return false }
            // Two selections can start on exactly the same line and end in different paragraphs.
            if excerpt.contains("\n") || quote.text.contains("\n") { return quote.text == excerpt }
            return true
        }
    }

    var due: [ReadingQuote] { Array(quotes.filter { $0.nextReview <= day }.prefix(20)) }

    @discardableResult
    func quote(_ book: Book, spot: Spot, place: String, text: String, color: Int,
               start: Int = -1, end: Int = -1, fragments: [QuoteFragment] = []) -> String {
        let existing = matchingQuote(book, spot: spot, start: start, end: end, text: text)
        let id = existing?.id ?? String(UUID().uuidString.prefix(12))
        // What lies wholly under the new highlight and has no thought written about it melts into it.
        let under = Set(fragments.isEmpty ? [] : quotes.filter { old in
            old.id != id && old.book == book.id && old.thought.trimmed.isEmpty && old.fragments.allSatisfy { part in
                fragments.contains { $0.page == part.page && $0.paragraph == part.paragraph && (start < 0 && fragments.count == 1 ||
                    part.start >= 0 && $0.start <= part.start && $0.end >= part.end) }
            }
        }.map(\.id))
        let previous = data.rows("quotes").filter { !under.contains($0.str("i")) }
        let room = previous.reduce(text.utf16.count) { $0 + $1.str("x").utf16.count }
        guard existing != nil || previous.count < 500 && room <= 300_000 else {
            show("امتلأ دفتر المقتطفات. احذف بعضها ثم ظلّل")
            return ""
        }
        var item: JSON = previous.first { $0.str("i") == id } ?? [:]
        let values: JSON = [
            "i": id, "b": book.id, "t": book.title.clipped(90), "a": book.author.clipped(60),
            "p": spot.page, "q": spot.paragraph, "n": place, "x": text.clipped(ReadingQuote.limit),
            "c": color.bounded(0...3), "s": start, "e": end, "d": day, "k": existing?.thought ?? ""
        ]
        item.merge(values) { _, new in new }
        item["anchors"] = fragments.count > 1 ? QuoteFragment.decode(fragments.prefix(420).map(\.metadata), text: text.clipped(ReadingQuote.limit)).map(\.metadata) : nil
        edit { shelf in
            shelf.include(book)
            shelf["quotes"] = Array(([item] + previous.filter { $0.str("i") != id }).prefix(500))
            if existing == nil { shelf.increment("qt-" + day) }
        }
        return id
    }

    /// The highlights that the selection touches.
    func quotes(under selection: PassageSelection, in book: Book) -> [ReadingQuote] {
        quotes.filter { quote in
            quote.book == book.id && quote.fragments.contains { part in
                selection.fragments.contains { $0.page == part.page && $0.paragraph == part.paragraph &&
                    (part.start < 0 || $0.start < part.end && part.start < $0.end) }
            }
        }
    }

    func dropQuote(_ id: String) {
        edit { $0["quotes"] = data.rows("quotes").filter { $0.str("i") != id } }
    }

    func thought(_ id: String, text: String) {
        var rows = data.rows("quotes")
        guard let i = rows.firstIndex(where: { $0.str("i") == id }) else { return }
        rows[i]["k"] = text.clipped(400)
        set("quotes", rows)
    }

    func reviewed(_ id: String, kept: Bool) {
        var rows = data.rows("quotes")
        guard let i = rows.firstIndex(where: { $0.str("i") == id }) else { return }
        let level = kept ? (rows[i].int("rl") + 1).bounded(0...5) : 0
        rows[i]["rl"] = level
        rows[i]["rv"] = Day.shift(day, [1, 3, 7, 16, 35, 90][level])
        edit { shelf in
            shelf["quotes"] = rows
            shelf.increment("reviews")
        }
    }
}

extension Dictionary where Key == String, Value == Any {
    mutating func include(_ book: Book) {
        guard !book.id.hasPrefix("club-") else { return }
        var custom = rows("custom")
        if !custom.contains(where: { $0.str("id") == book.id }) {
            custom.append(book.json)
            self["custom"] = custom
        }
    }

    mutating func touch(_ book: Book) {
        include(book)
        self["last"] = book.id
        let ids = [book.id] + str("recent").split(separator: ",").map(String.init)
        self["recent"] = ids.unique().prefix(16).joined(separator: ",")
    }
}
