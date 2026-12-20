import Foundation

enum CouncilCalendar {
    static func today(_ date: Date = Date()) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 3 * 3600) ?? .current
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}

struct PlanDraft {
    var title = ""
    var author = ""
    var prompt = ""
    var first = "١"
    var last = ""
    var parts = 7
    var start: Date = Day.date(CouncilCalendar.today()) ?? Date()

    var schedule: [CouncilDay] {
        CouncilDay.split(start: Day.key(start), first: first.number ?? 0, last: last.number ?? 0, count: parts)
    }

    func validate(today: String, pageCount: Int?) throws {
        guard (1...145).contains(title.trimmed.utf16.count), (1...110).contains(author.trimmed.utf16.count),
              prompt.trimmed.utf16.count <= 300 else { throw Fault("invalid") }
        let date = Day.key(start)
        guard date >= today, date <= Day.shift(today, 730) else { throw Fault("date") }
        guard let end = schedule.last, end.last <= (pageCount ?? 100_000) else { throw Fault("pages") }
    }

    func payload(source: String) -> JSON {
        ["title": title.trimmed, "author": author.trimmed, "prompt": prompt.trimmed,
         "start": Day.key(start), "first": first.number ?? 0, "last": last.number ?? 0,
         "parts": parts, "pdf_id": source]
    }
}
