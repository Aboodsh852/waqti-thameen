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
                .background { NightSky(horizon: 0.76, glowX: 0.25, glowY: 0.48, style: store.sky).ignoresSafeArea(edges: .top) }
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
    @EnvironmentObject private var clock: FocusClock
    @EnvironmentObject private var store: Store
    @Environment(\.displayScale) private var scale
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var size: CGFloat = 390
    var editGoal: () -> Void
    private var remaining: Int { max(0, store.goal - store.minutes) }
    private var headline: String {
        if remaining == 0 { return "اكتمل وِردك" }
        if store.minutes == 0 { return minutesName(remaining) }
        if remaining == 1 { return "بقيت دقيقة" }
        if remaining == 2 { return "بقيت دقيقتان" }
        return (remaining <= 10 ? "بقيت " : "بقي ") + minutesName(remaining)
    }

    var body: some View {
        let stacked = typeSize.isAccessibilitySize || size < 305
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 1))
        let orbit = store.todayOrbit
        VStack(spacing: 9) {
            HStack {
                Wordmark().frame(width: 86)
                Spacer()
                Button { store.push(.journey) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: store.totals.streak > 0 ? "flame.fill" : "chart.line.uptrend.xyaxis")
                            .foregroundColor(Ink.honey)
                        Text(store.totals.streak > 0 ? streakLabel(store.totals.streak) : "رحلتي")
                            .lineLimit(1).minimumScaleFactor(0.72)
                        Image(systemName: "chevron.forward").font(.caption)
                    }
                    .font(.waqti(13, bold: true)).foregroundColor(.white)
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(Ink.deep.opacity(0.45), in: Capsule())
                    .overlay(Capsule().stroke(.white.opacity(0.2)))
                }.buttonStyle(Pressed()).accessibilityLabel("رحلتي، " + streakLabel(store.totals.streak))
            }.padding(.horizontal, 20)
            layout {
                VStack(alignment: .leading, spacing: 10) {
                    Button(action: editGoal) {
                        VStack(alignment: .leading, spacing: 5) {
                            Label("وِرد اليوم", systemImage: "square.and.pencil").font(.waqti(15, bold: true)).foregroundColor(Ink.honey)
                            Text(headline).font(.titleInk(size < 370 ? 24 : 29)).foregroundColor(.white)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(store.minutes == 0 ? "أضئ نجمتك الأولى" : "قرأت \(ar(store.minutes)) من \(minutesName(store.goal))")
                                .font(.waqti(13)).foregroundColor(.white.opacity(0.88))
                        }.multilineTextAlignment(.leading)
                    }.buttonStyle(Pressed()).accessibilityHint("تغيير هدف القراءة")
                    Button {
                        if !clock.hasSession { clock.configure(minutes: orbit.session, rounds: 1) }
                        store.focusVisible = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "play.fill")
                            Text(clock.hasSession ? "تابع الجلسة" : remaining == 0 ? "زد ٥ دقائق" : "جلسة \(ar(orbit.session)) د")
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .font(.waqti(14, bold: true)).foregroundColor(Ink.darkGold)
                        .padding(.horizontal, size < 365 ? 12 : 16).padding(.vertical, 8)
                        .frame(minHeight: 46).background(Capsule().fill(Ink.leaf))
                    }.buttonStyle(Pressed()).accessibilityIdentifier("today.session")
                }
                .frame(maxWidth: .infinity, alignment: stacked ? .center : .leading)
                .padding(.leading, stacked ? 0 : 20)
                let diameter = min(266, max(140, size * (size < 370 ? 0.46 : 0.51)))
                Button { store.focusVisible = true } label: {
                    GlassDial(kind: store.glass, material: store.readingSand, progress: orbit.fraction, sand: orbit.fraction,
                              flowing: store.minutes < store.goal, compact: true, daily: orbit.fraction)
                        .frame(width: diameter, height: diameter)
                        .padding(.trailing, stacked ? 0 : 8)
                }
                .buttonStyle(Pressed()).accessibilityLabel("ساعة القراءة")
                    .accessibilityValue("قرأت \(ar(store.minutes)) من \(ar(store.goal)) دقيقة")
            }
        }
        .frame(minHeight: 228)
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
    @State private var selection = 0
    var inJourney = false

    private func day(_ offset: Int) -> String { Day.shift(store.day, -offset) }
    private func label(_ i: Int, format: String) -> String {
        i == 0 ? "اليوم" : Day.label(day(i), format: format)
    }

    var body: some View {
        let values = (0..<7).map { store.minutes(on: day($0)) }
        let pages = store.pages(on: day(selection))
        let goal = store.goal
        VStack(spacing: 9) {
            Button { store.push(.journey) } label: {
                HStack {
                    Text("نجوم أسبوعك").font(.titleInk(21)).foregroundColor(.white)
                    Spacer()
                    Text(durationText(store.week)).font(.waqti(14, bold: true)).foregroundColor(Ink.honey)
                    if !inJourney { Image(systemName: "chevron.forward").foregroundColor(Ink.honey) }
                }.padding(.horizontal, 3)
            }.buttonStyle(Pressed()).disabled(inJourney)
            ZStack(alignment: .top) {
                StarLine(values: values, goal: goal, selection: selection)
                    .frame(height: 56).accessibilityHidden(true).allowsHitTesting(false)
                HStack(spacing: 0) {
                    ForEach((0..<7).reversed(), id: \.self) { i in
                        Button { selection = i } label: {
                            VStack(spacing: 1) {
                                Color.clear.frame(height: 58)
                                Text(label(i, format: "EEE")).font(.waqti(11, bold: selection == i))
                                    .lineLimit(1).minimumScaleFactor(0.65)
                                    .foregroundColor(selection == i ? Ink.honey : .white)
                            }.frame(maxWidth: .infinity).contentShape(Rectangle())
                        }.buttonStyle(Pressed())
                        .accessibilityLabel(label(i, format: "EEEE") + "، " + minutesName(values[i]))
                        .accessibilityAddTraits(selection == i ? .isSelected : [])
                    }
                }
            }
            HStack {
                Text(label(selection, format: "EEEE d") + "  ·  " + (values[selection] == 0 ? "لا قراءة مسجّلة" : minutesName(values[selection])))
                    .foregroundColor(.white)
                Spacer()
                if pages > 0 {
                    Text("\(ar(pages)) ص").foregroundColor(Ink.honey)
                } else if values[selection] >= goal {
                    Image(systemName: "checkmark.circle.fill").foregroundColor(Ink.honey)
                }
            }
            .font(.waqti(14, bold: true)).padding(.horizontal, 11).padding(.vertical, 9)
            .background(Ink.deep.opacity(0.6), in: RoundedRectangle(cornerRadius: 14))
        }
        .padding(14)
        .background(NightSky(horizon: 0.83, glowX: 0.64, style: store.sky))
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .onChange(of: store.day) { _ in selection = 0 }
    }
}

private struct StarLine: View {
    let values: [Int]
    let goal: Int
    let selection: Int
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        let rtl = direction == .rightToLeft
        return Canvas { ctx, size in
            guard values.count == 7, goal > 0 else { return }
            let cell = size.width / 7
            func point(_ i: Int) -> CGPoint {
                let q = min(1, CGFloat(values[i]) / CGFloat(goal))
                let x = (CGFloat(rtl ? i : 6 - i) + 0.5) * cell
                return CGPoint(x: x, y: size.height * (0.76 - 0.49 * q))
            }
            func dot(_ p: CGPoint, _ r: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
            }
            var line = Path()
            line.move(to: point(0))
            for i in 1...6 {
                let a = point(i - 1)
                let b = point(i)
                let mid = (a.x + b.x) / 2
                line.addCurve(to: b, control1: CGPoint(x: mid, y: a.y), control2: CGPoint(x: mid, y: b.y))
            }
            ctx.stroke(line, with: .color(Ink.honey.opacity(0.68)), lineWidth: 1.25)
            for i in 0...6 {
                let p = point(i)
                let r: CGFloat = values[i] >= goal ? 8 : 5
                ctx.fill(dot(p, r * 1.15), with: .color(Ink.deep))
                if values[i] > 0 {
                    let tint: Color = values[i] >= goal ? Ink.honey : .white
                    let g = Gradient(colors: [tint.opacity(0.68), .clear])
                    ctx.fill(dot(p, 2.5 * r), with: .radialGradient(g, center: p, startRadius: 0, endRadius: r * 2.5))
                    ctx.fill(skyStar(p, r), with: .color(tint))
                } else {
                    ctx.stroke(dot(p, r * 0.65), with: .color(.white.opacity(0.76)), lineWidth: 1)
                }
                if i == selection { ctx.stroke(dot(p, 12), with: .color(Ink.honey), lineWidth: 1) }
            }
        }.environment(\.layoutDirection, .leftToRight)
    }
}
