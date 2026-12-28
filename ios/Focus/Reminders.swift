import SwiftUI
import UserNotifications

/// One notice of the daily reading: its words, and the day that they are for. The words are those of Android (Outside.kt).
struct Reminder: Equatable {
    struct Words: Equatable {
        let title: String
        let body: String

        init(left: Int, begun: Bool = false, streak: Int = 0, book: String) {
            title = begun ? "أكمل وِردك اليوم" : streak > 1 ? "تتابعك \(daysNamed(streak))، أكمله اليوم" : "حان وِردك"
            body = !book.isEmpty ? "بقي \(minutesName(left)) مع «\(book)»" : begun ? "بقي من وِردك \(minutesName(left))" : "\(minutesName(left)) تكفي لتبدأ كتابًا"
        }

        /// the end of a session, of one of its rounds, or of the rest between two
        init(ending face: ClockFace) {
            if face.rest > 0 { title = "حان وقت العودة للكتاب"; body = "اقلب الساعة لتبدأ الجولة التالية." }
            else if face.completed + 1 < face.rounds {
                title = "أتممت الجولة \(ar(face.completed + 1)) من \(ar(face.rounds))"
                body = "افتح الساعة لتبدأ استراحتك، أو أكمل القراءة."
            } else { title = "أتممت جلستك"; body = "افتح الساعة لتسجّل الوقت، أو أكمل القراءة." }
        }
    }

    static let key = "reading.daily"

    let id: String
    let words: Words
    let when: DateComponents
    let repeats: Bool

    /// The days in a row as the app would count them today and in the two days after it, if nothing more were read. After that nothing is left of them.
    static func streaks(_ shelf: JSON, from day: String) -> [Int] {
        (0...2).map { ReadingTotals(shelf, today: Day.shift(day, $0)).streak }
    }

    /// What the system will say by itself if the app is never opened again. Nothing is asked for a day that would not be true on it:
    /// what is left of today is said today only, and the days in a row only while they last. The other days have the same words, week after week.
    /// A weekly notice cannot begin later than its next day, so the weekday of a day that has words of its own, or none, is asked for by its dates.
    static func plan(now: Date, calendar: Calendar, at: Int, goal: Int, done: Int, streaks: [Int], book: String, reading: Date? = nil) -> [Reminder] {
        guard at >= 0 else { return [] }
        let hour = at / 60, minute = at % 60
        let usual = Words(left: goal, book: book)
        func words(_ ahead: Int) -> Words? {
            let streak = streaks[safe: ahead] ?? 0
            guard ahead == 0 else { return Words(left: goal, streak: streak, book: book) }
            guard let due = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: now), due > now else { return usual }
            // in the last seconds the system could take the words of today for those of the next week
            let quiet = done >= goal || due < (reading ?? now) || due.timeIntervalSince(now) < 3
            return quiet ? nil : Words(left: goal - done, begun: done > 0, streak: streak, book: book)
        }
        var list = [Reminder](), later = [Reminder]() // the nearest days are asked for first
        for ahead in 0..<7 {
            guard let day = calendar.date(byAdding: .day, value: ahead, to: now) else { continue }
            let said = words(ahead)
            if let said {
                let weekday = calendar.component(.weekday, from: day)
                let when = DateComponents(hour: hour, minute: minute, second: 0, weekday: weekday)
                list.append(Reminder(id: "\(key).\(weekday)", words: said, when: when, repeats: said == usual))
            }
            guard said != usual else { continue }
            for week in 1...8 {
                guard let date = calendar.date(byAdding: .day, value: 7 * week, to: day) else { continue }
                let d = calendar.dateComponents([.year, .month, .day], from: date)
                let when = DateComponents(year: d.year, month: d.month, day: d.day, hour: hour, minute: minute, second: 0)
                later.append(Reminder(id: "\(key).\(d.year ?? 0)-\(d.month ?? 0)-\(d.day ?? 0)", words: usual, when: when, repeats: false))
            }
        }
        return list + later
    }

    /// What is shown of a notice that comes while the app is open. The clock rings its own bell, and a reader at his book is not told to read.
    static func shown(_ open: String, front: Bool, clock: Bool, reading: Bool) -> UNNotificationPresentationOptions {
        guard front else { return [.banner, .list, .sound] }
        if open == "focus" { return clock ? [] : [.banner, .list] }
        return reading ? [] : [.banner, .list, .sound]
    }

    var stamp: String { [words.title, words.body, "\(when.hour ?? 0):\(when.minute ?? 0)", "\(repeats)"].joined(separator: "\n") }

    /// No time zone is named, so eight in the evening is eight wherever the reader is. A date names its calendar, for the device may count in another one.
    var request: UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = words.title
        content.body = words.body
        content.sound = .default
        content.threadIdentifier = Self.key
        content.userInfo = ["open": "read", "stamp": stamp]
        var date = when
        if date.year != nil { date.calendar = Calendar(identifier: .gregorian) }
        return UNNotificationRequest(identifier: id, content: content,
                                     trigger: UNCalendarNotificationTrigger(dateMatching: date, repeats: repeats))
    }
}

/// The system is spoken to through another process. The app stays awake until the last word is said, even if the reader has just left it.
@MainActor
private final class Wakeful {
    private var task = UIBackgroundTaskIdentifier.invalid

    init() {
        task = UIApplication.shared.beginBackgroundTask(withName: "reading.reminders") { [weak self] in self?.end() }
    }

    func end() {
        guard task != .invalid else { return }
        UIApplication.shared.endBackgroundTask(task)
        task = .invalid
    }
}

@MainActor
enum Reminders {
    /// nobody has asked the reader yet, the notices come, or the system holds them back
    enum Access { case unasked, allowed, blocked }

    private static let timerKey = "reading.session"
    private static var bellTask: Task<Void, Never>?
    private static var dailyTask: Task<Void, Never>?
    /// the bell that the system holds: when it rings, and whether it ends a rest
    private static var bell: (due: Date, rest: Bool)?
    private static var latest: [Reminder]?
    /// the days in a row are counted again only after they may have changed
    private static var runs: (key: String, days: [Int]) = ("", [])
    private static weak var reader: Store?

    static var dailyValue: Int {
        (UserDefaults.standard.object(forKey: "daily.time") as? Int ?? -1).bounded(-1...1439)
    }

    /// the tests and the previews never speak to the system
    private static var silent: Bool {
        #if DEBUG
        return Web.isSampleRun
        #else
        return false
        #endif
    }

    static func access() async -> Access {
        guard !silent else { return .unasked }
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .notDetermined: return .unasked
        case .authorized, .provisional, .ephemeral: return .allowed
        default: return .blocked
        }
    }

    /// The system puts the question once. After that only its own settings change the answer.
    static func authorize() async -> Bool {
        guard !silent else { return true }
        if await access() == .unasked {
            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        }
        return await access() == .allowed
    }

    /// One after another: what is asked last is what the system is left with.
    private static func after(_ prior: Task<Void, Never>?, _ work: @escaping @MainActor (UNUserNotificationCenter) async -> Void) -> Task<Void, Never> {
        prior?.cancel()
        let lease = Wakeful()
        return Task {
            await prior?.value
            if !Task.isCancelled { await work(UNUserNotificationCenter.current()) }
            lease.end()
        }
    }

    static func cancelClock() {
        bell = nil
        bellTask = after(bellTask) { center in
            center.removePendingNotificationRequests(withIdentifiers: [timerKey])
            center.removeDeliveredNotifications(withIdentifiers: [timerKey])
        }
    }

    /// the end of a session or of a rest, as it is given to the system
    static func request(_ words: Reminder.Words, due: Date) -> UNNotificationRequest {
        let message = UNMutableNotificationContent()
        message.title = words.title
        message.body = words.body
        message.sound = .default
        message.threadIdentifier = timerKey
        message.userInfo = ["open": "focus"]
        return UNNotificationRequest(identifier: timerKey, content: message,
                                     trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(1, due.timeIntervalSinceNow), repeats: false))
    }

    /// The end of a session or of a rest is told even when the app is closed.
    static func clock(_ state: ClockFace) {
        let rest = state.rest > 0
        let left = rest ? state.rest : state.running ? state.target * 60 - state.seconds : 0
        guard left > 0 else { cancelClock(); return }
        let due = Date().addingTimeInterval(Double(left))
        // The same bell is with the system already. Taking it back and sending it again as the app goes to sleep is how it could be lost.
        if let bell, bell.rest == rest, abs(bell.due.timeIntervalSince(due)) < 2 { return }
        bell = (due, rest)
        let words = Reminder.Words(ending: state)
        bellTask = after(bellTask) { center in
            center.removeDeliveredNotifications(withIdentifiers: [timerKey])
            var sent = false
            if due > Date(), await access() == .allowed {
                sent = (try? await center.add(request(words, due: due))) != nil
            }
            guard !sent else { return }
            center.removePendingNotificationRequests(withIdentifiers: [timerKey])
            if bell?.due == due { bell = nil }
        }
    }

    static func setDaily(_ minutes: Int, store: Store) {
        guard !store.isPreview else { return }
        UserDefaults.standard.set(minutes.bounded(-1...1439), forKey: "daily.time")
        latest = nil
        updateDaily(store)
    }

    /// The reader is in the app: what was said to bring him back is cleared away, and what the system still holds is checked,
    /// for the notices may have been switched off and on again in its settings.
    static func opened(_ store: Store) {
        guard !store.isPreview else { return }
        latest = nil
        bell = nil
        updateDaily(store)
        Task {
            let center = UNUserNotificationCenter.current()
            let told = await center.deliveredNotifications().map { $0.request.identifier }
            center.removeDeliveredNotifications(withIdentifiers: told.filter { $0.hasPrefix(Reminder.key) })
        }
    }

    static func updateDaily(_ store: Store) {
        guard !store.isPreview else { return }
        reader = store
        let now = Date(), today = Day.key(now), at = dailyValue
        let key = "\(store.owner) \(today) \(store.totals.days) \(store.totals.minutes)"
        if at >= 0 && runs.key != key { runs = (key, Reminder.streaks(store.data, from: today)) }
        let wanted = Reminder.plan(now: now, calendar: Day.calendar, at: at, goal: store.goal, done: store.minutes(on: today), streaks: runs.days,
                                   book: store.current?.shortTitle.upTo(60) ?? "", reading: store.clock.until)
        guard wanted != latest else { return }
        latest = wanted
        dailyTask = after(dailyTask) { center in
            // Only what has changed is taken back or sent: a day that stays the same is never without its notice.
            let waiting = await center.pendingNotificationRequests()
            guard !Task.isCancelled else { return }
            let ids = Set(wanted.map(\.id))
            center.removePendingNotificationRequests(withIdentifiers: waiting.map { $0.identifier }.filter { $0.hasPrefix(Reminder.key) && !ids.contains($0) })
            guard !wanted.isEmpty, await access() == .allowed else { return }
            let held = Set(waiting.map { $0.identifier + ($0.content.userInfo["stamp"] as? String ?? "") })
            do {
                for item in wanted where !held.contains(item.id + item.stamp) {
                    guard !Task.isCancelled else { return }
                    try await center.add(item.request)
                }
            } catch { latest = nil }
        }
    }

    /// what is shown of a notice while the app is open
    static func shown(_ open: String) -> UNNotificationPresentationOptions {
        var reading = false
        if let reader { reading = reader.sitting != nil || reader.clock.until != nil || reader.minutes >= reader.goal }
        return Reminder.shown(open, front: UIApplication.shared.applicationState == .active, clock: reader?.focusVisible == true, reading: reading)
    }
}

/// The system holds the notices back, and only its own settings let them through.
struct NoticesOff: View {
    @Environment(\.openURL) private var openURL
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Hint(text, icon: "bell.slash")
            ActionButton("افتح الإعدادات", "gearshape", tint: .secondary) {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
            }
        }
    }
}

struct ReminderView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.scenePhase) private var phase
    @State private var time = Date()
    @State private var access: Reminders.Access?
    @State private var enabled = Reminders.dailyValue >= 0
    @State private var busy = false
    private var blocked: Bool { access == .blocked }

    var body: some View {
        PageScreen("موعد القراءة", subtitle: "اختر موعدًا هادئًا من يومك") {
            VStack(alignment: .leading, spacing: 14) {
                // never «on» while the system holds the notices back
                Toggle("ذكّرني كل يوم", isOn: Binding(get: { enabled && !blocked }, set: { enabled = $0 }))
                    .font(.waqti(17, bold: true)).disabled(blocked)
                if enabled && !blocked {
                    DatePicker("الوقت", selection: $time, displayedComponents: .hourAndMinute)
                        .datePickerStyle(.wheel).labelsHidden().frame(maxWidth: .infinity)
                        .accessibilityLabel("وقت القراءة")
                    Text("تذكير واحد، ولا يصلك وأنت تقرأ، ولا إن كنت أتممت وِردك.")
                        .font(.waqti(14)).foregroundColor(Ink.muted)
                }
            }.tile()
            if blocked {
                NoticesOff("الإشعارات مغلقة، فلن يصلك التذكير. اسمح بها من إعدادات الجهاز.")
            } else {
                ActionButton("حفظ الموعد", "bell") { save() }.disabled(busy)
            }
        }
        .onAppear {
            let at = Reminders.dailyValue < 0 ? 1200 : Reminders.dailyValue
            time = Day.calendar.date(bySettingHour: at / 60, minute: at % 60, second: 0, of: Date()) ?? Date()
        }
        // the answer may have been changed in the settings while the app was away
        .task(id: phase) {
            let first = access == nil
            let answer = await Reminders.access()
            if first && answer == .unasked { enabled = false } // a time that came from an older device: this one has not asked yet
            access = answer
        }
    }

    private func save() {
        busy = true
        Task {
            defer { busy = false }
            let parts = Day.calendar.dateComponents([.hour, .minute], from: time)
            Reminders.setDaily(enabled ? (parts.hour ?? 0) * 60 + (parts.minute ?? 0) : -1, store: store)
            if enabled {
                // The time is kept even if the answer is no: once the settings allow it, the reminder comes by itself.
                guard await Reminders.authorize() else { access = .blocked; return }
                Reminders.opened(store)
            }
            store.show(enabled ? "حُفظ تذكير القراءة" : "توقّف التذكير")
            store.pop()
        }
    }
}
