import Foundation

/// The Android and iOS apps share the same versioned JSON document.
/// Check the containers we consume and preserve every additional key on round trips.
enum ShelfSnapshot {
    static let maxBackupSize = 4_000_000

    static func read(_ bytes: Data) throws -> JSON {
        guard !bytes.isEmpty, bytes.count <= maxBackupSize, let j = try? JSON.decode(bytes),
              j.str("app") == "waqti", let snapshot = j["data"] as? JSON,
              !snapshot.isEmpty, valid(snapshot) else { throw Fault("backup") }
        return snapshot
    }

    static func valid(_ snapshot: JSON) -> Bool {
        // Reject a broken collection before it can replace a good shelf with an empty one.
        for key in ["custom", "racks", "quotes"] where snapshot[key] != nil {
            guard snapshot[key] is [JSON] else { return false }
        }
        var ids = Set<String>()
        for entry in snapshot.rows("custom") {
            guard let book = Book.from(entry), ids.insert(book.id).inserted else { return false }
        }
        var shelves = Set<String>()
        for entry in snapshot.rows("racks") {
            let name = entry.str("n")
            guard !name.trimmed.isEmpty, shelves.insert(name).inserted,
                  let books = entry["b"] as? [String], books.allSatisfy(\.fileKey) else { return false }
        }
        var quotes = Set<String>()
        for entry in snapshot.rows("quotes") {
            let id = entry.str("i")
            guard id.fileKey, quotes.insert(id).inserted, entry.str("b").fileKey,
                  entry.int("p", -1) >= 0, entry.int("q", -1) >= 0,
                  !entry.str("x").trimmed.isEmpty else { return false }
        }
        for (key, value) in snapshot {
            if key.hasPrefix("spot-") || key.hasPrefix("plan-") {
                guard value is JSON else { return false }
            }
            if key.hasPrefix("note-") || key.hasPrefix("marks-") || key == "last" || key == "recent" {
                guard value is String else { return false }
            }
            if key.hasPrefix("pos-") || key.hasPrefix("total-") || key.hasPrefix("min-") || key.hasPrefix("pg-") {
                guard snapshot.int(key, -1) >= 0 else { return false }
            }
        }
        return true
    }
}
