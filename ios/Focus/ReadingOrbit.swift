import Foundation

/// Local previews are computed in seconds. Only a saved reading can unlock a sky.
struct ReadingOrbit: Equatable {
    let target: Int
    let credited: Int
    let live: Int

    init(target: Int, saved: Int, seconds: Int = 0) {
        self.target = target.bounded(5...180)
        credited = saved.bounded(0...1440)
        live = seconds.bounded(0...21600)
    }

    var remaining: Int { max(0, target - credited) }
    var session: Int { remaining > 0 ? remaining : 5 }
    var current: Int { credited + live / 60 }
    var stars: Int { min(4, (credited * 60 + live) * 4 / (target * 60)) }
    var fraction: Double { min(1, Double(credited * 60 + live) / Double(target * 60)) }
    var dailyHit: Bool { remaining > 0 && live >= remaining * 60 }
    var shortLabel: String { remaining > 0 ? "أكمل في \(ar(remaining)) د" : "زد ٥ دقائق" }
}

struct ReadingSky: Identifiable, Equatable {
    let id: Int
    let name: String
    let minutes: Int

    static let all = [
        ReadingSky(id: 0, name: "ليل الفيروز", minutes: 0),
        ReadingSky(id: 1, name: "فجر الوادي", minutes: 5),
        ReadingSky(id: 2, name: "شفق الرّمّان", minutes: 30),
        ReadingSky(id: 3, name: "أضواء الشمال", minutes: 90)
    ]

    static func unlocked(_ total: Int) -> Int {
        all.last { $0.minutes <= total }?.id ?? 0
    }
    static func selected(_ choice: Int, total: Int) -> Int {
        (0...unlocked(total)).contains(choice) ? choice : 0
    }
    static func newSky(total: Int, earned: Int) -> ReadingSky? {
        guard earned > 0, total >= 0 else { return nil }
        let i = unlocked(total)
        return i > unlocked(max(0, total - earned)) ? all[i] : nil
    }
}

extension Store {
    var sky: Int { ReadingSky.selected(data.int("readingSky"), total: totals.minutes) }
    var todayOrbit: ReadingOrbit { ReadingOrbit(target: goal, saved: minutes) }
}
