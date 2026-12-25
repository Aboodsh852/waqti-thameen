import SwiftUI

private struct Medal: Identifiable {
    let title: String
    let line: String
    let icon: String
    let count: Int
    let target: Int
    var id: String { title }
    var obtained: Bool { count >= target }
    var progress: Double { min(1, Double(count) / Double(target)) }
    init(_ title: String, _ line: String, _ icon: String, _ count: Int, _ target: Int) {
        self.title = title
        self.line = line
        self.icon = icon
        self.count = max(0, count)
        self.target = target
    }
}

private extension Store {
    var visitedHalls: [Int] {
        catalog.directory.halls.map { hall in hall.numbers.reduce(0) { $0 + max(0, data.int("cat-\($1)")) } }
    }
    var visitedAges: [Int] { (1...15).filter { data.int("cen-\($0)") > 0 } }

    var medals: [Medal] {
        let minutes = totals.minutes
        let streak = totals.longest
        let books = finished
        let saved = quotes.count
        return [
            Medal("أول حبّة", "اقرأ دقيقة واحدة", "hourglass", minutes, 1),
            Medal("ساعة كاملة", "ستون دقيقة من القراءة", "clock.fill", minutes, 60),
            Medal("عشر ساعات", "٦٠٠ دقيقة بين الكتب", "timer", minutes, 600),
            Medal("مئة ساعة", "اقرأ ستة آلاف دقيقة", "medal.fill", minutes, 6000),
            Medal("ثلاثة أيام", "تتابع ثلاثة أيام", "flame", streak, 3),
            Medal("أسبوع لا ينقطع", "تتابع سبعة أيام", "flame.fill", streak, 7),
            Medal("أربعون يومًا", "صارت القراءة عادة", "checkmark.seal.fill", streak, 40),
            Medal("سنة قارئة", "تتابع ٣٦٥ يومًا", "trophy.fill", streak, 365),
            Medal("أول ختمة", "اختم كتابًا كاملًا", "checkmark.circle", books, 1),
            Medal("رفّ صغير", "اختم خمسة كتب", "books.vertical", books, 5),
            Medal("خزانة كتب", "اختم عشرين كتابًا", "books.vertical.fill", books, 20),
            Medal("مئة صفحة", "اقرأ مئة صفحة", "book", totals.pages, 100),
            Medal("ألف صفحة", "اقرأ ألف صفحة", "book.fill", totals.pages, 1000),
            Medal("جلسة عميقة", "جلسة من ٤٥ دقيقة", "moon.stars.fill", data.int("longest") / 60, 45),
            Medal("وِرد مكتمل", "أتمّ وِردك عشر مرات", "seal.fill", data.int("goals"), 10),
            Medal("صائد الفوائد", "احفظ عشرة مقتطفات", "quote.opening", saved, 10),
            Medal("جامع الدرر", "احفظ خمسين مقتطفًا", "diamond.fill", saved, 50),
            Medal("زائر الأجنحة", "اقرأ من كل الأجنحة", "building.columns", visitedHalls.filter { $0 > 0 }.count, 8),
            Medal("رحّالة القرون", "اقرأ لمؤلفين من خمسة قرون", "globe", visitedAges.count, 5),
            Medal("ذاكرة راسخة", "راجع عشرين مقتطفًا", "rectangle.stack.fill", data.int("reviews"), 20),
            Medal("صاحب همّة", "أتمّ ثلاثين مهمة", "bolt.fill", data.int("quests"), 30)
        ].sorted { $0.progress > $1.progress }
    }
}

struct JourneyView: View {
    @EnvironmentObject private var store: Store
    @State private var share: ShareItem?
    private var totals: ReadingTotals { store.totals }

    var body: some View {
        let medals = store.medals
        PageScreen("رحلتي", subtitle: "أثر كل دقيقة بين الكتب") {
            RoundButton("square.and.arrow.up", "شارك رحلتك", tint: .white, fill: .white.opacity(0.14)) {
                let total = Harvest(book: nil, seconds: totals.minutes * 60, pages: totals.pages,
                                    words: store.data.int("words"), earned: totals.minutes, goalHit: false)
                share = .harvest(total, streak: totals.streak, kind: store.glass)
            }
        } content: {
            Facts([(durationText(totals.minutes), "قرأت"), (ar(totals.streak), unit(totals.streak, "أيام متتابعة", "يومًا متتابعًا", "يوم متتابع")),
                   (ar(totals.pages), unit(totals.pages, "صفحات", "صفحة")), (ar(store.finished), unit(store.finished, "ختمات", "ختمة"))]).tile(Ink.parchment)
            GlassCabinet()
            SkyCollection()
            ReadingWeek(inJourney: true)
            details
            ReadingCalendar()
            fields
            Heading("الأوسمة   \(ar(medals.filter(\.obtained).count)) من \(ar(medals.count))")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 102, maximum: 164), spacing: 10)], spacing: 10) {
                ForEach(medals) { medal in MedalTile(medal: medal) }
            }
        }.sheet(item: $share) { ActivitySheet(item: $0) }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 12) {
            stat("flame", "أطول تتابع", "\(ar(totals.longest)) يوم")
            stat("timer", "أطول جلسة", durationText(store.data.int("longest") / 60))
            stat("calendar", "أيام قرأت فيها", ar(totals.days))
            stat("clock.badge.checkmark", "أفضل يوم", minutesName(totals.best))
            if store.speed > 0 { stat("bolt", "سرعتك التقريبية", "\(ar(store.speed)) كلمة في الدقيقة") }
            Text(totals.graceUsed ? "حُفظ تتابعك بيوم السماح الأسبوعي." : "فاتك يوم؟ لك يوم سماح كل أسبوع، فلا ينقطع التتابع.")
                .font(.waqti(14)).foregroundColor(Ink.muted)
        }.tile()
    }

    private func stat(_ icon: String, _ label: String, _ value: String) -> some View {
        HStack {
            Image(systemName: icon).frame(width: 26)
            Text(label).font(.waqti(15)).foregroundColor(Ink.text)
            Spacer()
            Text(value).font(.waqti(16, bold: true)).multilineTextAlignment(.trailing)
        }.foregroundColor(Ink.teal).accessibilityElement(children: .combine)
    }

    @ViewBuilder private var fields: some View {
        let times = store.visitedHalls
        let sorted = times.indices.filter { times[$0] > 0 }.sorted { times[$0] > times[$1] }
        if let best = sorted.first {
            Heading("أين ذهب وقتك؟")
            ForEach(sorted, id: \.self) { i in
                Button { store.push(.hall(i)) } label: {
                    VStack(spacing: 8) {
                        HStack {
                            Text(store.catalog.directory.halls[i].title).font(.waqti(16, bold: true))
                            Spacer()
                            Text(durationText(times[i])).font(.waqti(14))
                        }.foregroundColor(Ink.text)
                        Meter(fraction: Double(times[i]) / Double(times[best]), color: Ink.teal)
                    }
                }.buttonStyle(Pressed())
            }
        }
        let ages = store.visitedAges
        if !ages.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Heading("القرون التي زرتها", more: "استكشف") { store.push(.centuries) }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 42), spacing: 5)], spacing: 5) {
                    ForEach(1...15, id: \.self) { century in
                        let on = ages.contains(century)
                        Button { store.push(.browse("القرن " + ar(century), [], century)) } label: {
                            Text(ar(century)).font(.waqti(15, bold: on)).frame(maxWidth: .infinity, minHeight: 44)
                                .foregroundColor(on ? Ink.darkGold : Ink.muted)
                                .background(on ? Ink.gold : Ink.faint, in: RoundedRectangle(cornerRadius: 10))
                        }.accessibilityLabel("القرن \(ar(century))، \(minutesName(store.data.int("cen-\(century)")))")
                    }
                }
            }.tile()
        }
    }
}

private struct MedalTile: View {
    let medal: Medal
    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                if medal.obtained { Circle().fill(Ink.leaf) }
                else { Circle().fill(Ink.faint) }
                Image(systemName: medal.icon).font(.system(size: 20))
                    .foregroundColor(medal.obtained ? Ink.darkGold : Ink.muted)
            }.frame(width: 46, height: 46)
            Text(medal.title).font(.waqti(15, bold: true)).foregroundColor(Ink.text)
            Text(medal.line).font(.waqti(13)).foregroundColor(Ink.muted)
            Spacer(minLength: 0)
            if !medal.obtained {
                Meter(fraction: medal.progress, color: Ink.teal, height: 4)
                Text("\(ar(medal.count)) من \(ar(medal.target))").font(.waqti(12)).foregroundColor(Ink.teal)
            }
        }.padding(.vertical, 14).padding(.horizontal, 8)
            .multilineTextAlignment(.center).frame(maxWidth: .infinity, minHeight: 162, maxHeight: .infinity)
            .background(medal.obtained ? Ink.parchment : Ink.card, in: RoundedRectangle(cornerRadius: 19))
            .accessibilityElement(children: .combine).accessibilityValue(medal.obtained ? "حصلت عليه" : "")
    }
}

private struct GlassCabinet: View {
    @EnvironmentObject private var store: Store
    @State private var studio = false
    var body: some View {
        Heading("خزانة الساعات  ·  \(ar(store.grains)) حبّة")
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(GlassFinish.displayed) { glass in
                    let unlocked = glass.threshold <= store.grains
                    let selected = glass.id == store.glass
                    Button {
                        if unlocked {
                            store.set("glass", glass.id)
                            Sensory.shared.tap()
                            store.show("وُضعت «\(glass.name)» في صفحتك الرئيسية")
                        } else { store.show("بقي \(ar(glass.threshold - store.grains)) حبّة لفتحها") }
                    } label: {
                        VStack(spacing: 6) {
                            Hourglass(kind: glass.id, material: store.readingSand, fraction: 0.45).frame(width: 76, height: 123)
                                .accessibilityHidden(true).opacity(unlocked ? 1 : 0.48)
                            Text(glass.name).font(.waqti(14, bold: true)).foregroundColor(.white)
                            HStack(spacing: 5) {
                                if !unlocked { Image(systemName: "lock.fill") }
                                if selected { Image(systemName: "checkmark.circle.fill") }
                                Text(unlocked ? (selected ? "في صفحتك" : "اخترها") : ar(glass.threshold))
                            }.font(.waqti(13)).foregroundColor(Ink.honey)
                        }.padding(.vertical, 14).frame(width: 116)
                            .background(NightSky()).clipShape(RoundedRectangle(cornerRadius: 21))
                            .overlay(RoundedRectangle(cornerRadius: 21).stroke(Ink.leaf, lineWidth: selected ? 3 : 0))
                    }.buttonStyle(Pressed())
                }
            }.padding(3)
        }
        NextGlass()
        ActionButton("الساعات والرمل", "hourglass") { studio = true }
            .sheet(isPresented: $studio) { ClockStudio { studio = false } }
    }
}

struct NextGlass: View {
    @EnvironmentObject private var store: Store
    var dark = false

    var body: some View {
        let total = store.totals.minutes
        let grains = store.grains
        let sky = ReadingSky.all.first { $0.minutes > total }
        let sand = SandMaterial.all.first { $0.minutes > total }
        let glass = GlassFinish.displayed.first { $0.threshold > grains }
        let room = glass.map { $0.threshold - grains } ?? Int.max
        if let sand, sand.minutes - total <= room && sand.minutes < (sky?.minutes ?? Int.max) {
            let previous = SandMaterial.all[sand.id - 1].minutes
            label("بقي \(minutesName(sand.minutes - total)) لفتح «\(sand.name)»",
                  fraction: Double(total - previous) / Double(sand.minutes - previous))
        } else if let sky, sky.minutes - total <= room {
            let previous = ReadingSky.all[sky.id - 1].minutes
            label("بقي \(minutesName(sky.minutes - total)) لفتح «\(sky.name)»",
                  fraction: Double(total - previous) / Double(sky.minutes - previous))
        } else if let glass {
            let previous = GlassFinish.displayed.last { $0.threshold < glass.threshold }?.threshold ?? 0
            label("بقي \(ar(glass.threshold - grains)) حبّة لفتح «\(glass.name)»",
                  fraction: Double(grains - previous) / Double(glass.threshold - previous))
        }
    }

    private func label(_ text: String, fraction: Double) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(text).font(.waqti(14)).foregroundColor(dark ? .white : Ink.muted)
            Meter(fraction: fraction, color: dark ? Color(rgb: 0x88E5CF) : Ink.teal)
        }
    }
}
