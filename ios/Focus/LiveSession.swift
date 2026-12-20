import ActivityKit
import UIKit

@MainActor
enum LiveSession {
    static let preference = "show.focus.activity"
    private static var update: Task<Void, Never>?

    static var available: Bool {
        if #available(iOS 16.2, *) { return ActivityAuthorizationInfo().areActivitiesEnabled }
        return false
    }

    static func refresh(_ record: FocusRecord, _ face: ClockFace) {
        guard #available(iOS 16.2, *) else { return }
        let visible = UserDefaults.standard.bool(forKey: preference) && available && face.begun
        let enabled = visible && (face.running || face.rest > 0 || face.seconds > 0)
        let before = update
        update = Task {
            await before?.value
            let sessions = Activity<SessionAttributes>.activities
            let keep = enabled ? sessions.first { $0.attributes.receipt == record.receipt } : nil
            for session in sessions where session.id != keep?.id {
                await session.end(nil, dismissalPolicy: .immediate)
            }
            guard enabled else { return }
            let now = Date()
            let resting = face.rest > 0
            let left = resting ? face.rest : max(0, face.target * 60 - face.seconds)
            let countdown = resting || left > 0
            let overtime = !resting && face.finished
            let elapsed = resting ? 300 - face.rest : overtime ? face.seconds - face.target * 60 : face.seconds
            let start = now.addingTimeInterval(-Double(max(0, elapsed)))
            let end = countdown ? now.addingTimeInterval(Double(left)) : now.addingTimeInterval(Double(max(0, 21_600 - face.seconds)))
            let paused = !face.running && !resting ? face.display : nil
            let state = SessionAttributes.ContentState(start: start, end: max(start, end), countdown: countdown,
                                                       resting: resting, overtime: overtime, paused: paused, round: face.completed + 1,
                                                       rounds: face.rounds)
            let content = ActivityContent(state: state, staleDate: paused == nil ? end : nil)
            if let keep {
                await keep.update(content)
            } else if UIApplication.shared.applicationState == .active {
                let attributes = SessionAttributes(receipt: record.receipt)
                _ = try? Activity<SessionAttributes>.request(attributes: attributes, content: content, pushType: nil)
            }
        }
    }
}
