import UIKit
import WidgetKit

@MainActor
enum WidgetSnapshot {
    private static var last: DailySnapshot?
    private static var rendering: Task<Void, Never>?

    static func publish(_ store: Store) {
        guard let url = DailySnapshot.url else { return }
        let value = DailySnapshot(day: store.day, minutes: store.minutes, goal: store.goal,
                                  streak: store.totals.streak, title: store.current?.shortTitle.clipped(75) ?? "",
                                  glass: store.glass, sand: store.readingSand)
        guard last != value else { return }
        last = value
        rendering?.cancel()
        rendering = Task {
            var output = value
            let size = CGSize(width: 155, height: 250)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let image = UIGraphicsImageRenderer(size: size, format: format).image { canvas in
                let art = GlassPainter(context: canvas.cgContext, size: size, scale: 1, kind: value.glass, sand: value.sand ?? 0)
                let fraction = min(1, CGFloat(value.minutes) / CGFloat(max(1, value.goal)))
                art.render(fraction: fraction, angle: nil, lean: 0, seconds: 0, head: 0)
            }
            output.artwork = image.pngData()
            guard !Task.isCancelled else { return }
            do {
                let data = try JSONEncoder().encode(output)
                try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                WidgetCenter.shared.reloadTimelines(ofKind: DailySnapshot.kind)
            } catch {
                // Avoid showing the previous account's book if an update cannot be written.
                last = nil
                try? FileManager.default.removeItem(at: url)
                WidgetCenter.shared.reloadTimelines(ofKind: DailySnapshot.kind)
            }
        }
    }
}
