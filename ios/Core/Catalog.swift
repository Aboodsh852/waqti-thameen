import Foundation

struct Book: Hashable, Codable, Identifiable, Sendable {
    let id: String
    let title: String
    var author = ""
    var url = ""
    var topic = ""
    var category = 0
    var death = 0
    var length = 0
    var volumes = 1

    var shamela: Int {
        guard id.hasPrefix("sh-"), let n = Int(id.dropFirst(3)), (1...2_147_483_647).contains(n) else { return 0 }
        return n
    }

    var century: Int { death > 0 ? (death - 1) / 100 + 1 : 0 }
    var pdf: Bool { id.hasPrefix("pdf-") }
    var txt: Bool { id.hasPrefix("txt-") }
    var local: Bool { pdf || txt }
    var paper: Bool { id.hasPrefix("own-") }
    var readable: Bool { shamela > 0 || local }
    var shortTitle: String {
        title.components(separatedBy: " - ").first?.components(separatedBy: " = ").first ?? title
    }
    var byline: String {
        [author, death > 0 ? "ت \(ar(death)) هـ" : ""].filter { !$0.isEmpty }.joined(separator: " · ")
    }
    var json: JSON {
        ["id": id, "title": title, "author": author, "url": url, "topic": topic, "len": length]
    }

    static func from(_ j: JSON) -> Book? {
        guard j.str("id").fileKey, !j.str("title").trimmed.isEmpty else { return nil }
        return Book(id: j.str("id"), title: j.str("title"), author: j.str("author"),
                    url: j.str("url"), topic: j.str("topic"), length: max(0, j.int("len")))
    }
}

struct DirectoryGroup: Codable, Hashable, Identifiable, Sendable {
    let title: String
    let subtitle: String
    let numbers: [Int]
    var id: String { title }
}

struct BookDirectory: Codable, Sendable {
    let categories: [String]
    let centuries: [String]
    let halls: [DirectoryGroup]
    let trails: [DirectoryGroup]

    static let empty = BookDirectory(categories: [], centuries: [], halls: [], trails: [])
}

struct Gem: Identifiable, Sendable {
    let book: String
    let page: Int
    let place: String
    let text: String
    var id: String { "\(book).\(page).\(text)" }
}

enum SearchField: String, CaseIterable, Identifiable, Sendable {
    case both = "الكل"
    case title = "العنوان"
    case author = "المؤلف"
    var id: String { rawValue }
}

struct Catalog: Sendable {
    let directory: BookDirectory
    let books: [Book]
    let gems: [Gem]
    private let lookup: [String: Int]
    private let titles: [String]
    private let authors: [String]
    private let counts: [Int: Int]

    static let empty = Catalog(directory: .empty, books: [], gems: [], lookup: [:], titles: [], authors: [], counts: [:])

    static func load() throws -> Catalog {
        guard let url = Assets.url("Directory", "json") else { throw Fault("file") }
        let features = try JSONDecoder().decode(BookDirectory.self, from: Data(contentsOf: url))
        let lines = Assets.text("shamela", "tsv").split(whereSeparator: \.isNewline)
        var books = [Book]()
        var titles = [String]()
        var authors = [String]()
        var counts = [Int: Int]()
        var lookup = [String: Int]()
        books.reserveCapacity(lines.count)
        for line in lines {
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard fields.count >= 7, let cat = Int(fields[3]),
                  let category = features.categories[safe: cat] else { continue }
            let book = Book(id: "sh-" + fields[0], title: String(fields[1]), author: String(fields[2]),
                            topic: category, category: cat, death: Int(fields[4]) ?? 0,
                            length: Int(fields[5]) ?? 0, volumes: Int(fields[6]) ?? 1)
            guard book.shamela > 0, lookup[book.id] == nil else { continue }
            counts[cat, default: 0] += 1
            lookup[book.id] = books.count
            books.append(book)
            titles.append(book.title.folded)
            authors.append(book.author.folded)
        }
        guard !books.isEmpty else { throw Fault("file") }
        let gems = Assets.text("gems", "tsv").split(whereSeparator: \.isNewline).compactMap { line -> Gem? in
            let f = line.split(separator: "\t", maxSplits: 3)
            guard f.count == 4, let n = Int(f[1]), n > 0 else { return nil }
            return Gem(book: "sh-" + f[0], page: n - 1, place: String(f[2]), text: String(f[3]))
        }
        return Catalog(directory: features, books: books, gems: gems, lookup: lookup,
                       titles: titles, authors: authors, counts: counts)
    }

    func book(_ id: String) -> Book? { lookup[id].flatMap { books[safe: $0] } }
    func book(_ n: Int) -> Book? { book("sh-\(n)") }
    func count(in categories: [Int]) -> Int { categories.reduce(0) { $0 + (counts[$1] ?? 0) } }

    func find(_ query: String, field: SearchField = .both, categories: [Int] = [],
              century: Int? = nil, shortOnly: Bool = false, limit: Int = 60) -> [Book] {
        let words = query.folded.split(whereSeparator: \.isWhitespace).map(String.init)
        let full = words.joined(separator: " ")
        var matches = [(score: Int, index: Int)]()
        for i in books.indices {
            if i.isMultiple(of: 128), Task.isCancelled { return [] }
            let b = books[i]
            if !categories.isEmpty && !categories.contains(b.category) { continue }
            if let century, b.century != century { continue }
            if shortOnly && (b.length <= 0 || b.length > 150) { continue }
            if words.isEmpty { matches.append((0, i)); continue }
            let key: String
            switch field {
            case .both: key = titles[i] + " " + authors[i]
            case .title: key = titles[i]
            case .author: key = authors[i]
            }
            guard words.allSatisfy({ key.contains($0) }) else { continue }
            let score = key.hasPrefix(full) ? 0 : key.contains(full) ? 1 : 2
            matches.append((score * 1000 + b.title.utf16.count, i))
        }
        if !words.isEmpty { matches.sort { ($0.score, $0.index) < ($1.score, $1.index) } }
        return matches.prefix(max(limit, 0)).map { books[$0.index] }
    }
}
