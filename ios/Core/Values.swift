import Foundation

// The service also stores keys written by older clients. Change only the keys we own.
typealias JSON = [String: Any]

extension Dictionary where Key == String, Value == Any {
    func str(_ key: String, _ fallback: String = "") -> String {
        if let s = self[key] as? String { return s }
        if let n = self[key] as? NSNumber { return n.stringValue }
        return fallback
    }

    func int(_ key: String, _ fallback: Int = 0) -> Int {
        if let n = self[key] as? Int { return n.bounded(-2_147_483_648...2_147_483_647) }
        if let s = self[key] as? String, let n = Int(s) { return n.bounded(-2_147_483_648...2_147_483_647) }
        return fallback
    }

    func flag(_ key: String) -> Bool {
        (self[key] as? Bool) ?? (str(key) == "true" || int(key) == 1)
    }

    func obj(_ key: String) -> JSON { self[key] as? JSON ?? [:] }
    func rows(_ key: String) -> [JSON] { self[key] as? [JSON] ?? [] }
    func strings(_ key: String) -> [String] { self[key] as? [String] ?? [] }
    func ints(_ key: String) -> [Int] {
        (self[key] as? [Int] ?? []).map { $0.bounded(-2_147_483_648...2_147_483_647) }
    }

    mutating func increment(_ key: String, by amount: Int = 1) { self[key] = int(key) + amount }

    func encoded() throws -> Data {
        guard JSONSerialization.isValidJSONObject(self) else { throw Fault("file") }
        return try JSONSerialization.data(withJSONObject: self, options: [.withoutEscapingSlashes, .sortedKeys])
    }

    static func decode(_ data: Data) throws -> JSON {
        guard let object = try JSONSerialization.jsonObject(with: data) as? JSON else { throw Fault("file") }
        return object
    }
}

extension Comparable {
    func bounded(_ range: ClosedRange<Self>) -> Self {
        min(range.upperBound, max(range.lowerBound, self))
    }
}

extension Collection {
    subscript(safe index: Index) -> Element? { indices.contains(index) ? self[index] : nil }
}

extension Sequence where Element: Hashable {
    func unique() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}

private let arabicDigits = Array("٠١٢٣٤٥٦٧٨٩")

func ar(_ value: Any) -> String {
    String(String(describing: value).map { c in
        if let n = c.wholeNumberValue, (0...9).contains(n) { return arabicDigits[n] }
        return c
    })
}

/// ٨٬٥٩٨
func grouped(_ n: Int) -> String { n < 1000 ? ar(n) : ar(n / 1000) + "٬" + ar(String(format: "%03d", n % 1000)) }
/// A counted noun. pagesCounted and booksCounted follow a verb or a preposition (صفحتين), pagesNamed and booksNamed stand alone (صفحتان).
func counted(_ n: Int, one: String, two: String, few: String, many: String) -> String {
    switch n {
    case 1: return one
    case 2: return two
    default: return grouped(n) + " " + ((3...10).contains(n % 100) ? few : many)
    }
}
/// The noun alone, when its number stands above it: ٣ أيام، ٦٣ يومًا، ١٠٠ يوم.
func unit(_ n: Int, _ few: String, _ many: String, _ one: String? = nil) -> String {
    switch n % 100 {
    case 3...10: return few
    case 11...99: return many
    default: return one ?? many
    }
}
/// A rough length in everyday words, after «نحو»: ساعتين ونصف.
func roughly(_ minutes: Int) -> String {
    let half = (minutes + 15) / 30, h = half / 2, more = half % 2 == 1 ? " ونصف" : ""
    switch (half, h) {
    case (0, _): return "ربع ساعة"
    case (_, 0): return "نصف ساعة"
    case (_, 1): return "ساعة" + more
    case (_, 2): return "ساعتين" + more
    default: return ar(h) + " " + unit(h, "ساعات", "ساعة") + more
    }
}
/// Words between quotation marks. A line that begins with a mark has no direction of its own, so it is told: right to left.
func quoted(_ text: String) -> String { "\u{200F}«\(text)»\u{200F}" }
func pagesCounted(_ n: Int) -> String { counted(n, one: "صفحة واحدة", two: "صفحتين", few: "صفحات", many: "صفحة") }
func daysNamed(_ n: Int) -> String { counted(n, one: "يوم واحد", two: "يومان", few: "أيام", many: unit(n, "أيام", "يومًا", "يوم")) }
func pagesNamed(_ n: Int) -> String { counted(n, one: "صفحة واحدة", two: "صفحتان", few: "صفحات", many: "صفحة") }
func booksNamed(_ n: Int) -> String { counted(n, one: "كتاب واحد", two: "كتابان", few: "كتب", many: unit(n, "كتب", "كتابًا", "كتاب")) }
func booksCounted(_ n: Int) -> String { counted(n, one: "كتاب واحد", two: "كتابين", few: "كتب", many: "كتابًا") }

func durationText(_ minutes: Int) -> String {
    let h = minutes / 60
    let m = minutes % 60
    return h > 0 ? (m > 0 ? "\(ar(h)) س و\(ar(m)) د" : "\(ar(h)) س") : "\(ar(m)) د"
}

func clockText(_ seconds: Int) -> String {
    let value = max(0, seconds)
    let parts = [value / 3600, value / 60 % 60, value % 60].dropFirst(value >= 3600 ? 0 : 1)
    return ar(parts.map { String(format: "%02d", $0) }.joined(separator: ":"))
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }

    func or(_ other: String) -> String { trimmed.isEmpty ? other : self }

    var latinDigits: String {
        map { c in
            if let n = c.wholeNumberValue, (0...9).contains(n) { return String(n) }
            return String(c)
        }.joined()
    }

    var number: Int? { Int(trimmed.latinDigits).map { $0.bounded(-2_147_483_648...2_147_483_647) } }

    // Kotlin String.length and NSRange both use UTF-16. Keep whole characters at field limits.
    /// For the screen only, never for copied text: a number does not leave its word at the end of a line (ص ٢٦٣، فتوى ١٧٩١٧).
    var held: String {
        replacingOccurrences(of: "(?<=(?:^|[\\s،])(?:ص|فتوى|ج)|/) (?=[٠-٩])", with: "\u{00A0}", options: .regularExpression)
    }
    /// Shortened at the last whole word: a word of a verse or a hadith is never cut in the middle.
    func upTo(_ limit: Int) -> String {
        guard count > limit, let space = prefix(limit).lastIndex(where: { $0.isWhitespace }) else { return self }
        return String(self[..<space]).trimmingCharacters(in: CharacterSet(charactersIn: " ،:؛")) + "\u{00A0}…"
    }
    func clipped(_ limit: Int) -> String {
        guard limit > 0 else { return "" }
        if utf16.count <= limit { return self }
        var count = 0
        return String(prefix { c in
            count += String(c).utf16.count
            return count <= limit
        })
    }

    func slice(_ range: NSRange) -> String {
        guard range.location >= 0, range.length >= 0, range.location <= utf16.count,
              range.length <= utf16.count - range.location,
              let bounds = Range(range, in: self) else { return "" }
        return String(self[bounds])
    }

    var fileKey: Bool {
        !isEmpty && utf8.count <= 140 && utf8.allSatisfy {
            (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45 || $0 == 95
        }
    }

    var urlValue: String {
        addingPercentEncoding(withAllowedCharacters: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))) ?? ""
    }

    func between(_ start: String, _ end: String) -> String {
        guard let a = range(of: start) else { return "" }
        let rest = self[a.upperBound...]
        return String(rest[..<(rest.range(of: end)?.lowerBound ?? rest.endIndex)])
    }

    var folded: String {
        var output = ""
        for u in lowercased().decomposedStringWithCompatibilityMapping.unicodeScalars {
            if let s = Arabic.fold(u) { output.unicodeScalars.append(s) }
        }
        return output.trimmed
    }
}

enum Arabic {
    static func fold(_ u: Unicode.Scalar) -> Unicode.Scalar? {
        if u.properties.generalCategory == .nonspacingMark { return nil }
        switch u {
        case "ـ", "\u{200e}", "\u{200f}": return nil
        case "أ", "إ", "آ", "ٱ": return "ا"
        case "ى", "ئ": return "ي"
        case "ة": return "ه"
        case "ؤ": return "و"
        default: return u
        }
    }

    static func unvowel(_ text: String) -> String {
        String(text.unicodeScalars.filter { s in
            !(0x064B...0x0652).contains(s.value) && !(0x0656...0x065F).contains(s.value)
        })
    }
}

// A Gregorian key stays compatible when a device uses an Islamic display calendar.
enum Day {
    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .autoupdatingCurrent
        return c
    }

    static func key(_ date: Date = Date()) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func date(_ key: String) -> Date? {
        let pieces = key.split(separator: "-").compactMap { Int($0) }
        guard key.utf8.count == 10, pieces.count == 3,
              (1...9999).contains(pieces[0]), (1...12).contains(pieces[1]), (1...31).contains(pieces[2]) else { return nil }
        let parts = DateComponents(year: pieces[0], month: pieces[1], day: pieces[2], hour: 12)
        guard let d = calendar.date(from: parts), self.key(d) == key else { return nil }
        return d
    }

    static func shift(_ key: String, _ offset: Int) -> String {
        guard let d = date(key), let shifted = calendar.date(byAdding: .day, value: offset, to: d) else { return key }
        return self.key(shifted)
    }

    static func distance(_ from: String, _ to: String) -> Int {
        guard let a = date(from), let b = date(to) else { return 0 }
        return calendar.dateComponents([.day], from: a, to: b).day ?? 0
    }

    static func label(_ key: String, format: String = "d MMMM") -> String {
        guard let date = date(key) else { return key }
        let f = DateFormatter()
        f.locale = Locale(identifier: "ar_JO") // كانون الأول، as on Android
        f.calendar = calendar
        f.dateFormat = format
        return ar(f.string(from: date))
    }
}

enum Assets {
    static func url(_ name: String, _ ext: String, folder: String = "") -> URL? {
        let directory = folder.isEmpty ? "Content" : "Content/" + folder // never «Resources»: iOS takes a bundle with that folder for another kind and refuses to install it
        return Bundle.main.url(forResource: name, withExtension: ext, subdirectory: directory)
    }

    static func text(_ name: String, _ ext: String, folder: String = "") -> String {
        guard let url = url(name, ext, folder: folder) else { return "" }
        return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
    }
}
