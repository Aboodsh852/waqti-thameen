import SwiftUI

struct ManageCouncilView: View {
    @EnvironmentObject private var store: Store
    let id: String
    @State private var council: Council?
    @State private var stats: [Int: JSON] = [:]
    @State private var questions: [Int: WardQuestion] = [:]
    @State private var flags: [JSON] = []
    @State private var loading = false
    @State private var error = ""
    @State private var edit: CouncilDay?
    @State private var failed = Set<Int>()
    @State private var batch: [CouncilDay] = []
    @State private var current: CouncilDay?
    @State private var job: Task<Void, Never>?
    @State private var composeAfterDismiss = false
    @State private var confirmCompose = false
    @State private var confirmCancel = false

    private var busy: Bool { current != nil || loading }
    private var missing: [CouncilDay] { council?.days.filter { questions[$0.id] == nil } ?? [] }
    private var canCompose: Bool { council?.book(store.catalog) != nil }
    private var consent: String {
        var text = "سيُصاغ سؤال لكل وِرد محدّد ويحفظ في المجلس. راجع الأسئلة قبل أن يجيب القرّاء."
        if let b = council?.book(store.catalog), b.pdf {
            if !LibraryFiles.exists(owner: store.owner, book: b) {
                text += " لتنزيل الكتاب سينضم حسابك إلى هذا المجلس."
            }
            text += " ستُرسل صور أول صفحة ووسط الورد وآخر صفحة لمزوّد الصياغة."
        }
        return text
    }

    var body: some View {
        PageScreen("مكتب المجلس", subtitle: council?.title ?? "") {
            RoundButton("arrow.clockwise", "تحديث", tint: .white, fill: .white.opacity(0.15)) {
                Task { await load() }
            }.disabled(busy)
        } content: {
            if !store.admin {
                InlineProblem(Fault("admin").localizedDescription)
            } else {
                if !error.isEmpty { Retry(text: error) { Task { await load() } } }
                if let council {
                    overview(council)
                    Heading("أسئلة الأوراد")
                    ForEach(council.days) { day in wardRow(day) }
                    reports
                    if let first = council.days.first, first.day > council.today {
                        ActionButton("ألغِ هذا المجلس", "trash", tint: .danger) { confirmCancel = true }.disabled(busy)
                    }
                } else if error.isEmpty { Loading("نفتح المكتب…") }
            }
        }
        .task { await load() }
        .refreshable { await load() }
        .onDisappear { job?.cancel(); job = nil }
        .sheet(item: $edit, onDismiss: {
            if composeAfterDismiss { composeAfterDismiss = false; confirmCompose = true }
        }) { day in
            QuestionEditor(id: id, day: day, old: questions[day.id], locked: locked(day),
                           composer: canCompose ? { requestAnother(day) } : nil) { row in
                questions[day.id] = WardQuestion(row)
                failed.remove(day.id)
                edit = nil
                store.show("حُفظ السؤال")
            }
        }
        .confirmationDialog("تجهيز \(ar(batch.count)) من الأسئلة؟", isPresented: $confirmCompose, titleVisibility: .visible) {
            Button("ابدأ الصياغة") { prepare() }
            Button("إلغاء", role: .cancel) {}
        } message: { Text(consent) }
        .confirmationDialog("سيُحذف المجلس وعضوياته وملف الكتاب من الخادم.", isPresented: $confirmCancel,
                            titleVisibility: .visible) {
            Button("ألغِ المجلس", role: .destructive) { cancelCouncil() }
            Button("تراجع", role: .cancel) {}
        }
    }

    @ViewBuilder private func overview(_ c: Council) -> some View {
        let count = stats.values.reduce(0) { $0 + $1.int("done") }
        Facts([(ar(c.members), "أعضاء"), (ar(count), "أوراد مكتملة"), (ar(questions.count), "أسئلة")]).tile(Ink.mist)
        if let current {
            VStack(alignment: .leading, spacing: 10) {
                Text("نصوغ سؤال \(current.name)").font(.titleInk(20)).foregroundColor(Ink.text)
                Meter(fraction: Double(questions.count) / Double(max(1, c.days.count)))
                Hint("يُحفظ كل سؤال فور جهوزيته. أبقِ الشاشة مفتوحة حتى تنتهي الصياغة.")
                ActionButton("أوقف الصياغة", "stop.fill", tint: .secondary) { job?.cancel() }
            }.tile(Ink.parchment)
        } else if canCompose && !missing.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("بقي \(ar(missing.count)) من الأوراد بلا سؤال").font(.titleInk(20)).foregroundColor(Ink.text)
                Text("يمكنك صياغتها من صفحات الكتاب أو فتح كل وِرد وكتابة سؤاله بنفسك.")
                    .font(.waqti(15)).foregroundColor(Ink.muted)
                ActionButton("جهّز الأسئلة الناقصة", "sparkles", tint: .gilded) {
                    batch = missing
                    confirmCompose = true
                }.disabled(loading)
            }.tile(Ink.parchment)
        }
    }

    private func wardRow(_ day: CouncilDay) -> some View {
        let summary = stats[day.id] ?? [:]
        let prompt = questions[day.id]?.text
        return Button { edit = day } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(day.name).font(.waqti(16, bold: true)).foregroundColor(Ink.teal)
                    Spacer()
                    Text(Day.label(day.day) + "  ·  " + day.rangeText).font(.waqti(13)).foregroundColor(Ink.muted)
                    Image(systemName: locked(day) ? "lock.fill" : "pencil").foregroundColor(Ink.brass)
                }
                Text(prompt ?? (failed.contains(day.id) ? "تعذّرت الصياغة، افتح الورد لكتابة السؤال" : "اكتب سؤال الورد"))
                    .font(.waqti(16)).foregroundColor(prompt != nil ? Ink.text : Ink.brass).lineLimit(3)
                if !summary.isEmpty {
                    Text("أتمّه \(ar(summary.int("done")))  ·  أجاب \(ar(summary.int("answered")))  ·  أصاب \(ar(summary.int("correct")))")
                        .font(.waqti(13, bold: true)).foregroundColor(Ink.teal)
                }
            }.multilineTextAlignment(.leading).tile()
        }.buttonStyle(Pressed()).disabled(busy)
    }

    @ViewBuilder private var reports: some View {
        if !flags.isEmpty {
            Heading("بلاغات الفوائد")
            ForEach(flags.indices, id: \.self) { index in
                let item = flags[index]
                ReportedRow(item: item) { action in
                    _ = try await store.management("/majlis/moderate", ["id": id, "benefit": item.str("id"), "action": action])
                    await load()
                }.id(item.str("id")).disabled(busy)
            }
        }
    }

    private func locked(_ day: CouncilDay) -> Bool { (stats[day.id]?.int("answered") ?? 0) > 0 }

    private func requestAnother(_ day: CouncilDay) {
        batch = [day]
        composeAfterDismiss = true
        edit = nil
    }

    private func load() async {
        guard store.admin, !busy else { return }
        loading = true
        error = ""
        defer { loading = false }
        do {
            let row = try await store.management("/majlis?id=" + id.urlValue)
            guard let c = Council(row), c.id == id else { throw Fault("missing") }
            council = c
            var saved: [Int: WardQuestion] = [:]
            var records: [Int: JSON] = [:]
            for q in row.rows("questions") { saved[q.int("part")] = WardQuestion(q) }
            for record in row.rows("wards") { records[record.int("part")] = record }
            questions = saved
            stats = records
            flags = row.rows("flags")
        } catch { self.error = problem(error) }
    }

    private func prepare() {
        guard let council, !busy, !batch.isEmpty else { return }
        let queue = batch
        failed = []
        error = ""
        job = Task {
            defer { current = nil; job = nil }
            for day in queue {
                if Task.isCancelled { break }
                if locked(day) { continue }
                current = day
                do {
                    let result = try await store.compose(day, in: council)
                    guard let q = WardQuestion(result) else { throw Fault("compose") }
                    questions[day.id] = q
                } catch {
                    if Task.isCancelled { break }
                    failed.insert(day.id)
                    self.error = day.name + "  ·  " + problem(error)
                    if (error as? Fault)?.code != "compose" { break }
                }
            }
        }
    }

    private func cancelCouncil() {
        guard !busy, store.admin else { return }
        loading = true
        Task {
            defer { loading = false }
            do {
                _ = try await store.management("/cancel", ["id": id])
                if store.path.last == .manageCouncil(id) { store.pop() }
                store.show("أُلغي المجلس")
                await store.loadCouncil()
            } catch { self.error = problem(error) }
        }
    }
}
