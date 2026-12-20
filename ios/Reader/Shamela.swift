import Foundation

struct StoredBook: Identifiable, Sendable {
    let id: Int
    let count: Int
    let bytes: Int64
}

actor Shamela {
    static let shared = Shamela()

    private let root: URL
    private var cards = [Int: BookCard]()
    private var cardJobs = [Int: Task<BookCard, Error>]()
    private var pageJobs = [String: Task<Data, Error>]()
    private var generation = [Int: Int]()
    private var memory = [String: Leaf]()
    private var order = [String]()

    init(root: URL? = nil) {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        self.root = root ?? (support ?? FileManager.default.temporaryDirectory).appendingPathComponent("Shamela", isDirectory: true)
    }

    private func folder(_ book: Int) -> URL { root.appendingPathComponent(String(book), isDirectory: true) }
    private func file(_ book: Int, _ page: Int) -> URL { folder(book).appendingPathComponent("\(page).json") }

    private func preserve(_ bytes: Data, at url: URL) throws {
        var directory = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? directory.setResourceValues(values)
        try bytes.write(to: url, options: .atomic)
    }

    func available(_ book: Int) -> [Int] {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: folder(book).path)) ?? []
        return files.compactMap { name -> Int? in
            guard name.hasSuffix(".json"), let n = Int(name.dropLast(5)), (1...10_000_000).contains(n) else { return nil }
            return n
        }.sorted()
    }

    func has(_ book: Int, page: Int) -> Bool {
        FileManager.default.fileExists(atPath: file(book, page).path)
    }

    func storage() -> [StoredBook] {
        let dirs = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
        let manager = FileManager.default
        return dirs.compactMap { name -> StoredBook? in
            guard let id = Int(name), id > 0 else { return nil }
            let contents = (try? manager.contentsOfDirectory(at: folder(id), includingPropertiesForKeys: [.fileSizeKey])) ?? []
            var size: Int64 = 0
            var pages = 0
            for file in contents where file.pathExtension == "json" {
                if let n = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize { size += Int64(n) }
                if Int(file.deletingPathExtension().lastPathComponent) != nil { pages += 1 }
            }
            return StoredBook(id: id, count: pages, bytes: size)
        }.sorted { $0.bytes > $1.bytes }
    }

    func forget(_ book: Int) throws {
        guard book > 0 else { throw Fault("invalid") }
        generation[book, default: 0] &+= 1
        cardJobs[book]?.cancel()
        cardJobs[book] = nil
        cards[book] = nil
        let prefix = "\(book)/"
        for key in Array(pageJobs.keys) where key.hasPrefix(prefix) {
            pageJobs[key]?.cancel()
            pageJobs[key] = nil
        }
        order.removeAll { $0.hasPrefix(prefix) }
        memory = memory.filter { !$0.key.hasPrefix(prefix) }
        let dir = folder(book)
        if FileManager.default.fileExists(atPath: dir.path) { try FileManager.default.removeItem(at: dir) }
    }

    func clear() throws {
        let pending = pageJobs.keys.compactMap { $0.split(separator: "/").first.flatMap { Int($0) } }
        let all = (storage().map(\.id) + pending + Array(cardJobs.keys) + Array(cards.keys)).unique()
        for book in all { try forget(book) }
        releaseMemory()
    }

    func releaseMemory() {
        memory.removeAll()
        order.removeAll()
        cards.removeAll()
    }

    func page(_ book: Int, _ number: Int, vowels: Bool = true, offlineOnly: Bool = false) async throws -> Leaf {
        try Task.checkCancellation()
        guard book > 0, (1...10_000_000).contains(number) else { throw Fault("missing") }
        let key = "\(book)/\(number)"
        let variant = key + (vowels ? "/1" : "/0")
        let target = file(book, number)
        if offlineOnly && !has(book, page: number) { throw Fault("offline") }
        if let leaf = memory[variant] { return leaf }
        if let bytes = try? Data(contentsOf: target),
           let leaf = try? HTML.leaf(bytes, number: number, vowels: vowels) {
            remember(leaf, as: variant)
            return leaf
        }
        guard !offlineOnly else { throw Fault("offline") }

        let turn = generation[book, default: 0]
        let job: Task<Data, Error>
        if let current = pageJobs[key] {
            job = current
        } else {
            job = Task {
                let text = try await Web.library("ajax/pageContent/\(book)/\(number)")
                return Data(text.utf8)
            }
            pageJobs[key] = job
        }
        defer {
            if generation[book, default: 0] == turn && pageJobs[key] == job { pageJobs[key] = nil }
        }
        let raw = try await job.value
        guard generation[book, default: 0] == turn else { throw CancellationError() }
        if let leaf = memory[variant] { return leaf }
        let leaf = try HTML.leaf(raw, number: number, vowels: vowels)
        try preserve(raw, at: target)
        remember(leaf, as: variant)
        return leaf
    }

    private func remember(_ leaf: Leaf, as key: String) {
        if memory[key] == nil { order.append(key) }
        memory[key] = leaf
        while order.count > 48 { memory[order.removeFirst()] = nil }
    }

    func cachedCard(_ book: Int) -> BookCard? {
        guard book > 0 else { return nil }
        if let cached = cards[book] { return cached }
        guard let data = try? Data(contentsOf: folder(book).appendingPathComponent("card.json")),
              let card = try? JSONDecoder().decode(BookCard.self, from: data), (1...10_000_000).contains(card.pages) else { return nil }
        return card
    }

    func card(_ book: Int, refresh: Bool = false) async throws -> BookCard {
        guard book > 0 else { throw Fault("invalid") }
        let cached = cachedCard(book)
        if !refresh, let cached, Date().timeIntervalSince(cached.saved) < 30 * 86400 {
            cards[book] = cached
            return cached
        }
        let turn = generation[book, default: 0]
        let job: Task<BookCard, Error>
        if let active = cardJobs[book] {
            job = active
        } else {
            job = Task {
                async let home = Web.library("book/\(book)")
                async let first = Web.library("book/\(book)/1")
                return try await HTML.card(home, firstPage: first)
            }
            cardJobs[book] = job
        }
        defer {
            if generation[book, default: 0] == turn && cardJobs[book] == job { cardJobs[book] = nil }
        }
        do {
            let result = try await job.value
            guard generation[book, default: 0] == turn else { throw CancellationError() }
            cards[book] = result
            try? preserve(JSONEncoder().encode(result), at: folder(book).appendingPathComponent("card.json"))
            return result
        } catch {
            if error is CancellationError || generation[book, default: 0] != turn { throw CancellationError() }
            if let cached { return cached }
            throw error
        }
    }

    func children(_ book: Int, chapter: Chapter) async throws -> [Chapter] {
        guard book > 0, chapter.branch > 0 else { return [] }
        let path = "ajax/titlechilds/\(book)/\(chapter.branch)"
        let file = folder(book).appendingPathComponent("chapter-\(chapter.branch).json")
        if let data = try? Data(contentsOf: file), let rows = try? JSONDecoder().decode([Chapter].self, from: data) {
            return rows
        }
        let turn = generation[book, default: 0]
        let rows = HTML.chapters(try await Web.library(path), depth: chapter.depth + 1)
        guard generation[book, default: 0] == turn else { throw CancellationError() }
        try? preserve(JSONEncoder().encode(rows), at: file)
        return rows
    }

    func printed(_ book: Int, part: String, page: Int) async throws -> Int {
        let volume = part.trimmed.latinDigits.or("1").urlValue
        let raw = try await Web.library("ajax/pagenum2id/\(book)/\(volume)/\(page)")
        guard let n = raw.number, (1...10_000_000).contains(n) else { throw Fault("missing") }
        return n
    }

    func narrator(_ id: Int) async throws -> [(String, String)] {
        guard id > 0 else { throw Fault("missing") }
        let raw = try await Web.library("ajax/tarjama/\(id)")
        return HTML.groups(raw, "<p>(.*?)</p>").compactMap { match in
            if let pair = HTML.groups(match[1], #"^\s*<b>([^<]{2,40}):</b>(.*)$"#, limit: 1).first {
                return (ar(HTML.plain(pair[1])), ar(HTML.plain(pair[2])))
            }
            let text = HTML.plain(match[1])
            return text.count > 3 ? ("", ar(text)) : nil
        }
    }

    func search(_ term: String, book: Int? = nil, categories: [Int] = [], page: Int = 1) async throws -> FoundPassages {
        guard !term.trimmed.isEmpty else { throw Fault("question") }
        var form = "term=" + term.trimmed.urlValue
        if let book, book > 0 { form += "&books%5B%5D=\(book)" }
        for c in categories { form += "&aqsam%5B%5D=\(c)" }
        if page > 1 { form += "&page=\(page)" }
        return HTML.hits(try await Web.library("ajax/search", form: form))
    }
}
