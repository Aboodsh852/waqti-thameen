import SwiftUI
import WidgetKit
import ActivityKit

struct SessionWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SessionAttributes.self) { context in
            HStack(spacing: 14) {
                Image(systemName: context.state.displayed(stale: context.isStale).resting ? "cup.and.saucer.fill" : "hourglass")
                    .font(.title).foregroundColor(.yellow)
                VStack(alignment: .leading, spacing: 3) {
                    Text("وقتي ثمين").font(.headline)
                    Text(context.state.displayed(stale: context.isStale).label).font(.subheadline)
                }
                Spacer(minLength: 6)
                SessionReadout(state: context.state.displayed(stale: context.isStale)).font(.title2.bold()).frame(maxWidth: 122)
            }.foregroundColor(.white).padding(16)
                .environment(\.layoutDirection, .rightToLeft)
                .activityBackgroundTint(Color(red: 0.025, green: 0.17, blue: 0.21))
                .activitySystemActionForegroundColor(.white)
                .widgetURL(URL(string: "waqti://focus"))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: "hourglass").foregroundColor(.yellow)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.state.displayed(stale: context.isStale).label).font(.subheadline.bold())
                }
                DynamicIslandExpandedRegion(.bottom) {
                    SessionReadout(state: context.state.displayed(stale: context.isStale)).font(.title.bold()).foregroundColor(.yellow)
                }
            } compactLeading: {
                Image(systemName: context.state.displayed(stale: context.isStale).resting ? "cup.and.saucer.fill" : "hourglass").foregroundColor(.yellow)
            } compactTrailing: {
                SessionReadout(state: context.state.displayed(stale: context.isStale)).font(.caption2).frame(width: 49)
            } minimal: {
                Image(systemName: context.state.displayed(stale: context.isStale).paused == nil ? "hourglass" : "pause.fill").foregroundColor(.yellow)
            }.widgetURL(URL(string: "waqti://focus")).keylineTint(.yellow)
        }
    }
}

private struct SessionReadout: View {
    let state: SessionAttributes.ContentState
    var body: some View {
        Group {
            if let paused = state.paused { Text(paused) }
            else { Text(timerInterval: state.start...state.end, countsDown: state.countdown) }
        }.monospacedDigit().lineLimit(1).minimumScaleFactor(0.72)
            .multilineTextAlignment(.center)
            .environment(\.locale, Locale(identifier: "ar"))
            .environment(\.layoutDirection, .leftToRight)
    }
}
