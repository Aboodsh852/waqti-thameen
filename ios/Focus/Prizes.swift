import Foundation

/// A deed asked for along with the reading time: the far glasses and sands do not open by sitting long alone.
enum Deed {
    case none, streak, books, goals, halls, quotes

    func said(_ n: Int) -> String {
        switch self {
        case .none: return ""
        case .streak: return "تتابع " + counted(n, one: "يوم واحد", two: "يومين", few: "أيام", many: "يومًا")
        case .books: return n == 1 ? "ختم كتاب كامل" : "ختم " + booksCounted(n)
        case .goals: return "إتمام وِردك \(ar(n)) " + unit(n, "مرات", "مرة")
        case .halls: return "القراءة من \(ar(n)) مجالات"
        case .quotes: return "حفظ \(ar(n)) " + unit(n, "مقتطفات", "مقتطفًا", "مقتطف")
        }
    }
}

/// What the reader has reached. Grains count for the glasses, minutes for the sands.
struct Feats: Equatable {
    var minutes = 0
    var grains = 0
    var streak = 0
    var books = 0
    var goals = 0
    var halls = 0
    var quotes = 0

    func of(_ deed: Deed) -> Int {
        switch deed {
        case .none: return 0
        case .streak: return streak
        case .books: return books
        case .goals: return goals
        case .halls: return halls
        case .quotes: return quotes
        }
    }
}

/// A glass or a sand and what opens it: an amount of reading, and a deed with it.
struct Prize: Identifiable, Equatable {
    let key: String
    let name: String
    let amount: Int
    var deed = Deed.none
    var times = 0

    var id: String { key }
    var sand: Bool { key.hasPrefix("s") }
    var number: Int { Int(key.dropFirst()) ?? 0 }
    func have(_ f: Feats) -> Int { sand ? f.minutes : f.grains }
    func done(_ f: Feats) -> Int { f.of(deed) }
    func met(_ f: Feats) -> Bool { have(f) >= amount && done(f) >= times }
    func fraction(_ f: Feats) -> Double {
        let time = amount <= 0 ? 1 : (Double(have(f)) / Double(amount)).bounded(0...1)
        return times == 0 ? time : time * 0.7 + (Double(done(f)) / Double(times)).bounded(0...1) * 0.3
    }
    /// What is still missing, in a few words.
    func left(_ f: Feats) -> String {
        let rest = amount - have(f)
        let time = rest <= 0 ? "" : sand ? (rest < 60 ? minutesName(rest) : durationText(rest)) : "\(grouped(rest)) " + unit(rest, "حبّات", "حبّة")
        return [time, done(f) < times ? deed.said(times) : ""].filter { !$0.isEmpty }.joined(separator: "، و")
    }

    /// A ladder that grows longer as it rises: its first step takes days, its last takes years. The numbers are the same on Android.
    static let all = [
        Prize(key: "g5", name: "سكينة", amount: 0),
        Prize(key: "g0", name: "ساعة الفيروز", amount: 150),
        Prize(key: "g4", name: "مدار القمر", amount: 1000, deed: .streak, times: 7),
        Prize(key: "g1", name: "ساعة العاج", amount: 3500, deed: .books, times: 1),
        Prize(key: "g2", name: "ساعة الفضّة", amount: 10000, deed: .streak, times: 40),
        Prize(key: "g3", name: "ساعة الذهب", amount: 25000, deed: .books, times: 10),
        Prize(key: "s0", name: "رمل الكهرمان", amount: 0),
        Prize(key: "s1", name: "الرمل المضيء", amount: 120),
        Prize(key: "s2", name: "رمل الورد", amount: 900, deed: .goals, times: 20),
        Prize(key: "s3", name: "غبار النجوم", amount: 3000, deed: .halls, times: 4),
        Prize(key: "s4", name: "جمر الغروب", amount: 8000, deed: .quotes, times: 40),
        Prize(key: "s5", name: "ثلج القمر", amount: 18000, deed: .goals, times: 200)
    ]
    static func of(_ key: String) -> Prize { all.first { $0.key == key } ?? all[0] }

    /// What was open under the old ladder stays with its owner.
    static func keptBefore(minutes: Int, grains: Int) -> Set<String> {
        guard minutes > 0 else { return [] }
        let glasses = [("g0", 0), ("g4", 0), ("g1", 300), ("g2", 1500), ("g3", 5000)].filter { grains >= $0.1 }
        let sands = [("s1", 0), ("s2", 10), ("s3", 25), ("s4", 45), ("s5", 120)].filter { minutes >= $0.1 }
        return Set((glasses + sands).map { $0.0 })
    }
}

extension Store {
    var feats: Feats {
        Feats(minutes: totals.minutes, grains: grains, streak: totals.longest, books: finished, goals: data.int("goals"),
              halls: catalog.directory.halls.filter { hall in hall.numbers.contains { data.int("cat-\($0)") > 0 } }.count, quotes: quotes.count)
    }

    /// What this library had before the new ladder, and what its owner had chosen by hand.
    private var kept: Set<String> {
        guard !data.flag("ladder") else { return [] }
        var all = Prize.keptBefore(minutes: totals.minutes, grains: grains)
        if (0...4).contains(data.int("glass", 5)) { all.insert("g\(data.int("glass", 5))") }
        if (1...5).contains(data.int("readingSand")) { all.insert("s\(data.int("readingSand"))") }
        return all
    }

    /// Once open it never closes, even if an excerpt or a book is removed later.
    func owns(_ key: String) -> Bool {
        if data.flag("own-" + key) { return true }
        let prize = Prize.of(key)
        return prize.amount == 0 || prize.met(feats) || kept.contains(key)
    }

    /// Writes down what the reader has earned, so it is not closed again. The first time it also keeps what the old ladder had opened.
    func settle() {
        guard settled, totals.minutes > 0 else { return }
        if !data.flag("ladder") {
            let old = kept
            edit { shelf in
                shelf["ladder"] = true
                for key in old { shelf["own-" + key] = true }
            }
        }
        let now = feats
        let new = Prize.all.filter { $0.amount > 0 && !data.flag("own-" + $0.key) && $0.met(now) }
        guard !new.isEmpty else { return }
        edit { shelf in for prize in new { shelf["own-" + prize.key] = true } }
        won += new
    }

    /// The next step among the glasses or among the sands, whichever is closer.
    func nearestPrize(_ now: Feats) -> Prize? {
        [Prize.all.first { !$0.sand && !owns($0.key) }, Prize.all.first { $0.sand && !owns($0.key) }]
            .compactMap { $0 }.max { $0.fraction(now) < $1.fraction(now) }
    }

    /// The nearest thing that waits for the reader: a sky first, then the glass or the sand that is most of the way.
    var nextPrize: (text: String, fraction: Double)? {
        let now = feats
        if let sky = ReadingSky.all.first(where: { $0.minutes > now.minutes }) {
            let before = ReadingSky.all[sky.id - 1].minutes
            return (text: "بقي \(minutesName(sky.minutes - now.minutes)) لفتح «\(sky.name)»", fraction: Double(now.minutes - before) / Double(sky.minutes - before))
        }
        guard let near = nearestPrize(now) else { return nil }
        return (text: "لفتح «\(near.name)»: " + near.left(now), fraction: near.fraction(now))
    }
}
