import Foundation
import PDFKit

struct BookDraft: Identifiable, Sendable {
    let id: String
    let title: String
    let pdf: Bool
    let file: URL
    let pages: Int

    var kind: String { pdf ? "pdf" : "txt" }
    func discard() { try? FileManager.default.removeItem(at: file) }

    func review(for book: Book, knownPages: Int) -> String? {
        let renamed = title.trimmed != book.title.trimmed
        let changedCount = knownPages > 0 && pages != knownPages
        guard renamed || changedCount else { return nil }
        let old = "الكتاب المحفوظ «\(book.title)»" + (knownPages > 0 ? "، \(ar(knownPages)) صفحة." : ".")
        let new = "اخترت «\(title)»، \(ar(pages)) صفحة."
        return [old, new, "إن كانت طبعة مختلفة فقد تتغيّر مواضع العلامات والمقتطفات."].joined(separator: "\n")
    }
}

enum LibraryFiles {
    private static func folder(_ owner: String) throws -> URL {
        guard owner.fileKey, let root = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            throw Fault("file")
        }
        return root.appendingPathComponent(owner, isDirectory: true)
    }

    static func url(owner: String, book: Book) throws -> URL {
        guard book.local, book.id.fileKey else { throw Fault("file") }
        return try folder(owner).appendingPathComponent(book.id)
    }

    static func exists(owner: String, book: Book) -> Bool {
        guard let url = try? url(owner: owner, book: book) else { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }

    static func removeAccount(_ owner: String) throws {
        guard owner != "guest" else { throw Fault("invalid") }
        let dir = try folder(owner)
        if FileManager.default.fileExists(atPath: dir.path) { try FileManager.default.removeItem(at: dir) }
    }

    static func readPicked(_ file: URL, limit: Int) throws -> Data {
        let access = file.startAccessingSecurityScopedResource()
        defer { if access { file.stopAccessingSecurityScopedResource() } }
        var error: NSError?
        var result: Result<Data, Error>?
        NSFileCoordinator().coordinate(readingItemAt: file, options: [], error: &error) { url in
            result = Result {
                if let count = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, count > limit { throw Fault("size") }
                let handle = try FileHandle(forReadingFrom: url)
                defer { try? handle.close() }
                var data = Data()
                while let block = try handle.read(upToCount: 64 * 1024), !block.isEmpty {
                    try Task.checkCancellation()
                    guard data.count + block.count <= limit else { throw Fault("size") }
                    data.append(block)
                }
                guard !data.isEmpty else { throw Fault("file") }
                return data
            }
        }
        if let result { return try result.get() }
        if let error { throw error }
        throw Fault("file")
    }

    static func document(_ data: Data) throws -> PDFDocument {
        guard let pdf = PDFDocument(data: data), !pdf.isLocked, pdf.pageCount > 0 else { throw Fault("file") }
        return pdf
    }

    static func plain(_ data: Data) throws -> [String] {
        guard data.count <= 3_000_000, var text = String(data: data, encoding: .utf8), !text.contains("\0") else {
            throw Fault("file")
        }
        if text.first == "\u{FEFF}" { text.removeFirst() }
        let pages = PlainPages.split(text)
        guard !pages.isEmpty else { throw Fault("file") }
        return pages
    }

    static func validate(_ data: Data, pdf: Bool) throws -> Int {
        if pdf { return try document(data).pageCount }
        return try plain(data).count
    }

    static func draft(_ selected: URL, forCouncil: Bool = false) async throws -> BookDraft {
        let pdf = selected.pathExtension.lowercased() == "pdf"
        let size = pdf ? (forCouncil ? 40 * 1024 * 1024 : 60_000_000) : 3_000_000
        let bytes = try readPicked(selected, limit: size)
        let count = try validate(bytes, pdf: pdf)
        let id = (pdf ? "pdf-" : "txt-") + UUID().uuidString.lowercased()
        let name = selected.deletingPathExtension().lastPathComponent.clipped(140).or("كتابي")
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(id).appendingPathExtension(pdf ? "pdf" : "txt")
        try Task.checkCancellation()
        try bytes.write(to: tmp, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        return BookDraft(id: id, title: name, pdf: pdf, file: tmp, pages: count)
    }

    static func install(_ draft: BookDraft, owner: String, as book: Book) throws {
        guard draft.pdf == book.pdf else { throw Fault("file") }
        let destination = try url(owner: owner, book: book)
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: destination.path) {
            _ = try FileManager.default.replaceItemAt(destination, withItemAt: draft.file)
        } else {
            try FileManager.default.moveItem(at: draft.file, to: destination)
        }
    }

    static func readText(_ book: Book, owner: String) async throws -> [String] {
        let path = try url(owner: owner, book: book)
        return try plain(Data(contentsOf: path, options: .mappedIfSafe))
    }

    static func excerpt(_ book: Book, at spot: Spot, owner: String, vowels: Bool) async -> String? {
        let page = spot.page
        guard page >= 0, page < 2_147_483_647, !Task.isCancelled else { return nil }
        if book.shamela > 0 {
            let leaf = try? await Shamela.shared.page(book.shamela, page + 1, vowels: vowels, offlineOnly: true)
            return leaf?.resumeExcerpt(at: spot)
        }
        let local: String?
        if book.txt, let pages = try? await readText(book, owner: owner) {
            local = pages[safe: page]
        } else if book.pdf, let file = try? url(owner: owner, book: book),
                  let doc = PDFDocument(url: file), page < doc.pageCount {
            local = doc.page(at: page)?.string
        } else { local = nil }
        guard let local, !Task.isCancelled else { return nil }
        return Leaf.local(local, page: page).resumeExcerpt(at: spot)
    }
}

extension Store {
    func importBook(_ selected: URL) async throws {
        let who = owner
        let draft = try await LibraryFiles.draft(selected)
        defer { draft.discard() }
        let book = Book(id: draft.id, title: draft.title, author: "من جهازي")
        try installBook(draft, as: book, owner: who)
        open(book)
    }

    func installBook(_ draft: BookDraft, as book: Book, owner who: String) throws {
        guard who == owner, !Task.isCancelled else { throw CancellationError() }
        guard !LibraryFiles.exists(owner: who, book: book) else { throw Fault("alreadyLinked") }
        try LibraryFiles.install(draft, owner: who, as: book)
        edit { shelf in
            shelf.include(book)
            shelf["saved-" + book.id] = true
            shelf["total-" + book.id] = draft.pages
        }
        flush()
    }

    func fetchCouncilFile(_ id: String, book: Book) async throws {
        guard logged, id.fileKey, book.local, book.id.fileKey else { throw Fault("invalid") }
        let secret = token
        let request = try Web.request(Web.api + "majlis/file?id=" + id.urlValue, token: secret, timeout: 90)
        let (tmp, response) = try await Web.session.download(for: request)
        defer { try? FileManager.default.removeItem(at: tmp) }
        try Web.check(response)
        let size = try tmp.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size > 0, size <= (book.pdf ? 40 * 1024 * 1024 : 3_000_000) else { throw Fault("size") }
        let pages = try await Task.detached(priority: .userInitiated) {
            try LibraryFiles.validate(Data(contentsOf: tmp, options: .mappedIfSafe), pdf: book.pdf)
        }.value
        guard secret == token, !Task.isCancelled else { throw CancellationError() }
        let draft = BookDraft(id: book.id, title: book.title, pdf: book.pdf, file: tmp, pages: pages)
        try LibraryFiles.install(draft, owner: owner, as: book)
    }

    func uploadCouncilFile(_ draft: BookDraft) async throws -> String {
        guard logged else { throw Fault("session") }
        let secret = token
        var req = try Web.request(Web.api + "admin/file?kind=" + draft.kind, token: secret, timeout: 90)
        req.httpMethod = "POST"
        req.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        let (data, response) = try await Web.session.upload(for: req, fromFile: draft.file)
        try Web.check(response, data)
        guard secret == token, !Task.isCancelled else { throw CancellationError() }
        let id = try JSON.decode(data).str("id")
        guard id.fileKey, id.hasPrefix(draft.kind + "-") else { throw Fault("file") }
        let book = Book(id: id, title: draft.title, topic: "كتاب المجلس")
        try LibraryFiles.install(draft, owner: owner, as: book)
        return id
    }
}
