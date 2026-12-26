import SwiftUI

struct LibraryDraft {
    var text = ""
    var field: SearchField = .both
    var limit = 36
}

struct LibraryView: View {
    @EnvironmentObject private var store: Store
    @Binding var draft: LibraryDraft
    @State private var matches = [Book]()
    @State private var more = false
    @State private var searching = false
    /// nothing had that name, and these are the nearest
    @State private var nearest = false
    /// what the reader looked for before, on this device alone
    @AppStorage("library.sought") private var sought = ""
    private var past: [String] { sought.split(separator: "\n").map(String.init) }

    var body: some View {
        PageScreen("المكتبة", subtitle: store.ready ? booksNamed(store.catalog.books.count) + " من المكتبة الشاملة" : "مكتبتك بين يديك", back: false) {
            RoundButton("books.vertical", "كتبي", tint: .white, fill: .white.opacity(0.14)) { store.push(.shelf) }
        } content: {
            QueryBar("كتاب أو مؤلّف أو عبارة", query: $draft.text).accessibilityIdentifier("library.search")
            if draft.text.trimmed.isEmpty { looked; directory } else { searchResults }
        }
        .task(id: "\(draft.text)|\(draft.field.rawValue)|\(draft.limit)|\(store.ready)") { await search() }
        .onChange(of: draft.text) { _ in draft.limit = 36 }
        .onChange(of: draft.field) { _ in draft.limit = 36 }
    }

    @ViewBuilder private var directory: some View {
        HStack(spacing: 10) {
            ActionButton("افتح ملفًا", "doc.badge.plus") { store.importing = true }
            ActionButton(store.quotes.isEmpty ? "مقتطفاتي" : "مقتطفاتي \(ar(store.quotes.count))", "quote.opening", tint: .secondary) { store.push(.notebook(nil)) }
        }
        if store.ready { ChooseLine() }
        if !store.books.isEmpty {
            Heading("على رفّك", more: "كتبي") { store.push(.shelf) }
            BookRail(books: Array((store.recent + store.books).unique().prefix(18)), resume: true)
        }
        if store.ready {
            Heading("المجالات")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 144), spacing: 11)], spacing: 11) {
                ForEach(store.catalog.directory.halls.indices, id: \.self) { index in
                    HallTile(index: index, group: store.catalog.directory.halls[index])
                }
            }
            Heading("رحلة القرون", more: "كل القرون") { store.push(.centuries) }
            CenturyStrip()
            Heading("مسارات قراءة")
            ForEach(store.catalog.directory.trails.indices, id: \.self) { i in TrailLine(index: i) }
        } else if store.catalogFailed {
            Retry(text: "تعذّر فتح الفهرس المحلي.") { Task { await store.loadCatalog() } }
        } else { Loading("نفتح المكتبة…") }
        RowAction(icon: "arrow.down.circle", title: "الصفحات المحفوظة", detail: "إدارة مساحة القراءة بلا اتصال") {
            store.push(.downloads)
        }
    }

    @ViewBuilder private var looked: some View {
        if !past.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(past, id: \.self) { term in Chip(term, icon: "clock.arrow.circlepath") { draft.text = term } }
                    RoundButton("xmark", "امسح ما بحثت عنه", tint: Ink.muted, fill: .clear, size: 36) { sought = "" }
                }
            }
        }
    }

    private func keep(_ text: String) {
        let term = text.trimmed.replacingOccurrences(of: "\n", with: " ").clipped(80)
        guard term.count > 1 else { return }
        sought = ([term] + past.filter { $0 != term }).prefix(6).joined(separator: "\n")
    }

    @ViewBuilder private var searchResults: some View {
        Choices(SearchField.allCases.map(\.rawValue), SearchField.allCases.firstIndex(of: draft.field) ?? 0) { i in
            draft.field = SearchField.allCases[i]
        }
        if searching { Loading("نبحث في الفهرس…") }
        else if matches.isEmpty { Hint("لا كتاب ولا مؤلّف بهذا الاسم.") }
        else if nearest { Text("لا كتاب بهذا الاسم. أقربها إليه:").font(.waqti(15)).foregroundColor(Ink.muted) }
        ForEach(matches) { b in
            BookRow(book: b) { keep(draft.text); store.push(.book(b)) }
            Divider()
        }
        if more && !searching {
            ActionButton("عناوين أخرى", "plus", tint: .secondary) { draft.limit += 48 }
        }
        // titles are not all there is: the same words inside the books, or a question about them
        RowAction(icon: "text.magnifyingglass", title: "ابحث عن «\(draft.text.trimmed.clipped(60))» داخل النصوص") {
            keep(draft.text)
            store.push(.fullText(draft.text.trimmed, []))
        }
        if draft.text.trimmed.count > 2 {
            RowAction(icon: "questionmark.bubble", title: "اسأل الكتب عن «\(draft.text.trimmed.clipped(60))»") {
                keep(draft.text)
                store.push(.ask(StudyPrompt(text: draft.text.trimmed)))
            }
        }
    }

    private func search() async {
        let term = draft.text.trimmed
        let words = term.folded.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { matches = []; searching = false; more = false; return }
        searching = true
        do { try await Task.sleep(for: .milliseconds(175)) } catch { return }
        let library = store.catalog
        let selected = draft.field
        let cap = draft.limit
        let personal = store.books
        let results = await Task.detached(priority: .userInitiated) {
            let mine = personal.filter { book in
                guard book.local || book.paper else { return false }
                let target = selected == .author ? book.author : selected == .title ? book.title : book.title + " " + book.author
                let folded = target.folded
                return words.allSatisfy { folded.contains($0) }
            }
            let titles = library.find(term, field: selected, limit: cap + 1)
            let all = Array((mine + titles).prefix(cap + 1))
            return all.isEmpty && term.count > 2 ? (library.near(term), true) : (all, false)
        }.value
        guard !Task.isCancelled else { return }
        matches = Array(results.0.prefix(cap))
        nearest = results.1
        more = results.0.count > cap
        searching = false
    }
}

private struct HallTile: View {
    @EnvironmentObject private var store: Store
    let index: Int
    let group: DirectoryGroup
    private let colors: [Color] = [Color(rgb: 0x0D626B), Color(rgb: 0x143F42), Ink.gold,
                                   Color(rgb: 0xE5DCC4), Color(rgb: 0x3F8785)]
    /// One small book on the tile's shelf. Typed step by step so the compiler never has to guess.
    private func spine(_ j: Int) -> some View {
        let color: Color = colors[(j + j * index + index) % colors.count]
        let step: Int = ((index + 7) * (j + 13) * 7) % 17
        let height: CGFloat = CGFloat(27 + step)
        let width: CGFloat = CGFloat(6 + (j + index) % 4)
        let tilt: Double = j == 0 ? -7 : 0
        return RoundedRectangle(cornerRadius: 1).fill(color)
            .frame(width: width, height: height)
            .overlay {
                VStack(spacing: 2) {
                    Color.white.opacity(0.57).frame(height: 1)
                    Color.white.opacity(0.47).frame(height: 1)
                    Spacer()
                    Color.white.opacity(0.54).frame(height: 1)
                }.padding(.vertical, 4)
            }
            .rotationEffect(.degrees(tilt), anchor: .bottom)
    }

    var body: some View {
        Button { store.push(.hall(index)) } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(group.title).font(.titleInk(18)).foregroundColor(Ink.text)
                    .lineLimit(2).minimumScaleFactor(0.8)
                Text(booksNamed(store.catalog.count(in: group.numbers))).font(.waqti(12)).foregroundColor(Ink.muted)
                Spacer(minLength: 1)
                HStack(alignment: .bottom, spacing: 2) {
                    Spacer()
                    ForEach(0..<6, id: \.self) { j in
                        spine(j)
                    }
                }
                .padding(.trailing, 13)
            }
            .padding(.top, 14).padding(.leading, 14).padding(.trailing, 5)
            .frame(maxWidth: .infinity, minHeight: 118, alignment: .leading)
            .background(Ink.card, in: RoundedRectangle(cornerRadius: 19))
            .multilineTextAlignment(.leading)
        }
        .buttonStyle(Pressed())
    }
}

struct TrailLine: View {
    @EnvironmentObject private var store: Store
    let index: Int

    var body: some View {
        if let group = store.catalog.directory.trails[safe: index] {
            Button { store.push(.trail(index)) } label: {
                HStack(spacing: 13) {
                    HStack(spacing: -18) {
                        ForEach(Array(group.numbers.prefix(3)), id: \.self) { id in
                            if let book = store.catalog.book(id) { Cover(book: book, width: 39) }
                        }
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(group.title).font(.titleInk(19)).foregroundColor(Ink.text)
                        Text(group.subtitle).font(.waqti(13)).foregroundColor(Ink.muted)
                    }.multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.forward").font(.caption).foregroundColor(Ink.muted)
                }.tile(padding: 13)
            }.buttonStyle(Pressed())
        }
    }
}

struct TrailView: View {
    @EnvironmentObject private var store: Store
    let index: Int
    var body: some View {
        if let trail = store.catalog.directory.trails[safe: index] {
            let books = trail.numbers.compactMap { store.catalog.book($0) }
            let completed = books.filter { store.done($0) }.count
            PageScreen(trail.title, subtitle: trail.subtitle) {
                VStack(alignment: .leading, spacing: 11) {
                    Text("ختمت \(ar(completed)) من \(ar(books.count))").font(.waqti(15, bold: true)).foregroundColor(Ink.teal)
                    Meter(fraction: Double(completed) / Double(max(1, books.count)))
                    if let b = books.first(where: { !store.done($0) }) {
                        ActionButton(completed > 0 ? "تابع المسار" : "ابدأ المسار", "book") { store.open(b) }
                    }
                }.tile(Ink.parchment)
                ForEach(books) { book in BookRow(book: book); Divider() }
            }
        } else { PageScreen("مسار القراءة") { Hint("هذا المسار غير متاح.") } }
    }
}

struct CenturyStrip: View {
    @EnvironmentObject private var store: Store
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 0) {
                ForEach(store.catalog.directory.centuries.indices.dropFirst(), id: \.self) { i in
                    Button {
                        store.push(.browse("القرن " + store.catalog.directory.centuries[i], [], i))
                    } label: {
                        VStack(spacing: 7) {
                            ZStack {
                                Rectangle().fill(Ink.gold.opacity(0.5)).frame(height: 1)
                                Rosette().fill(i.isMultiple(of: 2) ? Ink.mist : Ink.parchment)
                                    .frame(width: 54, height: 54).overlay(Text(ar(i)).font(.titleInk(21)).foregroundColor(Ink.teal))
                            }
                            Text(store.catalog.directory.centuries[i]).font(.waqti(13, bold: true)).foregroundColor(Ink.text)
                        }
                        .frame(minWidth: 86)
                    }.buttonStyle(Pressed())
                }
            }
        }
    }
}

struct CenturiesView: View {
    @EnvironmentObject private var store: Store
    var body: some View {
        PageScreen("رحلة القرون", subtitle: "بحسب سنة وفاة المؤلّف الهجرية") {
            CenturyStrip()
            ForEach(store.catalog.directory.centuries.indices.dropFirst(), id: \.self) { i in
                let name = "القرن " + store.catalog.directory.centuries[i]
                let list = store.catalog.books.filter { $0.century == i }
                if !list.isEmpty {
                    Heading(name, more: booksNamed(list.count)) { store.push(.browse(name, [], i)) }
                    BookRail(books: Array(list.prefix(9)), width: 75)
                }
            }
        }
    }
}
