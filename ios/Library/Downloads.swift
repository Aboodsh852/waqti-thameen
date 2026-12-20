import SwiftUI

struct KeepPages: View {
    let book: Book
    let current: Int
    let pages: Int
    @State private var kept = Set<Int>()
    @State private var job: Task<Void, Never>?
    @State private var progress = 0
    @State private var target = 0
    @State private var deleting = false
    @State private var error = ""
    private var upcoming: [Int] {
        guard current >= 0, current < pages else { return [] }
        return ((current + 1)...min(pages, current + 100)).filter { !kept.contains($0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Heading("القراءة بلا اتصال")
            Text("تُحفظ الصفحات عند فتحها. لديك الآن \(ar(kept.count)) صفحة من هذا الكتاب على الجهاز.")
                .font(.waqti(14)).foregroundColor(Ink.muted)
            if job != nil {
                Meter(fraction: Double(progress) / Double(max(1, target)))
                ActionButton("أوقف التنزيل · \(ar(progress)) من \(ar(target))", "pause", tint: .secondary) {
                    job?.cancel()
                }
            } else {
                HStack {
                    ActionButton(upcoming.isEmpty ? "الصفحات القادمة محفوظة" : "احفظ \(ar(upcoming.count)) صفحة قادمة",
                                 upcoming.isEmpty ? "checkmark" : "arrow.down.circle", tint: .secondary) {
                        start()
                    }.disabled(upcoming.isEmpty)
                    if !kept.isEmpty {
                        RoundButton("trash", "حذف الصفحات المحفوظة", tint: Ink.error, fill: Ink.error.opacity(0.07)) {
                            deleting = true
                        }
                    }
                }
            }
            InlineProblem(error)
        }
        .task(id: current) { kept = Set(await Shamela.shared.available(book.shamela)) }
        .onDisappear { job?.cancel() }
        .confirmationDialog("حذف الصفحات المنزّلة لهذا الكتاب؟", isPresented: $deleting, titleVisibility: .visible) {
            Button("احذف الصفحات", role: .destructive) {
                Task {
                    do { try await Shamela.shared.forget(book.shamela); kept = [] }
                    catch { self.error = problem(error) }
                }
            }
            Button("إلغاء", role: .cancel) {}
        } message: { Text("تبقى الفواصل والخواطر وموضع القراءة في مكتبتك.") }
    }

    private func start() {
        let work = upcoming
        target = work.count
        progress = 0
        error = ""
        job = Task {
            defer { job = nil }
            for n in work {
                do {
                    try Task.checkCancellation()
                    if !(await Shamela.shared.has(book.shamela, page: n)) {
                        _ = try await Shamela.shared.page(book.shamela, n)
                        try await Task.sleep(for: .milliseconds(230))
                    }
                    kept.insert(n)
                    progress += 1
                } catch {
                    if (error as? Fault)?.code == "missing" { continue }
                    self.error = problem(error)
                    break
                }
            }
            kept = Set(await Shamela.shared.available(book.shamela))
        }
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
                            BookRow(book: book, note: "\(ar(item.count)) صفحة · \(space(item.bytes))")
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
                ForEach(books) { b in BookRow(book: b); Divider() }
            }
            ActionButton("مقتطفاتي \(ar(store.quotes.count))", "quote.opening", tint: .secondary) { store.push(.notebook(nil)) }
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
