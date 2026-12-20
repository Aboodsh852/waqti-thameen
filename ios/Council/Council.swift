import Foundation

struct CouncilDay: Identifiable, Equatable, Sendable {
    let id: Int
    let day: String
    let first: Int
    let last: Int

    var name: String {
        let ordinals = ["الأول", "الثاني", "الثالث", "الرابع", "الخامس", "السادس", "السابع", "الثامن", "التاسع", "العاشر"]
        return "الورد " + (ordinals[safe: id] ?? ar(id + 1))
    }

    var rangeText: String {
        first == last ? "ص \(ar(first))" : "من ص \(ar(first)) إلى ص \(ar(last))"
    }

    static func split(start: String, first: Int, last: Int, count: Int) -> [CouncilDay] {
        guard Day.date(start) != nil, (1...100_000).contains(first), (first...100_000).contains(last),
              (1...min(60, last - first + 1)).contains(count) else { return [] }
        let pages = last - first + 1
        return (0..<count).map { i in
            CouncilDay(id: i, day: Day.shift(start, i), first: first + i * pages / count,
                       last: first + (i + 1) * pages / count - 1)
        }
    }
}

struct Participant: Identifiable {
    let id: Int
    let name: String
    let points: Int
    let wards: Int
    let me: Bool
}

struct Council {
    let id: String
    let title: String
    let author: String
    let prompt: String
    let days: [CouncilDay]
    let joined: Bool
    let members: Int
    let points: Int
    let rank: Int
    let done: Set<Int>
    let answered: Set<Int>
    let wrote: Set<Int>
    let board: [Participant]
    let next: JSON
    let source: String
    let today: String
    let together: Double

    init?(_ raw: JSON) {
        let j = raw.rows("days").isEmpty && !raw.obj("next").rows("days").isEmpty ? raw.obj("next") : raw
        guard j.str("id").fileKey, !j.rows("days").isEmpty else { return nil }
        id = j.str("id")
        title = j.str("title")
        author = j.str("author")
        prompt = j.str("prompt")
        let schedule = j.rows("days").enumerated().compactMap { i, row -> CouncilDay? in
            let first = row.int("from")
            let last = row.int("to")
            guard Day.date(row.str("day")) != nil, first > 0, first <= last, last <= 100_000 else { return nil }
            return CouncilDay(id: i, day: row.str("day"), first: first, last: last)
        }
        guard schedule.count == j.rows("days").count, schedule.count <= 60 else { return nil }
        days = schedule
        joined = j.flag("joined")
        members = max(0, j.int("members"))
        rank = max(0, j.int("rank"))
        points = max(0, j.int("points"))
        let records = j.rows("done").filter { schedule.indices.contains($0.int("part", -1)) }
        done = Set(records.map { $0.int("part") })
        answered = Set(records.filter { $0.int("choice", -1) >= 0 }.map { $0.int("part") })
        wrote = Set(records.filter { $0.int("wrote") > 0 }.map { $0.int("part") })
        board = j.rows("board").enumerated().map { i, row in
            Participant(id: i, name: row.str("name"), points: row.int("points"), wards: row.int("wards"), me: row.flag("me"))
        }
        next = j.obj("next")
        source = j.str("pdf_id")
        let serviceDate = j.str("today").or(raw.str("today"))
        today = Day.date(serviceDate) != nil ? serviceDate : CouncilCalendar.today()
        let total = j.rows("wards").reduce(0) { $0 + $1.int("n") }
        together = members == 0 ? 0 : (Double(total) / Double(members * schedule.count)).bounded(0...1)
    }

    var complete: Bool { !days.isEmpty && done.count == days.count }
    var cover: Book { Book(id: id, title: title, author: author) }
    var firstOpen: CouncilDay? { days.first { !done.contains($0.id) } }
    var due: CouncilDay? {
        guard let day = firstOpen, day.day <= today else { return nil }
        return day
    }

    func book(_ catalog: Catalog) -> Book? {
        guard source.fileKey else { return nil }
        let b = catalog.book(source) ?? Book(id: source, title: title, author: author, topic: "كتاب المجلس")
        return b.readable ? b : nil
    }
}

struct WardQuestion: Equatable {
    let text: String
    let options: [String]
    let correct: Int?
    let choice: Int?
    let quote: String
    init?(_ raw: JSON) {
        let choices = raw.strings("options")
        guard (2...4).contains(choices.count), !raw.str("question").isEmpty else { return nil }
        text = raw.str("question")
        options = choices
        let right = raw.int("correct", -1)
        let selected = raw.int("choice", -1)
        correct = choices.indices.contains(right) ? right : nil
        choice = choices.indices.contains(selected) ? selected : nil
        quote = raw.str("quote")
    }
}

struct Benefit: Identifiable {
    let id: String
    let name: String
    let body: String
    let mine: Bool
    let thanked: Bool
    let thanks: Int
    let replies: [Benefit]

    init(_ row: JSON, nested: Bool = false) {
        id = row.str("id")
        name = row.str("name")
        body = row.str("body")
        mine = row.flag("mine")
        thanked = row.flag("thanked")
        thanks = row.int("thanks")
        replies = nested ? [] : row.rows("replies").map { Benefit($0, nested: true) }
    }
}

extension Store {
    func completeWard(_ id: String, _ part: Int) async throws {
        guard let current = circle, id == current.id, current.joined else { throw Fault("join") }
        guard current.days.indices.contains(part) else { throw Fault("invalid") }
        guard !current.done.contains(part) else { return }
        guard current.due?.id == part else { throw Fault(current.days[part].day > current.today ? "early" : "order") }
        let response = try await authorized("majlis/done", ["id": id, "part": part])
        earn(response.int("gained"))
        await loadCouncil()
    }

    func readWard(_ day: CouncilDay, in current: Council) async throws {
        guard current.joined, current.id == circle?.id else { throw Fault("join") }
        guard day.day <= current.today else { throw Fault("early") }
        guard current.done.contains(day.id) || current.due?.id == day.id else { throw Fault("order") }
        guard let b = current.book(catalog) else { throw Fault("file") }
        if b.local && !LibraryFiles.exists(owner: owner, book: b) {
            try await fetchCouncilFile(current.id, book: b)
        }
        try Task.checkCancellation()
        let interval = (day.first - 1)...(day.last - 1)
        let previous = readerSpot(b, vowels: paper.vowels ? 1 : 0)
        let spot = interval.contains(previous.page) ? previous : Spot(page: interval.lowerBound)
        let ward = Ward(circle: current.id, part: day.id, from: day.first, to: day.last)
        open(b, at: spot, ward: current.done.contains(day.id) ? nil : ward)
    }
}
