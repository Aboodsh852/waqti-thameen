import SwiftUI
import UserNotifications

@MainActor
enum Reminders {
    private static let timerKey = "reading.session"
    private static let dailyKey = "reading.daily"
    private static var bellTask: Task<Void, Never>?
    private static var dailyTask: Task<Void, Never>?
    private static var latestDaily = ""

    static var dailyValue: Int {
        (UserDefaults.standard.object(forKey: "daily.time") as? Int ?? -1).bounded(-1...1439)
    }

    static func authorize() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let status = await center.notificationSettings().authorizationStatus
        if status == .notDetermined { return (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false }
        return status == .authorized || status == .provisional || status == .ephemeral
    }

    static func cancelClock() {
        let prior = bellTask
        prior?.cancel()
        bellTask = Task {
            await prior?.value
            let center = UNUserNotificationCenter.current()
            center.removePendingNotificationRequests(withIdentifiers: [timerKey])
            center.removeDeliveredNotifications(withIdentifiers: [timerKey])
        }
    }

    static func clock(_ state: ClockFace) {
        cancelClock()
        let length = state.rest > 0 ? state.rest : state.target * 60 - state.seconds
        guard length > 0, state.rest > 0 || state.running else { return }
        let clear = bellTask
        let due = Date().addingTimeInterval(Double(length))
        bellTask = Task {
            await clear?.value
            guard !Task.isCancelled else { return }
            let center = UNUserNotificationCenter.current()
            let status = await center.notificationSettings().authorizationStatus
            guard !Task.isCancelled, status == .authorized || status == .provisional else { return }
            let message = UNMutableNotificationContent()
            message.title = state.rest > 0 ? "حان وقت العودة للكتاب" : "أتممت وقت جلستك"
            message.body = state.rest > 0 ? "أدر الساعة لبدء الجولة التالية." : "افتح الساعة لتسجّل وقتك أو تابع القراءة."
            message.sound = .default
            message.userInfo = ["open": "focus"]
            guard due > Date() else { return }
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, due.timeIntervalSinceNow), repeats: false)
            try? await center.add(UNNotificationRequest(identifier: timerKey, content: message, trigger: trigger))
        }
    }

    static func setDaily(_ minutes: Int, store: Store) {
        UserDefaults.standard.set(minutes.bounded(-1...1439), forKey: "daily.time")
        latestDaily = ""
        updateDaily(store)
    }

    static func updateDaily(_ store: Store) {
        let at = dailyValue
        let today = store.day
        let done = store.minutes >= store.goal
        let calendar = Day.calendar
        let now = Date()
        let current = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
        let skipToday = done && current < at
        let signature = "\(store.owner)-\(today)-\(at)-\(store.goal)-\(skipToday)-\(calendar.timeZone.identifier)"
        guard latestDaily != signature else { return }
        latestDaily = signature
        let prior = dailyTask
        prior?.cancel()
        let goal = store.goal
        dailyTask = Task {
            await prior?.value
            guard !Task.isCancelled else { return }
            let center = UNUserNotificationCenter.current()
            let ids = (0..<32).map { dailyKey + ".\($0)" }
            center.removePendingNotificationRequests(withIdentifiers: ids + [dailyKey])
            guard at >= 0 else { return }
            let status = await center.notificationSettings().authorizationStatus
            guard !Task.isCancelled else { return }
            guard status == .authorized || status == .provisional else { latestDaily = ""; return }
            let content = UNMutableNotificationContent()
            content.title = "حان وِردك"
            content.body = "هدفك اليوم \(ar(goal)) دقيقة. افتح كتابك من حيث توقّفت."
            content.sound = .default
            content.userInfo = ["open": "read"]
            var time = DateComponents()
            time.hour = at / 60
            time.minute = at % 60
            do {
                if !skipToday {
                    let trigger = UNCalendarNotificationTrigger(dateMatching: time, repeats: true)
                    try await center.add(UNNotificationRequest(identifier: dailyKey, content: content, trigger: trigger))
                    return
                }
                // iOS cannot postpone just the first firing of a repeating request.
                // Cover the coming days until the next foreground refresh restores it.
                for i in 1...ids.count {
                    guard !Task.isCancelled else { return }
                    guard let date = Day.date(Day.shift(today, i)) else { continue }
                    var parts = calendar.dateComponents([.year, .month, .day], from: date)
                    parts.calendar = calendar
                    parts.hour = time.hour
                    parts.minute = time.minute
                    let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
                    try await center.add(UNNotificationRequest(identifier: ids[i - 1], content: content, trigger: trigger))
                }
            } catch {
                if !Task.isCancelled { latestDaily = "" }
            }
        }
    }
}

struct ReminderView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.openURL) private var openURL
    @State private var time = Date()
    @State private var denied = false
    @State private var enabled = Reminders.dailyValue >= 0
    @State private var busy = false

    var body: some View {
        PageScreen("موعد القراءة", subtitle: "اختر موعدًا هادئًا من يومك") {
            VStack(alignment: .leading, spacing: 14) {
                Toggle("ذكّرني كل يوم", isOn: $enabled).font(.waqti(17, bold: true))
                if enabled {
                    DatePicker("الوقت", selection: $time, displayedComponents: .hourAndMinute)
                        .datePickerStyle(.wheel).labelsHidden().frame(maxWidth: .infinity)
                        .accessibilityLabel("وقت القراءة")
                    Text("يتوقف التذكير لبقية اليوم عند بلوغ هدفك.")
                        .font(.waqti(14)).foregroundColor(Ink.muted)
                }
            }.tile()
            if denied {
                Hint("الإشعارات مغلقة. اسمح بها من إعدادات الآيفون لتتلقى التذكير.")
                ActionButton("افتح الإعدادات", "gearshape", tint: .secondary) {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            }
            ActionButton("حفظ الموعد", "bell") {
                busy = true
                Task {
                    defer { busy = false }
                    if enabled {
                        guard await Reminders.authorize() else { denied = true; return }
                        let parts = Day.calendar.dateComponents([.hour, .minute], from: time)
                        Reminders.setDaily((parts.hour ?? 0) * 60 + (parts.minute ?? 0), store: store)
                    } else {
                        Reminders.setDaily(-1, store: store)
                    }
                    store.show(enabled ? "حُفظ تذكير القراءة" : "توقّف التذكير")
                    store.pop()
                }
            }.disabled(busy)
        }
        .onAppear {
            let at = Reminders.dailyValue < 0 ? 1200 : Reminders.dailyValue
            time = Day.calendar.date(bySettingHour: at / 60, minute: at % 60, second: 0, of: Date()) ?? Date()
        }
    }
}
