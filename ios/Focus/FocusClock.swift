import SwiftUI

// The wall-clock anchors survive relaunch. While the process lives we time intervals
// with ContinuousClock so a time-zone or clock adjustment cannot create reading time.
struct FocusRecord: Codable, Equatable {
    var target = 25
    var bookID = ""
    var rounds = 1
    var completed = 0
    var held: TimeInterval = 0
    var started: Date?
    var restUntil: Date?
    var receipt = UUID().uuidString
    var begun = false
    /// where the device's own clock stood when this was written, and in which run of the device
    var mark: Double?
    var boot: String?

    mutating func sanitize() {
        target = target.bounded(0...180)
        rounds = target == 0 ? 1 : rounds.bounded(1...4)
        completed = completed.bounded(0...(rounds - 1))
        held = held.isFinite ? held.bounded(0...21_600) : 0
        if let m = mark, !m.isFinite || m < 0 { mark = nil }
        if started != nil { restUntil = nil; begun = true }
        if !bookID.fileKey { bookID = "" }
    }

    func elapsed(at now: Date) -> TimeInterval {
        (held + (started.map { max(0, now.timeIntervalSince($0)) } ?? 0)).bounded(0...21_600)
    }

    func rest(at now: Date) -> TimeInterval {
        (restUntil?.timeIntervalSince(now) ?? 0).bounded(0...300)
    }
}

/// The device's own clock goes on while it sleeps, and nobody can set it. It begins again only when the device is started again.
enum DeviceClock {
    static func now() -> Double { Double(clock_gettime_nsec_np(CLOCK_MONOTONIC)) / 1e9 }
    static let run: String? = {
        var size = 0
        guard sysctlbyname("kern.bootsessionuuid", nil, &size, nil, 0) == 0, size > 1 else { return nil }
        var text = [CChar](repeating: 0, count: size)
        guard sysctlbyname("kern.bootsessionuuid", &text, &size, nil, 0) == 0 else { return nil }
        return String(cString: text)
    }()
}

extension FocusRecord {
    /// The reading time of a clock that went on while the app was closed. In the same run of the device its own clock tells it, whatever was done to the time of
    /// day. After a restart only the time of day is left, which anyone may set: then no more than the chosen measure is counted, or an hour when it was open.
    func resumed(now: Date, device: Double, run: String?) -> TimeInterval {
        guard started != nil else { return held.bounded(0...21_600) }
        if let mark, boot == run, device >= mark { return (held + device - mark).bounded(0...21_600) }
        return min(elapsed(at: now), max(held, Double(target > 0 ? target : 60) * 60))
    }
}

struct ClockFace: Equatable {
    let seconds: Int
    let rest: Int
    let target: Int
    let running: Bool
    let begun: Bool
    let completed: Int
    let rounds: Int

    var finished: Bool { target > 0 && seconds >= target * 60 }
    var canBreak: Bool { finished && completed + 1 < rounds && rest == 0 }
    var canFlip: Bool { !running && rest == 0 && (!begun || seconds == 0) }
    var display: String {
        clockText(rest > 0 ? rest : target == 0 ? seconds : abs(target * 60 - seconds))
    }
    var fraction: Double {
        if rest > 0 { return 1 - Double(rest) / 300 }
        if target == 0 { return Double(seconds % 3600) / 3600 }
        return min(1, Double(seconds) / Double(target * 60))
    }

    var description: String {
        if rest > 0 { return "استراحة، أرِح عينيك وانظر إلى البعيد" }
        if finished { return seconds == target * 60 ? "اكتمل وقت القراءة" : "وقت إضافي بعد " + ofMinutes(target) }
        if running { return target == 0 ? "وقت مفتوح" : "المتبقّي من " + ofMinutes(target) }
        if begun { return completed > 0 && seconds == 0 ? "جولة جديدة حين تشاء" : "توقّف مؤقّت" }
        return "اقلب الساعة بإصبعك أو المسها لتبدأ"
    }
}

@MainActor
final class FocusClock: ObservableObject {
    @Published private(set) var record = FocusRecord()
    private var owner = "guest"
    private var runAnchor: ContinuousClock.Instant?
    private var restAnchor: ContinuousClock.Instant?
    private var restDuration: TimeInterval = 0
    private let defaults: UserDefaults
    private let notify: Bool
    private let inMemory: Bool
    private var signal: Task<Void, Never>?

    init(defaults: UserDefaults = .standard, notify: Bool = true, inMemory: Bool = false) {
        self.defaults = defaults
        self.notify = notify && !inMemory
        self.inMemory = inMemory
    }

    var isRunning: Bool { record.started != nil }
    var hasSession: Bool { record.begun }

    static func clear(owner: String) { UserDefaults.standard.removeObject(forKey: "focus-" + owner) }

    func restore(owner: String) {
        self.owner = owner
        var saved = defaults.data(forKey: "focus-" + owner).flatMap { try? JSONDecoder().decode(FocusRecord.self, from: $0) } ?? FocusRecord()
        saved.sanitize()
        let now = Date()
        runAnchor = nil
        restAnchor = nil
        if saved.started != nil {
            saved.held = saved.resumed(now: now, device: DeviceClock.now(), run: DeviceClock.run)
            saved.started = now
            runAnchor = .now
        } else if saved.restUntil != nil {
            restDuration = saved.rest(at: now)
            restAnchor = .now
        }
        saved.mark = nil
        saved.boot = nil
        record = saved
        persist()
    }

    private func elapsed(_ instant: ContinuousClock.Instant) -> TimeInterval {
        let components = instant.duration(to: .now).components
        return max(0, Double(components.seconds) + Double(components.attoseconds) / 1e18)
    }

    private func readingTime() -> TimeInterval {
        if let anchor = runAnchor, isRunning { return min(21_600, record.held + elapsed(anchor)) }
        return record.elapsed(at: Date())
    }

    func sandMotion() -> SandMotion {
        let instant = ContinuousClock.now
        let rest = restAnchor.map { max(0, restDuration - elapsed($0)) } ?? record.rest(at: Date())
        return SandMotion(instant: instant, elapsed: readingTime(), target: record.target, rest: rest,
                          active: rest > 0 || isRunning)
    }

    var nextTick: Double {
        let motion = sandMotion()
        if motion.rest > 0 {
            let fraction = motion.rest.truncatingRemainder(dividingBy: 1)
            return fraction > 0 ? fraction : 1
        }
        return 1 - motion.elapsed.truncatingRemainder(dividingBy: 1)
    }

    func face() -> ClockFace {
        let rest = restAnchor.map { max(0, restDuration - elapsed($0)) } ?? record.rest(at: Date())
        return ClockFace(seconds: Int(readingTime()), rest: Int(ceil(rest)), target: record.target, running: isRunning,
                         begun: record.begun, completed: record.completed, rounds: record.rounds)
    }

    func configure(minutes: Int, rounds: Int) {
        guard !hasSession else { return }
        var changed = record
        changed.target = minutes
        changed.rounds = rounds
        changed.sanitize()
        record = changed
        persist()
    }

    func choose(_ book: Book?) {
        record.bookID = book?.id ?? ""
        persist()
    }

    func start() {
        guard !isRunning else { return }
        restAnchor = nil
        restDuration = 0
        runAnchor = .now
        var next = record
        next.restUntil = nil
        next.started = Date()
        next.begun = true
        record = next
        persist()
    }

    func pause() {
        guard isRunning else { return }
        var changed = record
        changed.held = readingTime()
        changed.started = nil
        runAnchor = nil
        record = changed
        persist()
    }

    func suspend() {
        pause()
        signal?.cancel()
        if notify { Reminders.cancelClock() }
    }

    func reset() {
        runAnchor = nil
        restAnchor = nil
        restDuration = 0
        record = FocusRecord(target: record.target, bookID: record.bookID, rounds: record.rounds)
        persist()
    }

    /// ten minutes past the measure, or two hours of an open one: perhaps the clock was forgotten, and the reader is asked
    var forgotten: Bool { Int(readingTime()) > limit }
    private var limit: Int { record.target > 0 ? record.target * 60 + 600 : 7200 }
    var allowed: Int { record.target > 0 ? record.target : 60 }

    /// Till then the reader is at his book, or resting between two rounds, and is not reminded to read.
    var until: Date? {
        let state = face()
        guard state.running || state.rest > 0 else { return nil }
        return Date().addingTimeInterval(Double(state.rest > 0 ? state.rest : limit - state.seconds))
    }

    func finish(in store: Store, show: Bool = true, takeBreak: Bool = false, most: Int = 600) {
        let state = face()
        guard state.begun else { return }
        let minutes = min((state.seconds + 30) / 60, most)
        if minutes > 0 {
            store.log(minutes, book: store.find(record.bookID), show: show && !takeBreak, receipt: record.receipt)
        }
        if takeBreak && state.canBreak {
            runAnchor = nil
            restAnchor = .now
            restDuration = 300
            record = FocusRecord(target: record.target, bookID: record.bookID, rounds: record.rounds,
                                 completed: record.completed + 1, restUntil: Date().addingTimeInterval(300), begun: true)
            persist()
        } else {
            reset()
        }
    }

    func persist() {
        guard !inMemory else { return }
        // Checkpoint the monotonic duration instead of persisting an old wall-clock
        // start after the device time has changed.
        var saved = record
        let now = Date()
        if isRunning {
            saved.held = readingTime()
            saved.started = now
            saved.mark = DeviceClock.now()
            saved.boot = DeviceClock.run
        }
        if let anchor = restAnchor {
            let left = max(0, restDuration - elapsed(anchor))
            saved.restUntil = left > 0 ? now.addingTimeInterval(left) : nil
        }
        if let data = try? JSONEncoder().encode(saved) { defaults.set(data, forKey: "focus-" + owner) }
        guard notify else { return }
        let current = face()
        Reminders.clock(current)
        LiveSession.refresh(record, current)
        armSignal(current)
    }

    private func armSignal(_ state: ClockFace) {
        signal?.cancel()
        let waiting: TimeInterval
        if state.rest > 0 {
            waiting = restAnchor.map { max(0, restDuration - elapsed($0)) } ?? record.rest(at: Date())
        } else if state.running && !state.finished && state.target > 0 {
            waiting = max(0, Double(state.target * 60) - readingTime())
        } else { return }
        let due = ContinuousClock.now.advanced(by: .seconds(waiting))
        signal = Task { [weak self] in
            do { try await Task.sleep(until: due, clock: .continuous) } catch { return }
            guard let self, !Task.isCancelled else { return }
            let now = self.face()
            if due.duration(to: .now) < .seconds(2) { Sensory.shared.bell() }
            LiveSession.refresh(self.record, now)
        }
    }
}
