import SwiftUI
import UniformTypeIdentifiers

struct AdminPlanView: View {
    @EnvironmentObject private var store: Store
    @State private var plan: PlanDraft
    @State private var method: Int
    @State private var volume: Book?
    @State private var pages: Int?
    @State private var searching = false
    @State private var importing = false
    @State private var file: BookDraft?
    @State private var uploaded = ""
    @State private var reading = false
    @State private var publishing = false
    @State private var confirm = false
    @State private var error = ""
    @State private var lookupError = false
    @State private var lookup = 0
    @State private var visible = true

    init(initialBook: Book?) {
        _volume = State(initialValue: initialBook)
        _method = State(initialValue: initialBook == nil ? 0 : 1)
        _plan = State(initialValue: PlanDraft(title: initialBook?.shortTitle.clipped(145) ?? "",
                                               author: initialBook?.author.clipped(110) ?? ""))
    }

    private var today: String { CouncilCalendar.today() }
    private var earliest: Date { Day.date(today) ?? Date() }
    private var latest: Date { Day.date(Day.shift(today, 730)) ?? earliest }
    private var limit: Int? { method == 2 ? file?.pages : method == 1 ? pages : nil }
    private var complete: Bool {
        guard !reading, !publishing, store.admin else { return false }
        if method == 2 && file == nil { return false }
        if method == 1 && (volume == nil || pages == nil) { return false }
        do { try plan.validate(today: today, pageCount: limit); return true }
        catch { return false }
    }

    var body: some View {
        PageScreen("مجلس جديد", subtitle: "اختر الكتاب ثم وزّع صفحاته") {
            if !store.admin {
                InlineProblem(Fault("admin").localizedDescription)
            } else {
                Group {
                    source
                    fields
                    preview
                }.disabled(reading || publishing)
                InlineProblem(error)
                if reading { Loading("نتحقق من الملف…") }
                if publishing { Loading(uploaded.isEmpty && method == 2 ? "نرفع الكتاب…" : "نعقد المجلس…") }
                ActionButton("اعقد المجلس", "calendar.badge.plus", tint: .gilded) {
                    confirm = true
                }.disabled(!complete)
            }
        }
        .sheet(isPresented: $searching) {
            LibraryPicker { book in
                volume = book
                plan.title = book.shortTitle.clipped(145)
                plan.author = book.author.clipped(110)
                plan.last = ""
                pages = nil
                searching = false
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.pdf, .plainText, .utf8PlainText]) { result in
            if let url = try? result.get() { read(url) }
        }
        .confirmationDialog("ستظهر الخطة لكل القرّاء. ابتداءً من يوم البداية لا يمكن إلغاؤها.",
                            isPresented: $confirm, titleVisibility: .visible) {
            Button("اعقد المجلس") { publish() }
            Button("إلغاء", role: .cancel) {}
        } message: {
            Text("\(plan.title)  ·  \(ar(plan.parts)) وِردًا بدءًا من \(Day.label(Day.key(plan.start)))")
        }
        .task(id: "\(method)|\(volume?.id ?? "")|\(lookup)") { await countPages() }
        .onAppear { visible = true }
        .onDisappear {
            visible = false
            if !publishing { file?.discard() }
        }
    }

    @ViewBuilder private var source: some View {
        Heading("من أين الكتاب؟")
        Choices(["ورقي", "الشاملة", "ملف"], method) { next in
            guard next != method else { return }
            method = next
            plan.first = "١"
            plan.last = ""
            error = ""
            if method == 1, let volume {
                plan.title = volume.shortTitle.clipped(145)
                plan.author = volume.author.clipped(110)
            } else if method == 2, let file {
                plan.title = file.title
                plan.author = ""
                plan.last = ar(file.pages)
            } else {
                plan.title = ""
                plan.author = ""
            }
        }
        if method == 0 {
            Hint("يقرأ الأعضاء من نسخهم الورقية ويسجّلون الإتمام في المجلس.")
        } else if method == 1 {
            if let volume {
                HStack(spacing: 15) {
                    Cover(book: volume, width: 66)
                    Text(volume.shortTitle).font(.titleInk(20)).foregroundColor(Ink.text)
                }
                if lookupError {
                    Retry(text: "تعذّر التحقّق من صفحات الكتاب.") { lookup += 1 }
                } else if pages == nil { Loading("نقرأ عدد الصفحات…") }
            }
            ActionButton(volume == nil ? "اختر كتابًا" : "غيّر الكتاب", "books.vertical", tint: .secondary) { searching = true }
        } else {
            ActionButton(file?.title ?? "اختر ملف PDF أو نصًّا", "doc", tint: .secondary) { importing = true }
            Hint("يُتاح الملف لأعضاء المجلس عند النشر. ارفع ما تملك حق نشره فقط. الحد ٤٠ ميغابايت لملف PDF وثلاثة ملايين بايت للنص.")
        }
    }

    private var fields: some View {
        VStack(alignment: .leading, spacing: 13) {
            TextField("عنوان الكتاب", text: $plan.title, axis: .vertical).lineLimit(1...3).field()
                .onChange(of: plan.title) { if $0.utf16.count > 145 { plan.title = $0.clipped(145) } }
            TextField("المؤلف", text: $plan.author).field()
                .onChange(of: plan.author) { if $0.utf16.count > 110 { plan.author = $0.clipped(110) } }
            if let limit { Text("عدد صفحات الكتاب  ·  \(ar(limit))").font(.waqti(14)).foregroundColor(Ink.muted) }
            HStack {
                VStack(alignment: .leading) {
                    Text("من صفحة")
                    TextField("١", text: $plan.first).keyboardType(.numberPad).field()
                }
                VStack(alignment: .leading) {
                    Text("إلى صفحة")
                    TextField("الأخيرة", text: $plan.last).keyboardType(.numberPad).field()
                }
            }.font(.waqti(15, bold: true)).foregroundColor(Ink.text)
            DatePicker("البداية", selection: $plan.start, in: earliest...latest, displayedComponents: .date)
                .environment(\.calendar, Day.calendar).font(.waqti(16, bold: true)).foregroundColor(Ink.text)
            NumberSetting(title: "أيام القراءة", value: plan.parts, bounds: 1...60) { plan.parts = $0 }
            Choices(["٣ أيام", "أسبوع", "أسبوعان", "٣٠ يومًا"], [3, 7, 14, 30].firstIndex(of: plan.parts) ?? -1) {
                plan.parts = [3, 7, 14, 30][$0]
            }
            InputArea(label: "كلمة افتتاح المجلس، اختياري", value: $plan.prompt, maxLength: 300)
        }
    }

    @ViewBuilder private var preview: some View {
        let days = plan.schedule
        if let end = days.last, end.last <= (limit ?? 100_000) {
            VStack(alignment: .leading, spacing: 10) {
                Text("موعد الختم  ·  \(Day.label(end.day, format: "EEEE d MMMM yyyy"))")
                    .font(.waqti(16, bold: true)).foregroundColor(Ink.brass)
                DisclosureGroup("راجع توزيع الصفحات") {
                    ForEach(days) { day in
                        HStack {
                            Text(Day.label(day.day))
                            Spacer()
                            Text(day.rangeText)
                        }.font(.waqti(14)).foregroundColor(Ink.text).padding(.vertical, 4)
                    }
                }.font(.waqti(15, bold: true))
            }.tile(Ink.parchment)
        } else if !plan.last.trimmed.isEmpty {
            InlineProblem("تحقّق من نطاق الصفحات. ينبغي أن يحتوي كل وِرد على صفحة واحدة على الأقل.")
        }
    }

    private func read(_ url: URL) {
        reading = true
        error = ""
        Task {
            defer { reading = false }
            do {
                let next = try await LibraryFiles.draft(url, forCouncil: true)
                guard visible, store.admin else { next.discard(); return }
                file?.discard()
                file = next
                uploaded = ""
                plan.title = next.title
                plan.last = ar(next.pages)
            } catch { self.error = (error as? Fault)?.localizedDescription ?? Fault("file").localizedDescription }
        }
    }

    private func countPages() async {
        guard method == 1, let volume, store.admin else { return }
        lookupError = false
        do {
            let card = try await Shamela.shared.card(volume.shamela)
            if !Task.isCancelled, card.pages > 0 {
                pages = card.pages
                if plan.last.isEmpty { plan.last = ar(card.pages) }
            }
        } catch { if !Task.isCancelled { lookupError = true } }
    }

    private func publish() {
        guard complete else { return }
        publishing = true
        error = ""
        Task {
            defer { publishing = false; if !visible { file?.discard() } }
            do {
                try plan.validate(today: today, pageCount: limit)
                var source = ""
                if method == 2, let file {
                    if uploaded.isEmpty { uploaded = try await store.uploadCouncilFile(file) }
                    source = uploaded
                } else if method == 1, let volume { source = volume.id }
                let result = try await store.management("/plan", plan.payload(source: source))
                guard result.str("id").fileKey else { throw Fault("network") }
                if visible {
                    store.pop()
                    store.push(.manageCouncil(result.str("id")))
                }
                store.show("نُشرت خطة المجلس")
                await store.loadCouncil()
            } catch { self.error = problem(error) }
        }
    }
}

private struct LibraryPicker: View {
    @EnvironmentObject private var store: Store
    let pick: (Book) -> Void
    @State private var term = ""
    @State private var matches: [Book] = []
    var body: some View {
        Panel("اختر من الشاملة") {
            QueryBar("اسم الكتاب أو المؤلف", query: $term)
            if term.trimmed.count < 2 { Hint("اكتب حرفين على الأقل للبحث في الفهرس المحلي.") }
            ForEach(matches) { b in BookRow(book: b, action: { pick(b) }) }
        }.task(id: term) {
            matches = []
            guard term.trimmed.count > 1 else { return }
            do { try await Task.sleep(for: .milliseconds(170)) } catch { return }
            let catalog = store.catalog
            let word = term
            let list = await Task.detached(priority: .userInitiated) { catalog.find(word, limit: 30) }.value
            if !Task.isCancelled { matches = list }
        }
    }
}
