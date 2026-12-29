import SwiftUI

struct NavigationPanel: View {
    @EnvironmentObject private var store: Store
    @ObservedObject var reader: ReaderModel
    @State private var number = ""
    @State private var volume = ""
    @State private var printed = false
    @State private var error = ""
    @State private var searching = false
    @State private var tab = 0
    private var marked: [Int] { store.markers(reader.book) }
    private var quotes: [ReadingQuote] {
        store.quotes.filter { $0.book == reader.book.id }.sorted { ($0.page, $0.paragraph) < ($1.page, $1.paragraph) }
    }

    var body: some View {
        Panel("مواضع الكتاب") {
            if reader.book.shamela > 0 {
                Choices(["صفحة الكتاب", "الترقيم المطبوع"], printed ? 1 : 0) { printed = $0 == 1; error = "" }
            }
            HStack {
                if printed {
                    TextField("الجزء", text: $volume).field().frame(maxWidth: 113)
                }
                TextField(printed ? "الصفحة" : "من ١ إلى \(ar(reader.count))", text: $number)
                    .keyboardType(.numberPad).field()
                RoundButton("arrow.forward", "انتقل", tint: .white, fill: Ink.sea) { navigate() }
                    .disabled(searching || (number.number ?? 0) <= 0)
            }
            if searching { Loading("نطابق الترقيم…") }
            InlineProblem(error)
            if !marked.isEmpty {
                Heading("فواصلك")
                Choices(marked.map { "ص \(ar($0 + 1))" }, marked.firstIndex(of: reader.page) ?? -1) { i in
                    reader.seek(Spot(page: marked[i]), store: store)
                }
            }
            ActionButton(marked.contains(reader.page) ? "أزل فاصل هذه الصفحة" : "احفظ موضع هذه الصفحة",
                         "bookmark", tint: .secondary) { store.toggleMark(reader.book, page: reader.page) }
            if !quotes.isEmpty && reader.card != nil {
                Choices(["الفهرس", "مقتطفاتي \(ar(quotes.count))"], tab) { tab = $0 }
            }
            if tab == 0, let card = reader.card {
                ContentsView(book: reader.book, card: card, current: reader.page) { page in
                    reader.seek(Spot(page: page), store: store)
                }
            } else if !quotes.isEmpty {
                Rows(items: quotes) { quote in
                    Button { reader.seek(quote.spot, store: store, mark: quote.text) } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(quote.text.upTo(120)).font(.manuscript(20)).lineLimit(7).foregroundColor(Ink.text)
                            Text(quote.place).font(.waqti(13)).foregroundColor(Ink.brass)
                        }.tile(Ink.swatch(quote.color).opacity(0.13)).multilineTextAlignment(.leading)
                    }.buttonStyle(Pressed())
                }
            }
        }.onAppear { volume = reader.leaf?.part.or("1") ?? "1" }
    }

    private func navigate() {
        guard let page = number.number, page > 0 else { return }
        error = ""
        if printed {
            searching = true
            Task {
                defer { searching = false }
                do {
                    let p = try await Shamela.shared.printed(reader.book.shamela, part: volume, page: page)
                    guard p <= reader.count else { throw Fault("missing") }
                    if reader.visible && reader.panel?.id == "navigate" { reader.seek(Spot(page: p - 1), store: store) }
                } catch { self.error = problem(error) }
            }
        } else if page <= reader.count { reader.seek(Spot(page: page - 1), store: store) }
        else { error = "اختر صفحة بين ١ و\(ar(reader.count))." }
    }
}

struct SessionPanel: View {
    @EnvironmentObject private var store: Store
    @ObservedObject var reader: ReaderModel
    var body: some View {
        let orbit = ReadingOrbit(target: store.goal, saved: store.minutes, seconds: reader.elapsed % 60)
        Panel("جلستك الآن") {
            VStack(spacing: 9) {
                GlassDial(kind: store.glass, material: store.readingSand, progress: orbit.fraction, sand: orbit.fraction,
                          flowing: false, daily: orbit.fraction)
                    .frame(width: 178, height: 178).accessibilityHidden(true)
                Text(clockText(reader.elapsed)).font(.titleInk(35)).foregroundColor(.white)
                    .environment(\.layoutDirection, .leftToRight)
                Text(reader.book.shortTitle).font(.waqti(15, bold: true)).foregroundColor(.white)
                    .multilineTextAlignment(.center).lineLimit(2)
                OrbitStrip(orbit: orbit, before: false, selected: false) {}
                NextGlass(dark: true)
            }
            .padding(15).frame(maxWidth: .infinity)
            .background(NightSky(horizon: 0.72, style: store.sky, words: CGRect(x: 0, y: 0.5, width: 1, height: 0.5), moon: CGPoint(x: 0.13, y: 0.17), lowSun: false))
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            Facts([(ar(store.sitting?.seen.count ?? 0), "صفحات"), (ar(store.sitting?.words ?? 0), "كلمة"),
                   (ar(store.minutes), "دقيقة اليوم")]).tile()
            if let target = store.target(reader.book) {
                Hint("هدف خطتك اليوم بلوغ الصفحة \(ar(target + 1)) من \(ar(reader.count)).", icon: "calendar")
            }
            Hint("يتوقّف العدّ عند فتح القوائم أو مغادرة الكتاب وبعد ثلاث دقائق من السكون.")
            ActionButton("تابع القراءة", "book") { reader.panel = nil; reader.chrome = false }
        }
    }
}

struct EndPanel: View {
    @EnvironmentObject private var store: Store
    @ObservedObject var reader: ReaderModel
    var body: some View {
        Panel("آخر الكتاب") {
            Text("بلغت آخر صفحات «\(reader.book.shortTitle)».").font(.titleInk(22))
            if !store.done(reader.book) {
                ActionButton("ختمتُ الكتاب", "checkmark.seal") {
                    store.finish(reader.book, on: true)
                    reader.panel = nil
                    reader.save(store)
                    store.push(.finished(reader.book))
                }
            }
            ActionButton("عُد إلى أول الكتاب", "arrow.uturn.backward", tint: .secondary) {
                reader.seek(Spot(page: 0), store: store)
            }
            ActionButton("أغلق الكتاب", "book.closed", tint: .secondary) {
                reader.panel = nil
                store.pop()
            }
        }
    }
}

struct NarratorPanel: View {
    let id: Int
    @State private var lines = [(String, String)]()
    @State private var error = ""
    @State private var loading = true
    @State private var turn = 0

    var body: some View {
        Panel("ترجمة الراوي") {
            if loading { Loading() }
            else if !error.isEmpty { Retry(text: error) { turn += 1 } }
            else if lines.isEmpty { Hint("لم نجد ترجمة لهذا الراوي.") }
            ForEach(lines.indices, id: \.self) { i in
                let item = lines[i]
                VStack(alignment: .leading, spacing: 4) {
                    if !item.0.isEmpty { Text(item.0).font(.waqti(14, bold: true)).foregroundColor(Ink.teal) }
                    Text(item.1).font(.manuscript(21)).lineSpacing(6).textSelection(.enabled)
                }
                Divider()
            }
        }
        .task(id: turn) {
            loading = true
            error = ""
            do { lines = try await Shamela.shared.narrator(id) }
            catch { self.error = problem(error) }
            loading = false
        }
    }
}
