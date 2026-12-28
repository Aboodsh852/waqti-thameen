import SwiftUI

/// Who read without an account and then signed in: his reading moves into the account, and it is never counted twice.
/// Android joins the two shelves in the same way (Arrival.kt), and both are tested against the same example.
enum Arrival {
    private static let sums = ["min-", "pg-", "cat-", "cen-", "bs-", "bp-", "qt-"]
    private static let totals: Set<String> = ["bonus", "goals", "sits", "quests", "reviews", "words", "wsec"]
    private static let flags = ["saved-", "done-", "own-", "quest-"]
    private static let places = ["pos-", "total-", "spot-"]
    private static let others = ["long-", "marks-", "note-", "plan-", "open-", "taste-"]
    private static let lists: Set<String> = ["custom", "quotes", "racks", "recent", "last", "longest", "ladder", "timer-receipt", "glass", "readingSand", "readingSky"]

    private static func has(_ key: String, _ starts: [String]) -> Bool { starts.contains { key.hasPrefix($0) } }
    private static func words(_ shelf: JSON, _ key: String) -> [String] { shelf.str(key).split(separator: ",").map(String.init).filter { !$0.trimmed.isEmpty } }
    static func minutes(_ shelf: JSON) -> Int { shelf.keys.filter { $0.hasPrefix("min-") }.reduce(0) { $0 + max(0, shelf.int($1)) } }

    /// Settings alone are not reading.
    static func hasReading(_ shelf: JSON) -> Bool { minutes(shelf) > 0 || !shelf.rows("custom").isEmpty || !shelf.rows("quotes").isEmpty }

    /// Who kept his reading apart is not asked again unless it has grown.
    static func trace(_ shelf: JSON) -> String { "\(minutes(shelf))-\(shelf.rows("custom").count)-\(shelf.rows("quotes").count)" }

    /// What is left on the phone once the reading has moved: how the page looks, but no time and no books.
    static func emptied(_ guest: JSON) -> JSON {
        var left = guest.filter { !totals.contains($0.key) && !lists.contains($0.key) && !has($0.key, sums + flags + places + others) }
        left["hello"] = true
        return left
    }

    private static func progress(_ shelf: JSON, _ book: String) -> Double {
        let total = shelf.int("total-" + book)
        return total > 0 ? Double(shelf.int("pos-" + book) + 1) / Double(total) : 0
    }

    /// Time and pages add up, books come together, the farther place stays, and the settings are the account's own.
    static func joined(_ mine: JSON, _ guest: JSON) -> JSON {
        var out = mine
        let told = Taste(mine).told
        for (key, value) in guest {
            if totals.contains(key) || has(key, sums) {
                let sum = mine.int(key) + guest.int(key)
                out[key] = key.hasPrefix("min-") ? min(sum, 1440) : sum
            } else if key == "longest" || key.hasPrefix("long-") {
                out[key] = max(mine.int(key), guest.int(key))
            } else if key == "hello" || key == "taste-asked" || has(key, flags) {
                out[key] = mine.flag(key) || guest.flag(key)
            } else if has(key, places) {
                let book = String(key[key.index(after: key.firstIndex(of: "-") ?? key.startIndex)...])
                if mine["pos-" + book] == nil || progress(guest, book) > progress(mine, book) {
                    for place in places { out[place + book] = guest[place + book] }
                }
            } else if key.hasPrefix("marks-") {
                out[key] = Set((words(mine, key) + words(guest, key)).compactMap { Int($0) }).sorted().suffix(100).map(String.init).joined(separator: ",")
            } else if key.hasPrefix("note-") {
                let a = mine.str(key), b = guest.str(key)
                out[key] = a.trimmed.isEmpty ? b : b.trimmed.isEmpty || a.contains(b) ? a : a + "\n" + b
            } else if key == "recent" {
                out[key] = (words(guest, key) + words(mine, key)).unique().prefix(16).joined(separator: ",")
            } else if key == "last" {
                out[key] = guest.str(key).trimmed.isEmpty ? mine.str(key) : guest.str(key)
            } else if key == "custom" {
                let own = mine.rows(key), ids = Set(own.map { $0.str("id") })
                out[key] = own + guest.rows(key).filter { !ids.contains($0.str("id")) }
            } else if key == "quotes" {
                let own = mine.rows(key), ids = Set(own.map { $0.str("i") })
                out[key] = Array((guest.rows(key).filter { !ids.contains($0.str("i")) } + own).prefix(500))
            } else if key == "racks" {
                let own = mine.rows(key), new = guest.rows(key), names = Set(own.map { $0.str("n") })
                let same = own.map { rack -> JSON in
                    let more = new.first { $0.str("n") == rack.str("n") }?.strings("b") ?? []
                    return ["n": rack.str("n"), "b": Array((rack.strings("b") + more).unique().suffix(200))]
                }
                out[key] = Array((same + new.filter { !names.contains($0.str("n")) }).prefix(30))
            } else if key.hasPrefix("taste-") {
                if !told { out[key] = value }
            } else if mine[key] == nil {
                out[key] = value
            }
        }
        return out
    }

    /// Books that he brought from his device follow him.
    static func moveFiles(to owner: String) {
        guard owner.fileKey, owner != "guest", let root = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let from = root.appendingPathComponent("guest", isDirectory: true), to = root.appendingPathComponent(owner, isDirectory: true)
        guard let files = try? FileManager.default.contentsOfDirectory(at: from, includingPropertiesForKeys: nil), !files.isEmpty else { return }
        try? FileManager.default.createDirectory(at: to, withIntermediateDirectories: true)
        for file in files {
            let place = to.appendingPathComponent(file.lastPathComponent)
            if !FileManager.default.fileExists(atPath: place.path) { try? FileManager.default.moveItem(at: file, to: place) }
        }
    }
}

/// The account has reading of its own, and he read here before he signed in: nothing is added without his word.
struct ArrivalPanel: View {
    @EnvironmentObject private var store: Store
    let guest: JSON

    private var read: String {
        let minutes = Arrival.minutes(guest), books = guest.rows("custom").count
        if minutes > 0 && books > 0 { return "قرأت \(minutesName(minutes))، وعلى رفّك \(booksNamed(books))" }
        if minutes > 0 { return "قرأت " + minutesName(minutes) }
        return books > 0 ? "كان على رفّك " + booksNamed(books) : "حفظت مقتطفات"
    }

    var body: some View {
        Panel("قراءتك قبل الدخول") {
            Text("على هذا الجهاز وقبل دخولك " + read + ". أنضيفها إلى حسابك؟").font(.waqti(17)).lineSpacing(5)
            ActionButton("أضفها إلى حسابي", "checkmark") { store.adopt() }.accessibilityIdentifier("arrival.add")
            ActionButton("اتركها منفصلة", tint: .secondary) { store.keepApart() }.accessibilityIdentifier("arrival.apart")
            Hint("إن تركتها تجدها هنا حين تسجّل الخروج.")
        }
    }
}
