import SwiftUI

private enum BookPane: String, Identifiable {
    case plan, reach, rack
    var id: String { rawValue }
}

struct BookView: View {
    @EnvironmentObject private var store: Store
    let book: Book
    @State private var card: BookCard?
    @State private var retry = 0
    @State private var tab = 0
    @State private var error = ""
    @State private var pane: BookPane?
    @State private var reconnect = false
    @State private var similar = [Book]()
    @State private var sameAuthor = [Book]()
    private var count: Int { card?.pages ?? store.total(book) }
    /// The printed length stands in until the card of the book comes.
    private var shownCount: Int { count > 0 ? count : book.shamela > 0 ? book.length : 0 }
    private var missing: Bool { book.local && !store.hasSample(book) && !LibraryFiles.exists(owner: store.owner, book: book) }

    var body: some View {
        PageScreen("عن الكتاب") {
            RoundButton(store.saved(book) ? "bookmark.fill" : "bookmark", store.saved(book) ? "أزل الحفظ" : "احفظ الكتاب",
                        tint: store.saved(book) ? Ink.honey : .white, fill: .white.opacity(0.14)) { store.save(book) }
        } content: {
            introduction
            tools
            if book.shamela > 0 { shamela }
            if !similar.isEmpty {
                Heading("شروحه وطبعاته وما يقاربه")
                BookRail(books: similar)
            }
            if !sameAuthor.isEmpty {
                Heading("للمؤلّف نفسه", more: "كلها") { store.push(.author(book.author)) }
                BookRail(books: sameAuthor)
            }
            if store.admin && book.shamela > 0 {
                ActionButton("اجعله كتاب المجلس", "calendar.badge.plus", tint: .secondary) { store.push(.adminPlan(book)) }
            }
        }
        .task(id: retry) { await load() }
        .task(id: store.ready) { await recommendations() }
        .sheet(item: $pane) { item in
            switch item {
            case .plan: PlanForm(book: book, total: count) { pane = nil }
            case .reach: PaperProgressForm(book: book) { pane = nil }
            case .rack: RackForm(book: book) { pane = nil }
            }
        }
        .modifier(ReconnectFile(book: book, choosing: $reconnect) { store.open(book) })
    }

    @ViewBuilder private var introduction: some View {
        HStack(alignment: .center, spacing: 18) {
            Cover(book: book, width: 114)
            VStack(alignment: .leading, spacing: 11) {
                Text(book.title).font(.titleInk(23)).foregroundColor(Ink.text)
                    .fixedSize(horizontal: false, vertical: true)
                if !book.author.isEmpty {
                    Button { store.push(.author(book.author)) } label: {
                        Text(book.byline).font(.waqti(15, bold: true)).foregroundColor(Ink.teal)
                            .multilineTextAlignment(.leading)
                    }.disabled(book.shamela == 0)
                }
                if !book.topic.isEmpty { Text(book.topic).font(.waqti(14)).foregroundColor(Ink.muted) }
            }
            Spacer(minLength: 0)
        }.padding(.top, 4)
        if missing {
            Hint("يتزامن موضع القراءة وملاحظاتك. اختر نسختك من الملف على هذا الجهاز لمتابعة القراءة.")
        }
        HStack(spacing: 9) {
            if book.readable {
                ActionButton(missing ? "اربط الملف" : store.progress(book) > 0 ? "أكمل" : "اقرأ", missing ? "doc" : "book") {
                    if missing { reconnect = true } else { store.open(book) }
                }
            } else if book.paper {
                ActionButton("اقرأه مع الساعة", "hourglass") { store.clock.choose(book); store.focusVisible = true }
            }
            if book.shamela > 0 {
                ActionButton("اسأله", "questionmark.bubble", tint: .secondary) { store.push(.askBook(book)) }
            }
        }
        if shownCount > 0 {
            let pace = store.pace(book) > 0 ? store.pace(book) : 75
            let read = store.data.int("bs-" + book.id) / 60
            Facts([(ar(shownCount), unit(shownCount, "صفحات", "صفحة")), (durationText(max(1, shownCount * pace / 60)), "زمن تقديري"),
                   read > 0 ? (durationText(read), "قرأت فيه") : (ar(max(1, book.volumes)), "الأجزاء")])
        }
        if store.progress(book) > 0 {
            Meter(fraction: store.progress(book))
            Text(store.done(book) ? "ختمت هذا الكتاب" : "وصلت إلى الصفحة \(ar(store.position(book) + 1)) من \(ar(store.total(book)))")
                .font(.waqti(14)).foregroundColor(Ink.muted)
        }
        if store.plan(book) == nil, count > 0, !store.done(book), !book.paper {
            let left = max(1, count - store.position(book))
            let days = Pick.days(Pick.minutes(pages: left, pace: store.pace(book)), goal: store.goal)
            Button { pane = .plan } label: {
                HStack(spacing: 9) {
                    Image(systemName: "hourglass")
                    Text("بوِردك " + (store.progress(book) > 0 ? "تختم ما بقي في " : "تختمه في ") + Pick.daysText(days))
                        .font(.waqti(15, bold: true)).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.forward").font(.caption)
                }.foregroundColor(Ink.brass).tile(Ink.parchment, radius: 24, padding: 13)
            }.buttonStyle(Pressed())
        }
        if let plan = store.plan(book), let goal = store.target(book) {
            RowAction(icon: "calendar", title: "هدف اليوم حتى ص \(ar(goal + 1))",
                      detail: "موعد الختم " + Day.label(plan.finish, format: "d MMMM yyyy")) { pane = .plan }
        }
    }

    private var tools: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 71), spacing: 7)], spacing: 8) {
            if book.paper { shortcut("صفحتي", "flag") { pane = .reach } }
            if count > 0 { shortcut("خطة ختم", "calendar") { pane = .plan } }
            shortcut("الدفتر", "square.and.pencil") { store.push(.notebook(book)) }
            shortcut("إلى رفّ", "books.vertical") { pane = .rack }
            shortcut(store.done(book) ? "لم أختمه" : "ختمته", "checkmark.seal") {
                let mark = !store.done(book)
                store.finish(book, on: mark)
                if mark { store.push(.finished(book)) }
            }
        }
    }

    private func shortcut(_ text: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 7) {
                Image(systemName: icon).font(.system(size: 18))
                Text(text).font(.waqti(12, bold: true)).lineLimit(2).minimumScaleFactor(0.78)
            }.foregroundColor(Ink.teal).frame(maxWidth: .infinity, minHeight: 70)
                .background(Ink.card, in: RoundedRectangle(cornerRadius: 17))
        }.buttonStyle(Pressed())
    }

    @ViewBuilder private var shamela: some View {
        if let card { KeepLine(book: book, current: store.position(book), pages: card.pages) }
        Choices(["الفهرس", "عن الكتاب", "آراء القرّاء"], tab) { tab = $0 }
        if tab == 2 {
            PostsFeed(book: book)
        } else if let card {
            if tab == 0 {
                ContentsView(book: book, card: card, current: store.position(book)) { page in
                    store.open(book, at: Spot(page: page))
                }
            } else {
                Text(card.about.or("لا يوجد وصف مفصّل لهذا الكتاب.")).font(.manuscript(20)).lineSpacing(6)
                    .foregroundColor(Ink.text).textSelection(.enabled)
                if let url = URL(string: Web.shamela + "book/\(book.shamela)") {
                    Link(destination: url) { Label("الأصل في المكتبة الشاملة", systemImage: "link") }
                }
            }
        } else if !error.isEmpty { Retry(text: error) { retry += 1 } }
        else { Loading("نفتح بطاقة الكتاب…") }
    }

    private func load() async {
        guard book.shamela > 0 else { return }
        do { card = try await Shamela.shared.card(book.shamela, refresh: retry > 0); error = "" }
        catch { self.error = problem(error); return }
        // the first pages come while the reader looks at the cover
        let at = store.position(book) + 1
        for n in at...max(at, min(count, at + 2)) {
            if Task.isCancelled { return }
            do { _ = try await Shamela.shared.page(book.shamela, n) } catch { return }
        }
    }

    private func recommendations() async {
        guard book.shamela > 0, store.ready else { return }
        let catalog = store.catalog
        let source = book
        let result = await Task.detached(priority: .utility) { () -> ([Book], [Book]) in
            let raw = source.shortTitle.components(separatedBy: " ط ").first?.components(separatedBy: " ت ").first ?? ""
            let term = raw.folded.replacingOccurrences(of: "^كتاب ", with: "", options: .regularExpression)
            let near = term.count < 5 ? [] : catalog.find(term, limit: 14).filter { $0.id != source.id }
            let author = catalog.books.filter { !source.author.isEmpty && $0.author == source.author && $0.id != source.id }
            return (near, Array(author.prefix(15)))
        }.value
        if !Task.isCancelled { similar = result.0; sameAuthor = result.1 }
    }
}

struct ContentsView: View {
    let book: Book
    let card: BookCard
    let current: Int
    let open: (Int) -> Void
    @State private var subchapters = [Int: [Chapter]]()
    @State private var expanded = Set<Int>()
    @State private var pending = Set<Int>()
    @State private var cap = 60
    @State private var error = ""
    @State private var filter = ""

    private var rows: [Chapter] {
        var result: [Chapter] = []
        var traversed = Set<Int>()
        func visit(_ list: [Chapter]) {
            for chapter in list {
                result.append(chapter)
                if expanded.contains(chapter.branch), traversed.insert(chapter.branch).inserted,
                   let children = subchapters[chapter.branch] { visit(children) }
            }
        }
        visit(card.chapters)
        let query = filter.folded
        return query.isEmpty ? result : result.filter { $0.title.folded.contains(query) }
    }

    var body: some View {
        let chapters = rows
        let highlight = chapters.lastIndex { $0.page <= current + 1 }
        if card.volumes.count > 1 {
            Menu {
                ForEach(card.volumes.indices, id: \.self) { i in
                    let volume = card.volumes[i]
                    Button("الجزء \(ar(volume.title))") { open(volume.page - 1) }
                }
            } label: { Label("انتقل إلى جزء", systemImage: "books.vertical").font(.waqti(15, bold: true)) }
        }
        if card.chapters.isEmpty { Hint("لا يوجد فهرس لهذا الكتاب. يمكنك الانتقال برقم الصفحة.") }
        else {
            if card.chapters.count > 8 { QueryBar("ابحث في العناوين المفتوحة", query: $filter) }
            InlineProblem(error)
            ForEach(chapters.indices.prefix(cap), id: \.self) { i in
                let c = chapters[i]
                HStack(spacing: 6) {
                    Button { open(c.page - 1) } label: {
                        HStack {
                            Text(c.title).font(.waqti(15, bold: i == highlight))
                                .foregroundColor(c.depth == 0 ? Ink.text : Ink.muted).lineLimit(4).multilineTextAlignment(.leading)
                            Spacer(minLength: 5)
                            Text(ar(c.page)).font(.waqti(13)).foregroundColor(Ink.teal)
                        }.frame(minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    if pending.contains(c.branch) { ProgressView() }
                    else if c.branch > 0 {
                        RoundButton(expanded.contains(c.branch) ? "chevron.up" : "chevron.down", "العناوين الفرعية",
                                    fill: .clear, size: 32) { toggle(c) }
                    }
                }
                .padding(.leading, CGFloat(min(c.depth, 4)) * 12 + 9).padding(.trailing, 8)
                .background(i == highlight ? Ink.mist : Color.clear, in: RoundedRectangle(cornerRadius: 14))
            }
            if chapters.count > cap { ActionButton("بقية الفهرس", "plus", tint: .secondary) { cap += 150 } }
        }
    }

    private func toggle(_ chapter: Chapter) {
        let id = chapter.branch
        if expanded.contains(id) { expanded.remove(id); return }
        if subchapters[id] != nil { expanded.insert(id); return }
        pending.insert(id)
        error = ""
        Task {
            defer { pending.remove(id) }
            do {
                subchapters[id] = try await Shamela.shared.children(book.shamela, chapter: chapter)
                expanded.insert(id)
            } catch { self.error = problem(error) }
        }
    }
}
