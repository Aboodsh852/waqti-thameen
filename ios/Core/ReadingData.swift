import Foundation

struct Spot: Hashable, Codable, Sendable {
    var page: Int
    var paragraph = 0
    var offset = 0
}

struct ReadingPlan: Equatable {
    let start: String
    let end: Int
    let days: Int
    var finish: String { Day.shift(start, days - 1) }

    init?(_ j: JSON) {
        let key = j.str("s")
        guard Day.date(key) != nil, j.int("t", -1) >= 0, j.int("d") > 0 else { return nil }
        start = key
        end = j.int("t")
        days = j.int("d").bounded(1...3650)
    }

    func target(day: String, opened: Int) -> Int {
        let left = max(1, days - Day.distance(start, day))
        let delta = max(0, end - opened)
        return min(end, opened + (delta + left - 1) / left)
    }
}

struct ReadingTotals: Equatable {
    var minutes = 0
    var pages = 0
    var days = 0
    var best = 0
    var streak = 0
    var longest = 0
    var graceUsed = false

    init(_ shelf: JSON, today: String) {
        var read = Set<String>()
        for key in shelf.keys {
            if key.hasPrefix("min-") {
                let n = shelf.int(key).bounded(0...1440)
                let date = String(key.dropFirst(4))
                if n > 0, Day.date(date) != nil {
                    minutes += n
                    best = max(best, n)
                    read.insert(date)
                }
            } else if key.hasPrefix("pg-") {
                pages += max(0, shelf.int(key))
            }
        }
        days = read.count
        var date = read.contains(today) ? today : Day.shift(today, -1)
        var sinceGrace = 7
        while streak < 5000 {
            if read.contains(date) {
                streak += 1
                sinceGrace += 1
            } else if sinceGrace >= 7 && read.contains(Day.shift(date, -1)) {
                sinceGrace = 0
                graceUsed = true
            } else {
                break
            }
            date = Day.shift(date, -1)
        }
        var previous = ""
        var consecutive = 0
        for d in read.sorted() {
            consecutive = Day.shift(previous, 1) == d ? consecutive + 1 : 1
            longest = max(longest, consecutive)
            previous = d
        }
        longest = max(longest, streak)
    }
}

// The first anchor uses the Android fields. Extra anchors carry no duplicate quotation text.
struct QuoteFragment: Hashable {
    let page: Int
    let paragraph: Int
    let start: Int
    let end: Int
    let text: String

    var metadata: JSON {
        ["p": page, "q": paragraph, "s": start, "e": end, "l": text.utf16.count]
    }

    static func decode(_ items: [JSON], text: String) -> [QuoteFragment] {
        var offset = 0
        var result = [QuoteFragment]()
        for item in items.prefix(420) {
            let n = min(item.int("l"), text.utf16.count - offset)
            let page = item.int("p", -1)
            let paragraph = item.int("q", -1)
            let start = item.int("s", -1)
            let end = item.int("e", -1)
            guard n > 0, page >= 0, paragraph >= 0, start >= 0, end > start else { break }
            let phrase = text.slice(NSRange(location: offset, length: n))
            guard !phrase.isEmpty else { break }
            let endpoint = n < item.int("l") ? min(end, start + n) : end
            result.append(QuoteFragment(page: page, paragraph: paragraph, start: start, end: endpoint, text: phrase))
            offset += n + 1
            if offset >= text.utf16.count { break }
        }
        return result
    }
}

struct ReadingQuote: Identifiable, Hashable {
    let id: String
    let book: String
    let title: String
    let author: String
    let page: Int
    let paragraph: Int
    let place: String
    let text: String
    let color: Int
    let start: Int
    let end: Int
    let day: String
    let thought: String
    let level: Int
    let nextReview: String
    let fragments: [QuoteFragment]

    /// The longest text kept with a highlight. Both systems keep the same.
    static let limit = 2000

    init(_ j: JSON) {
        id = j.str("i")
        book = j.str("b")
        title = j.str("t")
        author = j.str("a")
        page = max(0, j.int("p"))
        paragraph = max(0, j.int("q"))
        place = j.str("n")
        text = j.str("x")
        color = j.int("c").bounded(0...3)
        start = j.int("s", -1)
        end = j.int("e", -1)
        day = j.str("d")
        thought = j.str("k")
        level = j.int("rl").bounded(0...5)
        let scheduled = j.str("rv")
        nextReview = scheduled.trimmed.isEmpty ? Day.shift(day, 1) : scheduled
        let parts = QuoteFragment.decode(j.rows("anchors"), text: text)
        if let first = parts.first, first.page == page && first.paragraph == paragraph &&
            first.start == start && first.end == end {
            fragments = parts
        } else {
            fragments = [QuoteFragment(page: page, paragraph: paragraph, start: start, end: end, text: text)]
        }
    }

    var spot: Spot { Spot(page: page, paragraph: paragraph, offset: max(0, start)) }
    var source: String { [title, author, place].filter { !$0.isEmpty }.joined(separator: "، ") }
    var shareText: String { "«\(text)»\n\(source)" + (thought.isEmpty ? "" : "\n\n\(thought)") + "\n• وقتي ثمين" }
}

struct Rack: Identifiable {
    var name: String
    var books: [String]
    var id: String { name }
    var json: JSON { ["n": name, "b": books] }
}

struct Quest: Identifiable {
    let id: Int
    let title: String
    let prize: Int
    let value: Int
    let target: Int
    let unit: String

    var complete: Bool { value >= target }
    var fraction: Double { Double(value.bounded(0...target)) / Double(max(1, target)) }
}

struct Harvest: Identifiable {
    let id = UUID()
    let book: Book?
    let seconds: Int
    let pages: Int
    let words: Int
    let earned: Int
    let goalHit: Bool
}

struct Sitting {
    let book: Book
    var readerID: UUID?
    var seconds = 0
    var words = 0
    var seen = Set<Int>()
    var earned = 0
    var goalHit = false
}

struct Ward: Hashable {
    let circle: String
    let part: Int
    let from: Int
    let to: Int
}

struct ReadingRequest: Hashable {
    let book: Book
    var spot: Spot?
    var ward: Ward?
    var mark: String = ""
}

enum AppTab: String, CaseIterable {
    case today = "اليوم"
    case library = "المكتبة"
    case focus = "الساعة"
    case ask = "اسأل"
    case account = "حسابي"
}

enum Route: Hashable {
    case book(Book)
    case read(ReadingRequest)
    case notebook(Book?)
    case review
    case journey
    case hall(Int)
    case trail(Int)
    case centuries
    case browse(String, [Int], Int?)
    case shelf
    case choose
    case tastes
    case ask(StudyPrompt, localApproved: Bool = false)
    case askBook(Book?)
    case history
    case savedAnswer(UUID)
    case fullText(String, [Int])
    case author(String)
    case posts(Book?)
    case dailyQuiz
    case adminPlan(Book?)
    case finished(Book)
    case manageCouncil(String)
    case council
    case ward(String, Int)
    case admin
    case about
    case rakwa
    case intro
    case blocked
    case account
    case inbox
    case reminders
    case downloads
}
