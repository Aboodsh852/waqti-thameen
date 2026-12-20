import SwiftUI
import WidgetKit
import UIKit

@main
struct WaqtiWidgets: WidgetBundle {
    var body: some Widget {
        ReadingWidget()
        SessionWidget()
    }
}

private struct ReadingEntry: TimelineEntry {
    let date: Date
    let snapshot: DailySnapshot?
}

private struct ReadingProvider: TimelineProvider {
    func placeholder(in context: Context) -> ReadingEntry {
        let today = Date()
        return ReadingEntry(date: today, snapshot: DailySnapshot(day: DailySnapshot.localDay(today), minutes: 12,
            goal: 20, streak: 4, title: "عد إلى كتابك", glass: 0))
    }

    func getSnapshot(in context: Context, completion: @escaping (ReadingEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : ReadingEntry(date: Date(), snapshot: .read()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ReadingEntry>) -> Void) {
        let now = Date()
        let next = Calendar.current.dateInterval(of: .day, for: now)?.end ?? now.addingTimeInterval(3600)
        let entry = ReadingEntry(date: now, snapshot: .read())
        completion(Timeline(entries: [entry], policy: .after(next)))
    }
}

private struct ReadingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: DailySnapshot.kind, provider: ReadingProvider()) { entry in
            ReadingWidgetBody(entry: entry)
        }
        .configurationDisplayName("وِرد القراءة")
        .description("تابع كتابك من الموضع الأخير وافتح ساعة القراءة.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular])
    }
}

private struct ReadingWidgetBody: View {
    @Environment(\.widgetFamily) private var family
    let entry: ReadingEntry
    private var value: DailySnapshot? { entry.snapshot }
    private var today: Bool { value?.day == DailySnapshot.localDay(entry.date) }
    private var minutes: Int { today ? value?.minutes ?? 0 : 0 }
    private var fraction: Double { min(1, Double(minutes) / Double(max(1, value?.goal ?? 1))) }
    private var label: String {
        guard let value else { return "تابع القراءة" }
        return DailySnapshot.digits(minutes) + " من " + DailySnapshot.digits(value.goal) + " دقيقة"
    }

    private var color: LinearGradient {
        LinearGradient(colors: [Color(red: 0.027, green: 0.1, blue: 0.18), Color(red: 0.02, green: 0.36, blue: 0.37)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    var body: some View {
        Group {
            if #available(iOSApplicationExtension 17.0, *) {
                content.containerBackground(for: .widget) { color }
            } else if family == .systemMedium || family == .systemSmall {
                content.padding(13).frame(maxWidth: .infinity, maxHeight: .infinity).background(color)
            } else { content }
        }
        .environment(\.layoutDirection, .rightToLeft)
        .environment(\.locale, Locale(identifier: "ar"))
        .widgetURL(URL(string: "waqti://read"))
    }

    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: fraction) {
                Image(systemName: "hourglass")
            } currentValueLabel: {
                if value != nil { Text(DailySnapshot.digits(minutes)) }
                else { Image(systemName: "book") }
            }.gaugeStyle(.accessoryCircular)
        case .accessoryRectangular:
            VStack(alignment: .leading) {
                Label("وقتي ثمين", systemImage: "hourglass").font(.headline)
                Text(label).font(.caption)
                if value != nil { ProgressView(value: fraction) }
            }
        case .systemMedium:
            HStack(spacing: 14) {
                glass.frame(width: 67)
                VStack(alignment: .leading, spacing: 5) {
                    info
                    HStack(spacing: 15) {
                        if let url = URL(string: "waqti://focus") {
                            Link(destination: url) { Label("الساعة", systemImage: "timer") }
                        }
                        if let url = URL(string: "waqti://council") {
                            Link(destination: url) { Label("المجلس", systemImage: "person.2") }
                        }
                    }.font(.caption.bold()).foregroundColor(.yellow)
                }
            }.foregroundColor(.white)
        default:
            VStack(alignment: .leading, spacing: 5) {
                glass.frame(height: 45)
                info
            }.foregroundColor(.white)
        }
    }

    @ViewBuilder private var glass: some View {
        if today, let bytes = value?.artwork, let image = UIImage(data: bytes) {
            Image(uiImage: image).resizable().scaledToFit()
        } else {
            Image(systemName: "hourglass").resizable().scaledToFit().foregroundColor(.yellow)
        }
    }

    @ViewBuilder private var info: some View {
        Text("وقتي ثمين").font(.subheadline.bold()).foregroundColor(Color(red: 1, green: 0.86, blue: 0.56))
        Text(label).font(.headline).lineLimit(1).minimumScaleFactor(0.68)
        if value != nil { ProgressView(value: fraction).tint(.yellow) }
        Text((value?.title ?? "").isEmpty ? "افتح كتابك" : (value?.title ?? ""))
            .font(.caption).lineLimit(1).privacySensitive()
    }
}
