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

/// New appearances never change the four original saved finish IDs.
struct SandMaterial: Identifiable, Hashable {
    let id: Int
    let name: String
    let minutes: Int
    let hue: UInt
    let light: UInt
    let red: Double
    let green: Double
    let blue: Double
    let radiance: Double

    static let all: [Self] = [
        .init(id: 0, name: "رمل الكهرمان", minutes: 0, hue: 0xDF9B44, light: 0xFFEDAE, red: 0, green: 0, blue: 0, radiance: 0),
        .init(id: 1, name: "الرمل المضيء", minutes: 0, hue: 0x16C9BF, light: 0x9FFFEA, red: -1.08, green: 0.31, blue: 0.81, radiance: 0.78),
        .init(id: 2, name: "رمل الورد", minutes: 10, hue: 0xDF557D, light: 0xFFCDD9, red: 0.11, green: -0.46, blue: 0.49, radiance: 0.25),
        .init(id: 3, name: "غبار النجوم", minutes: 25, hue: 0x8B68EC, light: 0xE0D5FF, red: -0.51, green: -0.43, blue: 1.05, radiance: 0.72),
        .init(id: 4, name: "جمر الغروب", minutes: 45, hue: 0xEF5923, light: 0xFFD385, red: 0.37, green: -0.57, blue: -0.34, radiance: 0.62),
        .init(id: 5, name: "ثلج القمر", minutes: 120, hue: 0x84C5EF, light: 0xEAFAFF, red: -0.63, green: 0.18, blue: 1.12, radiance: 0.62)
    ]

    static func selected(_ choice: Int, total: Int) -> Int {
        guard let item = all[safe: choice], item.minutes <= total else { return 0 }
        return choice
    }

    static func earned(total: Int, minutes: Int) -> [Self] {
        all.filter { $0.minutes > 0 && $0.minutes > total - minutes && $0.minutes <= total }
    }
}

extension Store {
    var readingSand: Int { SandMaterial.selected(data.int("readingSand"), total: totals.minutes) }
    func dressClock(_ kind: Int, sand: Int) {
        guard let finish = GlassFinish.all[safe: kind], finish.threshold <= grains,
              let material = SandMaterial.all[safe: sand], material.minutes <= totals.minutes else { return }
        edit { $0["glass"] = kind; $0["readingSand"] = sand }
    }
}

/// From the same monotonic timebase as the digital clock. Animation callbacks do not advance time.
struct SandMotion {
    let instant: ContinuousClock.Instant
    let elapsed: Double
    let target: Int
    let rest: Double
    let active: Bool

    func fraction(after seconds: Double) -> Double {
        let delta = active ? max(0, seconds) : 0
        if rest > 0 { return (1 - max(0, rest - delta) / 300).bounded(0...1) }
        let value = max(0, elapsed + delta)
        if target <= 0 { return value.truncatingRemainder(dividingBy: 3600) / 3600 }
        return min(1, value / (Double(target) * 60))
    }

    var current: Double {
        let d = instant.duration(to: .now).components
        return fraction(after: Double(d.seconds) + Double(d.attoseconds) / 1e18)
    }
}
