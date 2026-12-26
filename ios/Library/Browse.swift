import SwiftUI

struct HallView: View {
    @EnvironmentObject private var store: Store
    let index: Int
    var body: some View {
        if let hall = store.catalog.directory.halls[safe: index] {
            BrowseView(title: hall.title, categories: hall.numbers, century: nil)
        } else { PageScreen("المكتبة") { Hint("تعذّر العثور على القسم.") } }
    }
}

struct AuthorView: View {
    let name: String
    var body: some View { BrowseView(title: name, categories: [], century: nil, author: name) }
}

struct BrowseView: View {
    @EnvironmentObject private var store: Store
    let title: String
    let categories: [Int]
    let century: Int?
    var author = ""
    @State private var category = 0
    @State private var order = 0
    @State private var length = 0
    @State private var listMode = false
    @State private var text = ""
    @State private var books: [Book] = []
    @State private var available: [Int] = []
    @State private var limit = 60
    @State private var loading = true
    private let orders = ["ترتيب المكتبة", "الأقدم", "الأقصر", "الأبجدية"]

    var body: some View {
        PageScreen(title, subtitle: loading ? "" : booksNamed(books.count)) {
            HStack(spacing: 8) {
                RoundButton("dice", "كتاب عشوائي", tint: .white, fill: .white.opacity(0.14)) {
                    if let book = books.randomElement() { store.push(.book(book)) }
                }
                RoundButton(listMode ? "square.grid.2x2" : "list.bullet", listMode ? "أغلفة" : "قائمة",
                            tint: .white, fill: .white.opacity(0.14)) { listMode.toggle() }
            }
        } content: {
            QueryBar("ابحث في العناوين والمؤلفين", query: $text)
            if available.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        Chip("الكل", selected: category == 0) { category = 0 }
                        ForEach(available, id: \.self) { i in
                            Chip(store.catalog.directory.categories[safe: i] ?? "", selected: category == i) { category = i }
                        }
                    }
                }
            }
            HStack {
                Menu {
                    ForEach(orders.indices, id: \.self) { i in Button(orders[i]) { order = i } }
                } label: {
                    Label(orders[order], systemImage: "arrow.up.arrow.down")
                        .font(.waqti(14, bold: true)).foregroundColor(Ink.teal)
                }
                Spacer()
                if !text.trimmed.isEmpty && author.isEmpty && century == nil {
                    Button("داخل النصوص") { store.push(.fullText(text, category == 0 ? categories : [category])) }
                        .font(.waqti(14, bold: true))
                }
            }
            Choices(Pick.lengths, length) { length = $0 }
            if loading { Loading() }
            else if books.isEmpty { Hint(length > 0 ? "لا كتب بهذا الطول هنا. جرّب طولًا آخر." : "لا توجد كتب تطابق هذا البحث.") }
            else if listMode {
                ForEach(books.prefix(limit)) { b in BookRow(book: b, inHall: !b.extent.isEmpty); Divider() }
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 86), spacing: 15)], spacing: 20) {
                    ForEach(books.prefix(limit)) { b in
                        Button { store.push(.book(b)) } label: { Cover(book: b, width: 86) }.buttonStyle(Pressed())
                    }
                }.padding(.vertical, 4)
            }
            if !loading && books.count > limit {
                ActionButton("اعرض المزيد من الكتب", "plus", tint: .secondary) { limit += 90 }
            }
        }
        .onAppear { if century != nil && books.isEmpty { order = 1 } }
        .task(id: "\(text)|\(category)|\(order)|\(length)|\(store.ready)") { await filter() }
    }

    private func filter() async {
        loading = true
        limit = 60
        if !text.isEmpty {
            do { try await Task.sleep(for: .milliseconds(170)) } catch { return }
        }
        let catalog = store.catalog
        let wanted = category
        let sort = order
        let size = length
        let all = categories
        let era = century
        let writer = author
        let term = text.trimmed
        let result = await Task.detached(priority: .userInitiated) { () -> ([Int], [Book]) in
            let origin = catalog.books.filter { book in
                (all.isEmpty || all.contains(book.category)) && (era == nil || book.century == era)
                    && (writer.isEmpty || book.author == writer)
            }
            let choices = all.isEmpty ? Set(origin.map(\.category)).sorted() : all
            let allowed = Set(origin.map(\.id))
            let input = term.isEmpty ? origin : catalog.find(term, limit: catalog.books.count).filter { allowed.contains($0.id) }
            var list = input.filter { (wanted == 0 || wanted == $0.category) && (size == 0 || Pick.length(of: $0) == size) }
            switch sort {
            case 1:
                list.sort { ($0.death == 0 ? 9999 : $0.death) < ($1.death == 0 ? 9999 : $1.death) }
            case 2:
                func weight(_ b: Book) -> Int { b.volumes > 1 ? b.volumes * 5000 : b.length == 0 ? 4000 : b.length }
                list.sort { weight($0) < weight($1) }
            case 3:
                list = list.map { ($0, $0.shortTitle.folded.replacingOccurrences(of: #"^(كتاب )?(ال)?"#, with: "", options: .regularExpression)) }
                    .sorted { $0.1 < $1.1 }.map { $0.0 }
            default: break
            }
            return (choices, list)
        }.value
        guard !Task.isCancelled else { return }
        available = result.0
        books = result.1
        loading = false
    }
}

struct FullTextView: View {
    @EnvironmentObject private var store: Store
    @State private var query: String
    @State private var submitted: String
    @State private var results: [PassageHit] = []
    @State private var loading = false
    @State private var error = ""
    @State private var more = false
    @State private var next = 1
    @State private var turn = 0
    let categories: [Int]

    init(term: String, categories: [Int]) {
        _query = State(initialValue: term)
        _submitted = State(initialValue: term.trimmed)
        self.categories = categories
    }

    var body: some View {
        PageScreen("داخل النصوص", subtitle: categories.isEmpty ? "في المكتبة الشاملة" : "ضمن المجال المختار") {
            QueryBar("كلمة أو عبارة", query: $query) {
                results = []
                submitted = query.trimmed
                next = 1
                more = false
                turn += 1
            }
            ForEach(results.indices, id: \.self) { i in
                let hit = results[i]
                HitRow(hit: hit) {
                    store.open(hit.source(store.catalog), at: Spot(page: hit.page - 1), mark: hit.terms.first ?? submitted)
                }
            }
            if loading { Loading("نبحث في الصفحات…") }
            else if !error.isEmpty { Retry(text: error) { turn += 1 } }
            else if results.isEmpty && !submitted.isEmpty { Hint("لا توجد مواضع مطابقة. جرّب كلمات أقلّ.") }
            else if more {
                ActionButton("مواضع أخرى", "plus", tint: .secondary) { turn += 1 }
            }
        }
        .task(id: turn) {
            guard !submitted.isEmpty else { loading = false; return }
            loading = true
            error = ""
            do {
                let found = try await Shamela.shared.search(submitted, categories: categories, page: next)
                try Task.checkCancellation()
                results.append(contentsOf: found.hits)
                next += 1
                more = found.more && !found.hits.isEmpty
            } catch {
                guard !Task.isCancelled else { return }
                self.error = problem(error)
            }
            loading = false
        }
    }
}

struct HitRow: View {
    let hit: PassageHit
    var action: () -> Void

    private var styled: AttributedString {
        var text = AttributedString(hit.snippet)
        for term in hit.terms where !term.isEmpty {
            if let range = text.range(of: term) {
                text[range].backgroundColor = Ink.honey
                text[range].foregroundColor = Ink.deep
            }
        }
        return text
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text(hit.title).font(.titleInk(17)).foregroundColor(Ink.teal).lineLimit(2)
                    Spacer()
                    Image(systemName: "chevron.forward").font(.caption).foregroundColor(Ink.muted)
                }
                Text([hit.author, hit.place].filter { !$0.isEmpty }.joined(separator: "، "))
                    .font(.waqti(13)).foregroundColor(Ink.muted)
                Text(styled).font(.manuscript(20)).lineSpacing(4).foregroundColor(Ink.text).lineLimit(5)
            }.multilineTextAlignment(.leading).tile()
        }.buttonStyle(Pressed())
    }
}
