import SwiftUI

struct TodayView: View {
    @EnvironmentObject private var store: Store
    @State private var editGoal = false
    @State private var shift = 0
    @State private var share: ShareItem?

    var body: some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: 0) {
                hero
                LazyVStack(alignment: .leading, spacing: 24) {
                    if store.catalogFailed {
                        Retry(text: "تعذّر فتح فهرس المكتبة.") { Task { await store.loadCatalog() } }
                    }
                    if let book = store.current { ContinueReading(book: book).id(book.id) }
                    CouncilLine()
                    if store.current == nil { firstSteps }
                    ReadingWeek()
                    if let gem { dailyGem(gem) }
                    dailyTasks
                    if !store.recent.isEmpty {
                        VStack(spacing: 10) {
                            Heading("على رفّك", more: "كل الكتب") { store.push(.shelf) }
                            BookRail(books: Array(store.recent.prefix(10)), width: 84, resume: true)
                        }
                    }
                    if let q = store.quotes.first {
                        VStack(alignment: .leading, spacing: 12) {
                            Heading("من مقتطفاتك", more: "دفتر القراءة") { store.push(.notebook(nil)) }
                            QuoteRow(quote: q)
                            if !store.due.isEmpty {
                                ActionButton("راجع \(ar(store.due.count)) من مقتطفاتك", "arrow.triangle.2.circlepath", tint: .secondary) {
                                    store.push(.review)
                                }
                            }
                        }
                    }
                    Initiative(compact: true).onTapGesture { store.push(.about) }
                }
                .padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 36).readingWidth()
            }
        }
        .background(Ink.canvas.ignoresSafeArea())
        .refreshable { await store.refresh(force: true) }
        .sheet(isPresented: $editGoal) { GoalForm { editGoal = false }.presentationDetents([.medium, .large]) }
        .sheet(item: $share) { ActivitySheet(item: $0) }
    }

    private var hero: some View {
        VStack(spacing: -26) {
            TodayHero { editGoal = true }
                .padding(.bottom, 44)
                .background { NightSky(horizon: 0.76, glowX: 0.25, glowY: 0.48).ignoresSafeArea(edges: .top) }
            HStack(spacing: 6) {
                Button { store.select(.ask) } label: {
                    Text("اسأل الكتب، أو ابحث عن كتاب")
                        .font(.waqti(15)).foregroundColor(Ink.muted)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).multilineTextAlignment(.leading)
                }.buttonStyle(.plain)
                VoiceButton(submitTitle: "أرسل السؤال") { text in store.push(.ask(StudyPrompt(text: text))) }
                RoundButton("arrow.up", "اسأل الكتب", tint: .white, fill: Ink.sea, size: 41) {
                    store.select(.ask)
                }
            }
            .padding(.leading, 18).padding(.trailing, 6).padding(.vertical, 5)
            .background(Ink.canvas, in: Capsule())
            .shadow(color: Color(rgb: 0x053440).opacity(0.13), radius: 12, y: 5)
            .padding(.horizontal, 20).readingWidth()
            .background(alignment: .bottom) { TopCorners(radius: 26).fill(Ink.canvas).frame(height: 28) }
        }
    }

    private var firstSteps: some View {
        VStack(alignment: .leading, spacing: 12) {
            Heading("بمَ تبدأ؟", more: "المكتبة") { store.select(.library) }
            HStack(spacing: 10) {
                ActionButton("افتح ملفًا", "doc.badge.plus") { store.importing = true }
                ActionButton("تصفّح الكتب", "books.vertical", tint: .secondary) { store.select(.library) }
            }
            if store.ready {
                ForEach(Array(store.catalog.directory.trails.indices.prefix(3)), id: \.self) { index in
                    TrailLine(index: index)
                }
            } else if !store.catalogFailed { Loading("نرتب رفوف المكتبة…") }
        }
    }

    private var gem: Gem? {
        let gems = store.catalog.gems
        guard !gems.isEmpty else { return nil }
        let day = max(0, Day.distance("1970-01-01", store.day))
        return gems[(day + shift) % gems.count]
    }

    private func dailyGem(_ gem: Gem) -> some View {
        let book = store.find(gem.book)
        return VStack(alignment: .leading, spacing: 9) {
            HStack {
                Label("فائدة اليوم", systemImage: "quote.opening").font(.titleInk(20)).foregroundColor(Ink.brass)
                Spacer()
                RoundButton("square.and.arrow.up", "شارك الفائدة", tint: Ink.brass, fill: .clear, size: 36) {
                    share = ShareItem.quote(text: gem.text, title: book?.shortTitle ?? "",
                                            detail: [book?.author, gem.place].compactMap { $0 }.joined(separator: "، "))
                }
                RoundButton("arrow.clockwise", "فائدة أخرى", tint: Ink.brass, fill: .clear, size: 36) {
                    withAnimation(.easeInOut(duration: 0.25)) { shift += 1 }
                }
            }
            Text("«\(gem.text)»").font(.manuscript(23)).foregroundColor(Ink.text)
                .lineSpacing(6).fixedSize(horizontal: false, vertical: true)
            if let book {
                Button {
                    store.open(book, at: Spot(page: gem.page), mark: gem.text)
                } label: {
                    HStack {
                        Text([book.shortTitle, gem.place].joined(separator: " • ")).font(.waqti(14, bold: true))
                            .multilineTextAlignment(.leading)
                        Spacer()
                        Image(systemName: "arrow.up.left").font(.footnote)
                    }.foregroundColor(Ink.brass).padding(.vertical, 5)
                }
            }
        }.tile(Ink.parchment)
    }

    private var dailyTasks: some View {
        VStack(alignment: .leading, spacing: 11) {
            Heading("تحدّيات اليوم", more: "رحلتي") { store.push(.journey) }
            ForEach(store.quests) { task in
                let claimed = store.claimed(task)
                HStack(spacing: 13) {
                    ZStack {
                        Circle().stroke(Ink.faint, lineWidth: 3)
                        Circle().trim(from: 0, to: task.fraction)
                            .stroke(Ink.gold, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        if claimed || task.complete { Image(systemName: "checkmark").foregroundColor(Ink.teal) }
                        else { Text(ar(task.id + 1)).font(.titleInk(18)).foregroundColor(Ink.teal) }
                    }.frame(width: 42, height: 42)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(task.title).font(.waqti(15, bold: true)).foregroundColor(Ink.text)
                        Text("\(ar(min(task.value, task.target))) من \(ar(task.target)) \(task.unit)")
                            .font(.waqti(13)).foregroundColor(Ink.muted)
                    }
                    Spacer(minLength: 0)
                    if task.complete && !claimed {
                        Chip("خذ \(ar(task.prize))", selected: true) { store.claim(task.id) }
                    } else {
                        Text(claimed ? "حُصدت" : "+\(ar(task.prize))").font(.waqti(14, bold: true)).foregroundColor(Ink.brass)
                    }
                }.tile(padding: 13)
            }
        }
    }
}

private struct TodayHero: View {
    @EnvironmentObject private var store: Store
    @Environment(\.displayScale) private var scale
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var size: CGFloat = 390
    var editGoal: () -> Void
    private var remaining: Int { max(0, store.goal - store.minutes) }
    private var headline: String {
        if remaining == 0 { return "اكتمل وِردك" }
        if store.minutes == 0 { return "وِردك " + minutesName(remaining) }
        if remaining == 1 { return "بقيت دقيقة" }
        if remaining == 2 { return "بقيت دقيقتان" }
        return (remaining <= 10 ? "بقيت " : "بقي ") + minutesName(remaining)
    }

    var body: some View {
        let stacked = typeSize.isAccessibilitySize || size < 305
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 1))
        layout {
            VStack(alignment: .leading, spacing: 8) {
                Wordmark().frame(width: 96).padding(.bottom, 10)
                Button(action: editGoal) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("وِرد اليوم").font(.waqti(14)).foregroundColor(Ink.honey)
                        Text(headline).font(.titleInk(size < 370 ? 24 : 29)).foregroundColor(.white)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(store.minutes == 0 ? "المس الساعة لتبدأ" : "قرأت \(ar(store.minutes)) من \(ar(store.goal)) دقيقة")
                            .font(.waqti(14)).foregroundColor(.white.opacity(0.84))
                    }.multilineTextAlignment(.leading)
                }.buttonStyle(Pressed()).accessibilityHint("تغيير هدف القراءة")
                if store.totals.streak > 0 {
                    Button { store.push(.journey) } label: {
                        Label(streakLabel(store.totals.streak), systemImage: "flame")
                            .font(.waqti(13, bold: true)).foregroundColor(Ink.honey)
                    }.buttonStyle(Pressed())
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 20)
            let diameter = min(300, max(144, size * 0.53))
            Button { store.focusVisible = true } label: {
                GlassDial(kind: store.glass, progress: store.dailyFraction, sand: store.dailyFraction,
                          flowing: store.minutes < store.goal, compact: true)
                    .frame(width: diameter, height: diameter)
                    .padding(.trailing, stacked ? 0 : 8)
            }
            .buttonStyle(Pressed()).accessibilityLabel("ساعة القراءة")
                .accessibilityValue("قرأت \(ar(store.minutes)) من \(ar(store.goal)) دقيقة")
        }
        .frame(minHeight: 249)
        .padding(.vertical, 8)
        .background {
            GeometryReader { box in
                Color.clear.onAppear { size = box.size.width }
                    .onChange(of: box.size.width) { size = $0 }
            }
        }
        .readingWidth(740)
        .task(id: store.glass) {
            do { try await Task.sleep(for: .milliseconds(1500)) } catch { return }
            GlassImages.shared.warm(kind: store.glass, pixels: 330 * scale, turn: true)
        }
    }
}

func minutesName(_ n: Int) -> String {
    switch n {
    case 1: return "دقيقة"
    case 2: return "دقيقتان"
    case 3...10: return "\(ar(n)) دقائق"
    default: return "\(ar(n)) دقيقة"
    }
}

func streakLabel(_ n: Int) -> String {
    switch n {
    case 0: return "ابدأ تتابعك اليوم"
    case 1: return "أول يوم في تتابعك"
    case 2: return "يومان متتابعان"
    case 3...10: return "\(ar(n)) أيام متتابعة"
    default: return "\(ar(n)) يومًا متتابعًا"
    }
}

private struct ContinueReading: View {
    @EnvironmentObject private var store: Store
    let book: Book
    @State private var excerpt = ""
    private struct Location: Equatable {
        let owner: String
        let vowels: Bool
        let spot: Spot
    }
    var body: some View {
        let vowels = store.paper.vowels
        let spot = store.readerSpot(book, vowels: vowels ? 1 : 0)
        let location = Location(owner: store.owner, vowels: vowels, spot: spot)
        let page = spot.page
        let count = store.total(book)
        VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .top, spacing: 14) {
                Button { store.push(.book(book)) } label: { Cover(book: book, width: 80) }
                    .buttonStyle(Pressed())
                VStack(alignment: .leading, spacing: 6) {
                    Text("حيث توقّفت").font(.waqti(13, bold: true)).foregroundColor(Ink.brass)
                    Text(book.shortTitle).font(.titleInk(21)).foregroundColor(Ink.text).lineLimit(2)
                    if !excerpt.isEmpty {
                        Text(excerpt).font(.manuscript(19)).foregroundColor(Ink.text).lineSpacing(3).lineLimit(3)
                    } else {
                        Text(book.byline).font(.waqti(14)).foregroundColor(Ink.muted).lineLimit(2)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Meter(fraction: store.progress(book))
                Text("ص \(ar(page + 1))" + (count > 0 ? " من \(ar(count))" : ""))
                    .font(.waqti(13)).foregroundColor(Ink.muted)
            }
            if let target = store.target(book) {
                Text(target <= page ? "أتممت هدف الخطة اليوم" : "هدفك اليوم أن تبلغ صفحة \(ar(target + 1))")
                    .font(.waqti(13, bold: true)).foregroundColor(Ink.teal)
            }
            HStack(spacing: 9) {
                ActionButton("أكمل", "book") { store.open(book) }
                    .accessibilityIdentifier("today.resume")
                ActionButton("دفتر الكتاب", "square.and.pencil", tint: .secondary) { store.push(.notebook(book)) }
            }
        }
        .tile(Ink.parchment.opacity(0.62))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(Ink.gold.opacity(0.22)))
        .task(id: store.path.isEmpty ? location : nil) {
            guard store.path.isEmpty else { return }
            if let text = store.samplePages[safe: page], store.hasSample(book) {
                excerpt = Leaf.local(text, page: page).resumeExcerpt(at: spot) ?? ""
                return
            }
            let value = await LibraryFiles.excerpt(book, at: spot, owner: location.owner, vowels: vowels)
            if !Task.isCancelled && store.owner == location.owner { excerpt = value ?? "" }
        }
    }
}

struct ReadingWeek: View {
    @EnvironmentObject private var store: Store
    var body: some View {
        VStack(spacing: 15) {
            Heading("أسبوعك", more: durationText(store.week)) { store.push(.journey) }
            HStack(spacing: 1) {
                ForEach((0..<7).reversed(), id: \.self) { index in
                    let day = Day.shift(store.day, -index)
                    let minutes = store.minutes(on: day)
                    VStack(spacing: 6) {
                        MiniGlass(fraction: min(1, Double(minutes) / Double(store.goal)), today: index == 0)
                            .frame(width: 24, height: 40)
                        Text(Day.label(day, format: "EEE")).font(.waqti(11, bold: index == 0))
                            .lineLimit(1).minimumScaleFactor(0.65).foregroundColor(index == 0 ? Ink.teal : Ink.muted)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(Day.label(day, format: "EEEE"))، \(minutesName(minutes))")
                }
            }
        }.onTapGesture { store.push(.journey) }
    }
}

private struct MiniGlass: View {
    let fraction: Double
    let today: Bool

    var body: some View {
        Canvas { ctx, size in
            let w = size.width
            let h = size.height
            let x = w * 0.5
            let ink = fraction > 0 || today ? Ink.teal : Ink.muted.opacity(0.45)
            var path = Path()
            path.move(to: CGPoint(x: 2, y: 2))
            path.addCurve(to: CGPoint(x: w - 2, y: h - 2),
                          control1: CGPoint(x: 2, y: h * 0.6), control2: CGPoint(x: w - 2, y: h * 0.4))
            path.addLine(to: CGPoint(x: 2, y: h - 2))
            path.addCurve(to: CGPoint(x: w - 2, y: 2),
                          control1: CGPoint(x: 2, y: h * 0.4), control2: CGPoint(x: w - 2, y: h * 0.6))
            path.closeSubpath()
            ctx.fill(path, with: .color(Ink.mist), style: FillStyle(eoFill: true))
            ctx.drawLayer { layer in
                layer.clip(to: path, style: FillStyle(eoFill: true))
                let y = h * 0.42 * CGFloat(1 - fraction)
                let top = CGRect(x: 0, y: h * 0.5 - y, width: w, height: y)
                if fraction > 0 && fraction < 1 { layer.fill(Path(top), with: .color(Ink.honey)) }
                let amount = h * CGFloat(fraction) * 0.40
                var pile = Path()
                pile.move(to: CGPoint(x: 0, y: h))
                pile.addLine(to: CGPoint(x: x, y: h - amount - 2))
                pile.addLine(to: CGPoint(x: w, y: h))
                pile.closeSubpath()
                layer.fill(pile, with: .color(Ink.gold))
            }
            ctx.stroke(path, with: .color(ink), lineWidth: 1.25)
            for y in [CGFloat(1.4), h - 1.4] {
                var bar = Path()
                bar.move(to: CGPoint(x: 0, y: y))
                bar.addLine(to: CGPoint(x: w, y: y))
                ctx.stroke(bar, with: .color(ink), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            }
        }
    }
}
