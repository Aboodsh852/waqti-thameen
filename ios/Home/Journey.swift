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
    @State private var tab = 0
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
            Segments(["قراءتي", "الأوسمة", "خزانتي"], tab) { tab = $0 }
            switch tab {
            case 1: MedalBoard(medals: medals)
            case 2:
                GlassCabinet()
                SkyCollection()
            default:
                ReadingWeek(inJourney: true)
                details
                ReadingCalendar()
                fields
            }
        }.sheet(item: $share) { ActivitySheet(item: $0) }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 12) {
            stat("flame", "أطول تتابع", daysNamed(totals.longest))
            stat("timer", "أطول جلسة", durationText(store.data.int("longest") / 60))
            stat("calendar", "أيام قرأت فيها", daysNamed(totals.days))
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

/// The nearest medal first, then those the reader has, then those that wait.
private struct MedalBoard: View {
    @EnvironmentObject private var store: Store
    let medals: [Medal]
    private let columns = [GridItem(.adaptive(minimum: 102, maximum: 164), spacing: 10)]

    var body: some View {
        let got = medals.filter(\.obtained)
        let waiting = medals.filter { !$0.obtained }
        if let near = waiting.first {
            HStack(spacing: 15) {
                Image(systemName: near.icon).font(.system(size: 25)).foregroundColor(Ink.honey).frame(width: 58, height: 58)
                    .background(.white.opacity(0.12), in: Circle()).overlay(Circle().stroke(Ink.leaf, lineWidth: 1.4))
                VStack(alignment: .leading, spacing: 4) {
                    Text("أقرب وسام إليك").font(.waqti(13, bold: true)).foregroundColor(Ink.honey)
                    Text(near.title).font(.titleInk(21)).foregroundColor(.white)
                    Text(near.line).font(.waqti(14)).foregroundColor(.white.opacity(0.88))
                    Meter(fraction: near.progress, color: Ink.gold).padding(.top, 5)
                    Text("\(ar(near.count)) من \(ar(near.target))").font(.waqti(13)).foregroundColor(.white.opacity(0.88))
                }
            }
            .padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .background(NightSky(horizon: 0.84, glowX: 0.3, style: store.sky, words: NightSky.allWords, moon: nil))
            .clipShape(RoundedRectangle(cornerRadius: 24)).accessibilityElement(children: .combine)
        }
        if !got.isEmpty {
            Heading("نلتها  ·  \(ar(got.count)) من \(ar(medals.count))")
            LazyVGrid(columns: columns, spacing: 10) { ForEach(got) { medal in MedalTile(medal: medal) } }
        }
        if waiting.count > 1 {
            Heading("تنتظرك")
            LazyVGrid(columns: columns, spacing: 10) { ForEach(waiting.dropFirst()) { medal in MedalTile(medal: medal) } }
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
    @State private var studio: Sample?
    private struct Sample: Identifiable { let first: Int?; var id: Int { first ?? -1 } }

    var body: some View {
        let feats = store.feats
        Heading("خزانة الساعات  ·  \(ar(store.grains)) حبّة")
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(GlassFinish.displayed) { glass in
                    let prize = Prize.of("g\(glass.id)")
                    let unlocked = store.owns(prize.key)
                    let selected = glass.id == store.glass
                    Button {
                        if unlocked {
                            store.set("glass", glass.id)
                            Sensory.shared.tap()
                            store.show("وُضعت «\(glass.name)» في صفحتك الرئيسية")
                        } else { studio = Sample(first: glass.id) }
                    } label: {
                        VStack(spacing: 6) {
                            Hourglass(kind: glass.id, material: store.readingSand, fraction: 0.45).frame(width: 76, height: 123)
                                .accessibilityHidden(true).opacity(unlocked ? 1 : 0.48)
                            Text(glass.name).font(.waqti(14, bold: true)).foregroundColor(.white)
                            HStack(spacing: 5) {
                                if !unlocked { Image(systemName: "lock.fill") }
                                if selected { Image(systemName: "checkmark.circle.fill") }
                                Text(unlocked ? (selected ? "في صفحتك" : "اخترها") : ar(Int(prize.fraction(feats) * 100)) + "٪")
                            }.font(.waqti(13)).foregroundColor(Ink.honey)
                        }.padding(.vertical, 14).frame(width: 116)
                            .background(NightSky()).clipShape(RoundedRectangle(cornerRadius: 21))
                            .overlay(RoundedRectangle(cornerRadius: 21).stroke(Ink.leaf, lineWidth: selected ? 3 : 0))
                    }.buttonStyle(Pressed()).accessibilityIdentifier("cabinet.\(glass.id)")
                }
            }.padding(3)
        }
        if let next = store.nearestPrize(feats) {
            Text("أقرب ما يُفتح لك").font(.waqti(15)).foregroundColor(Ink.muted)
            Road(prize: next, feats: feats)
        }
        Text("كلما علت الساعة طال طريقها. وما فتحته يبقى لك.").font(.waqti(14)).foregroundColor(Ink.muted)
        ActionButton("الساعات والرمل", "hourglass") { studio = Sample(first: nil) }
            .sheet(item: $studio) { sample in ClockStudio(first: sample.first) { studio = nil } }
    }
}

struct NextGlass: View {
    @EnvironmentObject private var store: Store
    var dark = false

    var body: some View {
        if let next = store.nextPrize {
            VStack(alignment: .leading, spacing: 9) {
                Text(next.text).font(.waqti(14)).foregroundColor(dark ? .white : Ink.muted)
                Meter(fraction: next.fraction, color: dark ? Color(rgb: 0x88E5CF) : Ink.teal)
            }
        }
    }
}
