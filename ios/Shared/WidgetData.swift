import Foundation
import ActivityKit

struct DailySnapshot: Codable, Equatable {
    let day: String
    let minutes: Int
    let goal: Int
    let streak: Int
    let title: String
    let glass: Int
    var sand: Int? = nil
    var artwork: Data?

    static let kind = "WaqtiDailyReading"

    static var url: URL? {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "WaqtiAppGroup") as? String,
              group.hasPrefix("group."), group.count > 6 else { return nil }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?
            .appendingPathComponent("waqti-today.json")
    }

    static func read() -> DailySnapshot? {
        guard let url, let bytes = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(DailySnapshot.self, from: bytes)
    }

    static func localDay(_ date: Date) -> String {
        let c = Calendar(identifier: .gregorian)
        let parts = c.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func digits(_ value: Int) -> String {
        let table = Array("٠١٢٣٤٥٦٧٨٩")
        return String(String(value).map { character in
            guard let digit = character.wholeNumberValue, digit < table.count else { return character }
            return table[digit]
        })
    }
}

@available(iOS 16.2, *)
struct SessionAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let start: Date
        let end: Date
        let countdown: Bool
        let resting: Bool
        let overtime: Bool
        let paused: String?
        let round: Int
        let rounds: Int

        /// The extension can continue displaying elapsed time even when the app is suspended.
        func displayed(stale: Bool) -> Self {
            guard stale, paused == nil, countdown else { return self }
            if resting {
                return Self(start: start, end: end, countdown: false, resting: true, overtime: false,
                            paused: "٠٠:٠٠", round: round, rounds: rounds)
            }
            let limit = max(0, 21_600 - end.timeIntervalSince(start))
            return Self(start: end, end: end.addingTimeInterval(limit), countdown: false,
                        resting: false, overtime: true, paused: nil, round: round, rounds: rounds)
        }

        var label: String {
            if resting { return paused == nil ? "استراحة القراءة" : "انتهت الاستراحة" }
            if paused != nil { return "توقّف مؤقّت" }
            if overtime { return "وقت إضافي" }
            if rounds > 1 { return "الجولة \(DailySnapshot.digits(round)) من \(DailySnapshot.digits(rounds))" }
            return countdown ? "وقت القراءة المتبقّي" : "وقت القراءة"
        }
    }

    let receipt: String
}
