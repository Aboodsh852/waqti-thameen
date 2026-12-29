import SwiftUI

/// Keeping the coming pages goes on after the reader leaves the page of the book.
@MainActor final class Keeping: ObservableObject {
    struct Work { var done = 0; let total: Int }
    static let shared = Keeping()
    @Published private(set) var now: [Int: Work] = [:]
    private var jobs = [Int: Task<Void, Never>]()

    func start(_ book: Int, pages: [Int], failed: @escaping (String) -> Void) {
        guard now[book] == nil, !pages.isEmpty else { return }
        now[book] = Work(total: pages.count)
        jobs[book] = Task {
            for n in pages {
                if Task.isCancelled { return }
                do {
                    if !(await Shamela.shared.has(book, page: n)) {
                        _ = try await Shamela.shared.page(book, n)
                        try await Task.sleep(for: .milliseconds(230))
                    }
                } catch {
                    if Task.isCancelled { return }
                    if (error as? Fault)?.code != "missing" { failed(problem(error)); break }
                }
                now[book]?.done += 1
            }
            now[book] = nil
            jobs[book] = nil
        }
    }

    func stop(_ book: Int) {
        jobs[book]?.cancel()
        jobs[book] = nil
        now[book] = nil
    }
}

/// One line on the page of the book: how much of it is kept, and one touch keeps what comes next.
struct KeepLine: View {
    @EnvironmentObject private var store: Store
    @ObservedObject private var keeping = Keeping.shared
    let book: Book
    let current: Int
    let pages: Int
    @State private var kept = 0
    private var work: Keeping.Work? { keeping.now[book.shamela] }
    private var whole: Bool { kept >= pages }

    var body: some View {
        Button {
            if work != nil { keeping.stop(book.shamela) }
            else { keeping.start(book.shamela, pages: Array((current + 1)...max(current + 1, min(pages, current + 100)))) { store.show($0) } }
        } label: {
            HStack(spacing: 13) {
                Image(systemName: whole ? "checkmark.seal.fill" : "arrow.down.circle").font(.system(size: 21)).foregroundColor(whole ? Ink.gold : Ink.teal)
                VStack(alignment: .leading, spacing: work == nil ? 1 : 7) {
                    Text("القراءة بلا إنترنت").font(.waqti(14, bold: true)).foregroundColor(Ink.text)
                    if let work { Meter(fraction: Double(work.done) / Double(max(1, work.total))) }
                    else {
                        Text(whole ? "الكتاب كله محفوظ على جهازك" : kept > 0 ? "محفوظ على جهازك " + pagesNamed(kept) : "احفظ ما ستقرؤه للسفر وضعف الاتصال")
                            .font(.waqti(13)).foregroundColor(Ink.muted)
                    }
                }.multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if let work { Text("\(ar(work.done)) من \(ar(work.total))").font(.waqti(13, bold: true)).foregroundColor(Ink.teal) }
                else if !whole { Text("احفظ").font(.waqti(14, bold: true)).foregroundColor(Ink.teal) }
            }.tile(padding: 14)
        }
        .buttonStyle(Pressed()).disabled(whole && work == nil)
        .accessibilityHint(work == nil ? "يحفظ مئة صفحة قادمة" : "يوقف الحفظ")
        .task(id: work == nil) { kept = await Shamela.shared.available(book.shamela).count }
    }
}

struct DownloadsView: View {
    @EnvironmentObject private var store: Store
    @State private var storage = [StoredBook]()
    @State private var selected: Int?
    @State private var loading = true
    @State private var error = ""
    private var total: Int64 { storage.reduce(0) { $0 + $1.bytes } }

    var body: some View {
        PageScreen("القراءة بلا اتصال", subtitle: "صفحات المكتبة الشاملة المحفوظة على الجهاز") {
            if loading { Loading("نحسب المساحة…") }
            else if storage.isEmpty { Hint("افتح كتابًا واحفظ الصفحات القادمة من صفحة الكتاب.") }
            else {
                Facts([(space(total), "المساحة"), (ar(storage.count), "كتب"), (ar(storage.reduce(0) { $0 + $1.count }), "صفحات")])
                    .tile()
                ForEach(storage) { item in
                    HStack {
                        if let book = store.catalog.book(item.id) {
                            BookRow(book: book, note: "\(pagesNamed(item.count)) · \(space(item.bytes))")
                        } else { Text("كتاب \(ar(item.id))") }
                        RoundButton("trash", "حذف الصفحات", tint: Ink.error, fill: Ink.error.opacity(0.07)) { selected = item.id }
                    }
                    Divider()
                }
                ActionButton("احذف كل الصفحات المنزّلة", "trash", tint: .danger) { selected = 0 }
            }
            InlineProblem(error)
        }
        .task { await load() }
        .confirmationDialog("حذف الصفحات المنزّلة؟", isPresented: Binding(get: { selected != nil }, set: { if !$0 { selected = nil } }),
                            titleVisibility: .visible, presenting: selected) { id in
            Button("احذف", role: .destructive) {
                Task {
                    do {
                        if id == 0 { try await Shamela.shared.clear() }
                        else { try await Shamela.shared.forget(id) }
                        await load()
                    } catch { self.error = problem(error) }
                }
            }
            Button("إلغاء", role: .cancel) {}
        } message: { _ in Text("تظل ملفاتك الشخصية ودفاتر الكتب والتقدّم محفوظة.") }
    }

    private func load() async {
        storage = await Shamela.shared.storage()
        loading = false
    }

    private func space(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}

struct ShelfView: View {
    @EnvironmentObject private var store: Store
    @State private var tab = 0
    @State private var add = false
    @State private var deleting: String?
    private var books: [Book] {
        switch tab {
        case 0: return (store.recent + store.books.filter { store.progress($0) > 0 }).unique().filter { !store.done($0) }
        case 1: return store.books.filter { store.saved($0) }
        case 2: return store.books.filter { store.done($0) }
        case 3: return store.books.filter { $0.local || $0.paper }
        default: return []
        }
    }

    var body: some View {
        PageScreen("كتبي", subtitle: "\(ar(store.books.count)) على رفوفك") {
            RoundButton("doc.badge.plus", "افتح ملفًا", tint: .white, fill: .white.opacity(0.13)) { store.importing = true }
        } content: {
            Choices(["أقرؤها", "المحفوظة", "ختمتها", "ورقية ومن جهازي", "رفوفي"], tab) { tab = $0 }
            if tab == 4 {
                if store.racks.isEmpty {
                    Hint("اختر «إلى رف» من صفحة كتابك لإنشاء رفّ خاص بك.")
                }
                ForEach(store.racks) { rack in
                    Heading(rack.name, more: "احذف الرفّ") { deleting = rack.name }
                    BookRail(books: rack.books.compactMap { store.find($0) })
                }
            } else {
                if tab == 3 || books.isEmpty {
                    ActionButton("أضف كتابًا ورقيًا", "plus", tint: .secondary) { add = true }
                }
                if books.isEmpty {
                    Hint(["افتح كتابًا من المكتبة ليظهر هنا.", "استخدم علامة الحفظ على صفحة الكتاب.",
                          "أول كتاب تختمه سيظهر هنا.", "افتح ملف PDF أو TXT من جهازك."][tab])
                }
                Rows(items: books) { b in BookRow(book: b); Divider() }
            }
            ActionButton(store.quotes.isEmpty ? "مقتطفاتي" : "مقتطفاتي \(ar(store.quotes.count))", "quote.opening", tint: .secondary) { store.push(.notebook(nil)) }
            RowAction(icon: "arrow.down.circle", title: "الصفحات المحفوظة") { store.push(.downloads) }
        }
        .sheet(isPresented: $add) {
            PaperBookForm { book in add = false; store.push(.book(book)) }
                .presentationDetents([.medium, .large])
        }
        .confirmationDialog("حذف الرفّ مع إبقاء الكتب؟", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible, presenting: deleting) { name in
            Button("حذف «\(name)»", role: .destructive) { store.dropRack(name) }
            Button("إلغاء", role: .cancel) {}
        }
    }
}
