import SwiftUI

struct HarvestView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.accessibilityReduceMotion) private var reduce
    let harvest: Harvest
    let close: () -> Void
    @State private var share: ShareItem?
    @State private var start = Date()
    @State private var finished = false
    private var skyWon: ReadingSky? { ReadingSky.newSky(total: store.totals.minutes, earned: harvest.earned) }
    private var glassWon: [GlassFinish] {
        GlassFinish.displayed.filter { $0.threshold > 0 && $0.threshold <= store.grains &&
            $0.threshold > store.grains - harvest.earned }
    }
    private var sandWon: [SandMaterial] {
        SandMaterial.earned(total: store.totals.minutes, minutes: harvest.earned)
    }

    var body: some View {
        GeometryReader { area in
            let size = max(156, min(340, area.size.height * 0.38, area.size.width * 0.78))
            ScrollView {
                VStack(spacing: 14) {
                    TimelineView(.animation(minimumInterval: 1.0 / 30, paused: finished || reduce)) { timeline in
                        let t = reduce || finished ? 1 : (timeline.date.timeIntervalSince(start) / 1.45).bounded(0...1)
                        let p = t * t * (3 - 2 * t)
                        VStack(spacing: 10) {
                            GlassDial(kind: store.glass, material: store.readingSand, progress: store.dailyFraction * p,
                                      sand: store.dailyFraction * p, flowing: t < 1, daily: store.dailyFraction * p, flare: p)
                                .frame(width: size, height: size)
                            Text(harvest.goalHit ? "اكتمل وِردك اليوم" : "جلسة مباركة")
                                .font(.titleInk(32)).foregroundColor(.white)
                            if let book = harvest.book {
                                Text(book.shortTitle).font(.waqti(17, bold: true)).foregroundColor(Ink.honey)
                            }
                            Facts(facts(p), tint: .white).padding(.vertical, 10)
                        }
                    }
                    if let sky = skyWon {
                        RewardAction(title: "فتحت سماء «\(sky.name)»", applied: store.sky == sky.id) {
                            store.set("readingSky", sky.id)
                        }
                    }
                    ForEach(glassWon) { item in
                        RewardAction(title: "فتحت «\(item.name)»", applied: store.glass == item.id) {
                            store.set("glass", item.id)
                        }
                    }
                    ForEach(sandWon) { material in
                        RewardAction(title: "فتحت «\(material.name)»", applied: store.readingSand == material.id) {
                            store.set("readingSand", material.id)
                        }
                    }
                    if store.grains < 5000 || store.totals.minutes < 120 {
                        NextGlass(dark: true).tile(Ink.deep.opacity(0.5))
                    }
                    ActionButton("تمّ", "checkmark", tint: .gilded, action: close)
                        .accessibilityIdentifier("harvest.done")
                    HStack {
                        if let book = harvest.book {
                            ActionButton("دوّن فائدة", "square.and.pencil", tint: .glass) { close(); store.push(.notebook(book)) }
                        }
                        ActionButton("شارك الحصاد", "square.and.arrow.up", tint: .glass) {
                            share = .harvest(harvest, streak: store.totals.streak, kind: store.glass)
                        }
                    }
                }
                .multilineTextAlignment(.center).padding(.horizontal, 24).padding(.vertical, 18)
                .readingWidth(510).frame(minHeight: area.size.height)
            }
        }
        .background(NightSky(horizon: 0.67, style: skyWon?.id ?? store.sky, words: CGRect(x: 0, y: 0.44, width: 1, height: 0.56), moon: CGPoint(x: 0.13, y: 0.11), lowSun: false).ignoresSafeArea())
        .accessibilityAction(.escape) { close() }
        .sheet(item: $share) { ActivitySheet(item: $0) }
        .task {
            do { try await Task.sleep(for: .seconds(1.5)) } catch { return }
            finished = true
        }
    }

    private func facts(_ progress: Double) -> [(String, String)] {
        let minutes = (harvest.seconds + 30) / 60
        func value(_ n: Int) -> String { ar(Int((Double(n) * progress).rounded())) }
        var values = [(value(minutes), unit(minutes, "دقائق", "دقيقة"))]
        if harvest.pages > 0 { values.append((value(harvest.pages), unit(harvest.pages, "صفحات", "صفحة"))) }
        if harvest.words > 0 { values.append((value(harvest.words), unit(harvest.words, "كلمات", "كلمة"))) }
        values.append(("+" + value(harvest.earned), unit(harvest.earned, "حبّات", "حبّة")))
        return values
    }
}

private struct RewardAction: View {
    let title: String
    let applied: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: applied ? "checkmark.circle.fill" : "sparkles").foregroundColor(Ink.honey)
                Text(title).font(.titleInk(18)).foregroundColor(.white)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(applied ? "مُفعّلة" : "استخدمها").font(.waqti(14, bold: true)).foregroundColor(Ink.honey)
            }
            .tile(Ink.deep.opacity(0.65), radius: 22, padding: 14)
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(Ink.honey.opacity(0.42)))
        }.buttonStyle(Pressed()).disabled(applied)
    }
}

struct FinishedView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.accessibilityReduceMotion) private var reduce
    let book: Book
    @State private var appeared = false
    @State private var share: ShareItem?

    var body: some View {
        GeometryReader { area in
            ScrollView {
                VStack(spacing: 15) {
                    Cover(book: book, width: min(185, area.size.width * 0.5))
                        .rotationEffect(.degrees(appeared || reduce ? 0 : -7))
                        .scaleEffect(appeared || reduce ? 1 : 0.6)
                        .padding(.bottom, 12)
                    Text("مبارك الختم").font(.titleInk(35)).foregroundColor(.white)
                    Text(book.title).font(.manuscript(22, bold: true)).foregroundColor(Ink.honey)
                    let minutes = max(0, store.data.int("bs-" + book.id) / 60)
                    if minutes > 0 {
                        Text("قضيت معه \(durationText(minutes))").font(.waqti()).foregroundColor(.white)
                    }
                    Text("الكتب التي ختمتها  ·  \(ar(store.finished))").font(.waqti(15)).foregroundColor(.white.opacity(0.84))
                    ActionButton("اكتب ما بقي معك", "square.and.pencil", tint: .gilded) {
                        store.pop()
                        store.push(.notebook(book))
                    }
                    ActionButton("شارك الختم", "square.and.arrow.up", tint: .glass) {
                        share = .quote(text: "ختمت كتاب\n\(book.title)", title: book.author, detail: "وقتي ثمين")
                    }
                    Button("رجوع") { store.pop() }.font(.waqti(17, bold: true)).foregroundColor(.white).frame(minHeight: 44)
                }
                .multilineTextAlignment(.center).padding(26).readingWidth(480).frame(minHeight: area.size.height)
            }
        }.background(NightSky(words: CGRect(x: 0, y: 0.44, width: 1, height: 0.56), moon: CGPoint(x: 0.13, y: 0.11), lowSun: false).ignoresSafeArea())
            .onAppear { withAnimation(reduce ? nil : .spring(response: 0.7, dampingFraction: 0.7)) { appeared = true } }
            .accessibilityAction(.escape) { store.pop() }
            .sheet(item: $share) { ActivitySheet(item: $0) }
    }
}
