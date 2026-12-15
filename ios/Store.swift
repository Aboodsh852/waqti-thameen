import SwiftUI
import Security
import Foundation

typealias JSON = [String: Any]
let api = "https://waqti-thameen-api.abdallahshaqoor8.workers.dev/v1/"
let teal = Color(red: 32/255, green: 126/255, blue: 134/255)
let gold = Color(red: 222/255, green: 185/255, blue: 81/255)
let honey = Color(red: 252/255, green: 224/255, blue: 151/255)
let ink = Color(red: 18/255, green: 62/255, blue: 67/255)
struct Book: Identifiable, Codable, Hashable {
    var id: String
    var title: String
    var author: String
    var pages: [String]? = nil
    var url: String? = nil
    var topic: String? = nil
    var isArchive: Bool { id.range(of:"^(nyu|auc|aub|princeton|cornell|columbia|uaena)_aco[0-9]{6}$",options:.regularExpression) != nil }
    var pdf: Bool { isArchive || id.range(of: "^h[0-9]{8}$", options: .regularExpression) != nil }
    var pdfURL: URL? {
        guard pdf else { return nil }
        if isArchive { return URL(string:"https://mc.dlib.nyu.edu/files/books/\(id)/\(id)_lo.pdf") }
        return URL(string:"https://downloads.hindawi.org/books/"+String(id.dropFirst())+".pdf")
    }
    var subject: String {
        if let topic, !topic.isEmpty { return topic }
        switch id {
        case "olive","train","club-nuqta": return "روايات"
        case "h90463596": return "فلسفة"
        default: return "أدب"
        }
    }
    var local: Bool { id.hasPrefix("pdf-") || id.hasPrefix("txt-") }
    var info: JSON { ["id": id, "title": title, "author": author, "url": url ?? "", "topic":topic ?? ""] }
}
struct Issue: LocalizedError {
    var message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
enum Credentials {
    static let query: JSON = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "app.waqti.thameen",
        kSecAttrAccount as String: "session"
    ]
    static func read() -> JSON {
        var q = query
        q[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return [:] }
        return (try? JSONSerialization.jsonObject(with: data) as? JSON) ?? [:]
    }
    static func save(_ session: JSON) throws {
        SecItemDelete(query as CFDictionary)
        if session.isEmpty { return }
        var item = query
        item[kSecValueData as String] = try JSONSerialization.data(withJSONObject: session)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else {
            throw Issue("لم يُحفظ رمز الجلسة")
        }
    }
}
@MainActor final class Store: ObservableObject {
    @Published var account = Credentials.read()
    @Published var shelf: JSON = [:]
    @Published var message = ""
    @Published var selected: Book?
    @Published var period = "2026-11"
    @Published var parts = 7
    @Published var admin = false
    @Published var current: JSON = [:]
    @Published var index: [CatalogItem] = []
    @Published var syncing = false
    @Published var conflict = false
    private var revision = 0
    private var dirty = false
    private var generation = 0
    private var delayed: Task<Void, Never>?
    var token: String { account["token"] as? String ?? "" }
    var owner: String { account["id"] as? String ?? "guest" }
    var key: String { "library-" + owner }
    let catalog: [Book]
    var custom: [Book] {
        (shelf["custom"] as? [JSON] ?? []).compactMap {
            guard let id = $0["id"] as? String, let title = $0["title"] as? String else { return nil }
            return Book(id: id, title: title, author: $0["author"] as? String ?? "", url: $0["url"] as? String, topic:$0["topic"] as? String)
        }
    }
    var books: [Book] { catalog + custom }
    init() {
        let url = Bundle.main.url(forResource: "books", withExtension: "json")
        catalog = url.flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode([Book].self, from: $0) } ?? []
        selected = catalog.first(where: { $0.id == "club-nuqta" })
        load()
        Task {
            let items = await Task.detached(priority:.utility) { CatalogItem.load() }.value
            index = items
        }
    }
    func load() {
        let data = UserDefaults.standard.data(forKey: key) ?? Data()
        let cache = (try? JSONSerialization.jsonObject(with: data) as? JSON) ?? [:]
        shelf = cache["data"] as? JSON ?? [:]
        revision = cache["version"] as? Int ?? 0
        dirty = cache["dirty"] as? Bool ?? false
        conflict = false
    }
    func persist() {
        let data: JSON = ["data": shelf, "version": revision, "dirty": dirty]
        if let cache = try? JSONSerialization.data(withJSONObject: data) {
            UserDefaults.standard.set(cache, forKey: key)
        }
    }
    func num(_ k: String, _ defaultValue: Int = 0) -> Int { shelf[k] as? Int ?? defaultValue }
    func flag(_ k: String) -> Bool { shelf[k] as? Bool ?? false }
    func day(_ offset: Int = 0) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return "min-" + f.string(from: Calendar.current.date(byAdding: .day, value: offset, to: Date()) ?? Date())
    }
    func set(_ k: String, _ value: Any, book: Book? = nil) {
        if let book, !books.contains(where: { $0.id == book.id }) {
            shelf["custom"] = custom.map(\.info) + [book.info]
        }
        shelf[k] = value
        dirty = true
        generation += 1
        persist()
        delayed?.cancel()
        delayed = Task {
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { await sync() }
        }
    }
    func call(_ path: String, _ body: JSON? = nil) async throws -> JSON {
        guard let url = URL(string: api+path), url.host == URL(string: api)?.host else { throw Issue("رابط غير صالح") }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 18)
        if !token.isEmpty { req.setValue("Bearer "+token, forHTTPHeaderField: "Authorization") }
        if let body {
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, response) = try await URLSession.shared.data(for: req)
        let json = try JSONSerialization.jsonObject(with: data) as? JSON ?? [:]
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            switch json["error"] as? String {
            case "conflict": conflict = true; throw Issue("توجد نسخة أحدث من مكتبتك على الخادم")
            case "session": throw Issue("انتهت الجلسة، سجّل الدخول مجددًا")
            case "limit": throw Issue("حاول مجددًا بعد عشر دقائق")
            default: throw Issue("تعذّر إتمام الطلب. تحقّق من البيانات")
            }
        }
        return json
    }
    func refresh() async {
        if let json = try? await call("selection"), let id = json["id"] as? String, let title = json["title"] as? String {
            current = json
            selected = Book(id: id, title: title, author: json["author"] as? String ?? "")
            period = json["period"] as? String ?? period
            parts = json["parts"] as? Int ?? 7
        }
        await checkRole()
        await sync()
    }
    func checkRole() async {
        let id = owner
        guard !token.isEmpty else { admin = false; return }
        if let role = try? await call("role"), id==owner { admin = role["admin"] as? Bool ?? false }
    }
    func sync(discard: Bool = false) async {
        guard !token.isEmpty, !syncing else { return }
        syncing = true
        defer { syncing = false }
        let user = owner
        do {
            if discard || !dirty {
                let remote = try await call("shelf")
                guard owner == user else { return }
                if discard || !dirty {
                    shelf = remote["data"] as? JSON ?? [:]
                    revision = remote["version"] as? Int ?? 0
                    dirty = false
                }
            }
            while dirty {
                let seq = generation
                let result = try await call("shelf", ["version": revision, "data": shelf])
                guard user == owner else { return }
                revision = result["version"] as? Int ?? revision
                dirty = generation != seq
            }
            conflict = false
            persist()
        } catch { message = error.localizedDescription }
    }
    func change(_ newAccount: JSON) throws {
        delayed?.cancel()
        try Credentials.save(newAccount)
        admin = false
        account = newAccount
        load()
    }
    func perform(_ work: @escaping @MainActor () async throws -> Void) {
        Task { do { try await work() } catch { message = error.localizedDescription } }
    }
    func localFile(_ id: String) throws -> URL {
        guard id.range(of: "^[a-zA-Z0-9_-]+$", options: .regularExpression) != nil else { throw Issue("ملف غير صالح") }
        let dir = URL.documentsDirectory.appending(path: owner, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appending(path: id)
    }
}
