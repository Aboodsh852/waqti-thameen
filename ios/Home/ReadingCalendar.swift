import SwiftUI

struct ReadingCalendar: View {
    @EnvironmentObject private var store: Store
    @State private var selection: String?
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate

    private var day: String { selection ?? store.day }
    private var sunday: String {
        let weekday = Day.calendar.component(.weekday, from: Day.date(store.day) ?? Date())
        return Day.shift(store.day, 1 - weekday)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Heading("آخر ٢٦ أسبوعًا", more: "اليوم") { selection = nil }
            ScrollViewReader { scroll in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 3) {
                        ForEach(0..<26, id: \.self) { index in
                            let start = Day.shift(sunday, -7 * index)
                            VStack(spacing: 3) {
                                ForEach(0..<7, id: \.self) { offset in
                                    box(Day.shift(start, offset))
                                }
                            }.id(index)
                        }
                    }.padding(2)
                }.onChange(of: selection) { value in
                    if value == nil { scroll.scrollTo(0) }
                }
            }
            HStack(spacing: 7) {
                RoundedRectangle(cornerRadius: 3).fill(Ink.teal).frame(width: 12, height: 12)
                Text("قرأت")
                RoundedRectangle(cornerRadius: 3).fill(Ink.gold).frame(width: 12, height: 12)
                Text("أتممت وِردك")
            }.font(.waqti(14)).foregroundColor(Ink.muted)
            Text(label(day)).font(.waqti(16, bold: true)).foregroundColor(Ink.text)
                .accessibilityAddTraits(.updatesFrequently)
        }
    }

    private func box(_ date: String) -> some View {
        let minutes = store.minutes(on: date)
        let future = date > store.day
        let complete = minutes >= store.goal
        let opacity = 0.33 + 0.6 * Double(minutes) / Double(store.goal)
        let fill = complete ? Ink.gold : (minutes > 0 ? Ink.teal.opacity(opacity) : Ink.faint)
        return Button { selection = date } label: {
            RoundedRectangle(cornerRadius: 6).fill(future ? .clear : fill)
                .frame(width: 23, height: 23)
                .overlay {
                    if complete && differentiate { Image(systemName: "checkmark").font(.caption).foregroundColor(Ink.darkGold) }
                    if day == date { RoundedRectangle(cornerRadius: 6).stroke(Ink.text, lineWidth: 2) }
                }.frame(width: 26, height: 26).contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(future).accessibilityHidden(future)
            .accessibilityLabel(label(date) + (complete ? "، اكتمل الورد" : ""))
    }

    private func label(_ date: String) -> String {
        let m = store.minutes(on: date)
        let p = store.pages(on: date)
        let value = m == 0 && p == 0 ? "لا قراءة مسجّلة" : [m > 0 ? minutesName(m) : "", p > 0 ? "\(ar(p)) صفحة" : ""]
            .filter { !$0.isEmpty }.joined(separator: "، ")
        return Day.label(date, format: "EEEE d MMMM") + "  ·  " + value
    }
}
