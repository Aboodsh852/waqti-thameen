import SwiftUI

struct WardView: View {
    @EnvironmentObject private var store: Store
    let id: String
    let part: Int
    @State private var received = false
    @State private var locked = false
    @State private var loading = false
    @State private var editing = false
    @State private var error = ""
    @State private var question: WardQuestion?
    @State private var benefits: [Benefit] = []
    @State private var preparing = false
    @State private var asked = false
    @State private var selection: Int?
    @State private var text = ""
    @State private var replyTo: Benefit?
    @State private var response = ""
    @State private var flagged: Benefit?

    private var current: Council? { store.circle?.id == id ? store.circle : nil }
    private var day: CouncilDay? { current?.days[safe: part] }
    private var base: JSON { ["id": id, "part": part] }
    private var busy: Bool { editing || loading }

    var body: some View {
        PageScreen(day?.name ?? "وِرد المجلس", subtitle: [current?.title, day?.rangeText].compactMap { $0 }.joined(separator: "، ")) {
            RoundButton("arrow.clockwise", "تحديث", tint: .white, fill: .white.opacity(0.14)) {
                Task { await load() }
            }.disabled(busy)
        } content: {
            if !error.isEmpty { Retry(text: error) { Task { await load() } } }
            if !store.logged {
                ActionButton("دخول الحساب", "person.fill") { store.push(.account) }
            } else if !received && error.isEmpty {
                Loading("نجمع فوائد القرّاء…")
            } else if locked {
                Hint("أتمّ الورد أولًا لتفتح سؤاله وفوائد القرّاء.", icon: "lock")
            } else if received {
                if let q = question { questionCard(q) }
                else if preparing { Loading("نصوغ سؤال الورد من صفحاته…") }
                if let current, let day, current.book(store.catalog) != nil, current.done.contains(part) {
                    ActionButton("عُد إلى صفحات الورد", "book", tint: .secondary) {
                        perform { try await store.readWard(day, in: current) }
                    }.disabled(busy)
                }
                compose
                Heading(benefits.isEmpty ? "كن أول من يكتب" : "فوائد القرّاء")
                ForEach(benefits) { item in thread(item) }
            }
        }
        .task { await load() }
        .refreshable { await load() }
        .sheet(item: $replyTo) { parent in
            Panel("ردّ على \(parent.name)") {
                Text(parent.body).font(.waqti(15)).lineLimit(6).foregroundColor(Ink.muted)
                InputArea(label: "اكتب ردّك", value: $response, maxLength: 700).disabled(editing)
                InlineProblem(error)
                ActionButton(editing ? "نرسل ردّك…" : "أرسل الرد", "paperplane.fill") {
                    publish(response.trimmed, parent: parent.id)
                }.disabled(busy || response.trimmed.count < 3)
            }.interactiveDismissDisabled(editing)
        }
        .confirmationDialog(flagged?.mine == true ? "تحذف ما كتبته؟" : "تُبلغ عن المشاركة وتخفيها؟",
                            isPresented: Binding(get: { flagged != nil }, set: { if !$0 { flagged = nil } }),
                            titleVisibility: .visible, presenting: flagged) { item in
            Button(item.mine ? "احذف" : "أبلغ وأخفِ", role: .destructive) {
                change(item, action: item.mine ? "remove" : "report")
            }
            if !item.mine {
                Button("احظر \(item.name)", role: .destructive) {
                    perform {
                        _ = try await store.authorized("block", ["benefit": item.id])
                        store.show("لن ترى ما يكتبه بعد الآن، ولن يرى ما تكتب")
                        try await refresh()
                    }
                }
            }
            Button("إلغاء", role: .cancel) {}
        }
    }

    private var compose: some View {
        VStack(alignment: .leading, spacing: 12) {
            Heading("ماذا بقي معك من هذا الورد؟")
            InputArea(label: "فائدة أو خاطرة أو سؤال للقرّاء", value: $text, maxLength: 700).disabled(editing)
            ActionButton("انشرها في المجلس", "paperplane.fill") {
                publish(text.trimmed)
            }.disabled(busy || text.trimmed.count < 3)
        }
    }

    private func questionCard(_ q: WardQuestion) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(q.choice == nil ? "سؤال الورد  ·  محاولة واحدة" : "سؤال الورد")
                .font(.waqti(15, bold: true)).foregroundColor(Ink.brass)
            AnswerChoices(question: q.text, options: q.options, choice: q.choice, correct: q.correct,
                          busy: busy, pending: selection) { selection = $0 }
            if let choice = q.choice {
                Text(choice == q.correct ? "أصبت، أحسنت!" : "تأمّل الإجابة الصحيحة في الكتاب.")
                    .font(.waqti(16, bold: true)).foregroundColor(Ink.teal)
                if !q.quote.trimmed.isEmpty { Text(quoted(q.quote)).font(.manuscript(21)).lineSpacing(7).textSelection(.enabled) }
            } else {
                ActionButton("تأكيد الإجابة", "checkmark") { if let selection { answer(selection) } }
                    .disabled(selection == nil || busy)
            }
        }.tile()
    }

    private func thread(_ item: Benefit) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            benefit(item, nested: false)
            ForEach(item.replies) { child in
                Divider()
                benefit(child, nested: true).padding(.leading, 19)
            }
        }.tile()
    }

    private func benefit(_ b: Benefit, nested: Bool) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(String(b.name.trimmed.prefix(1))).font(.titleInk(19)).foregroundColor(Ink.honey)
                    .frame(width: 36, height: 36).background(Ink.sea, in: Circle())
                Text(b.name).font(.waqti(16, bold: true)).foregroundColor(Ink.text)
                Spacer()
                RoundButton(b.mine ? "trash" : "flag", b.mine ? "احذف" : "أبلغ", tint: Ink.muted, fill: .clear) {
                    flagged = b
                }.disabled(busy)
            }
            Text(b.body).font(.waqti(16)).lineSpacing(6).textSelection(.enabled).foregroundColor(Ink.text)
            HStack(spacing: 12) {
                if b.mine {
                    Label(ar(b.thanks), systemImage: "heart").font(.waqti(14)).foregroundColor(Ink.muted)
                } else {
                    Chip("شكرًا  \(ar(b.thanks))", selected: b.thanked, icon: b.thanked ? "heart.fill" : "heart") {
                        change(b, action: "thank")
                    }.disabled(busy)
                }
                if !nested {
                    Chip("ردّ", icon: "arrowshape.turn.up.left") {
                        error = ""
                        response = ""
                        replyTo = b
                    }.disabled(busy)
                }
            }
        }
    }

    private func load() async {
        guard !busy, store.logged, id.fileKey, (0..<60).contains(part) else { return }
        error = ""
        loading = true
        do {
            try await refresh()
            loading = false
        } catch {
            loading = false
            self.error = problem(error)
        }
    }

    private func refresh() async throws {
        let result = try await store.authorized("majlis/ward?id=\(id.urlValue)&part=\(part)")
        try Task.checkCancellation()
        received = true
        locked = result.flag("locked")
        benefits = result.rows("items").map { Benefit($0) }
        question = WardQuestion(result.obj("question"))
        if question?.choice != nil { selection = nil }
        if result.flag("pending") && !asked && !locked {
            asked = true
            preparing = true
            Task {
                defer { preparing = false }
                do {
                    let row = try await store.authorized("majlis/ask", base, timeout: 100)
                    if question == nil { question = WardQuestion(row.obj("question")) }
                } catch {
                    if question == nil { self.error = problem(error) }
                }
            }
        }
    }

    private func perform(_ operation: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        editing = true
        error = ""
        Task { @MainActor in
            defer { editing = false }
            do { try await operation() }
            catch { self.error = problem(error) }
        }
    }

    private func answer(_ choice: Int) {
        perform {
            var body = base
            body["choice"] = choice
            let result = try await store.authorized("majlis/answer", body)
            guard let reply = WardQuestion(result.obj("question")) else { throw Fault("network") }
            question = reply
            selection = nil
            store.earn(result.int("gained"))
            await store.loadCouncil()
        }
    }

    private func publish(_ content: String, parent: String? = nil) {
        guard (3...700).contains(content.utf16.count) else { return }
        perform {
            var body = base
            body["body"] = content
            if let parent { body["parent"] = parent }
            let result = try await store.authorized("majlis/benefit", body)
            if parent == nil { text = "" } else { response = ""; replyTo = nil }
            store.earn(result.int("gained"))
            try await refresh()
            if parent == nil { await store.loadCouncil() }
        }
    }

    private func change(_ item: Benefit, action: String) {
        perform {
            var body: JSON = ["benefit": item.id]
            if action == "thank" { body["on"] = !item.thanked }
            _ = try await store.authorized("majlis/" + action, body)
            try await refresh()
            if action != "report" { await store.loadCouncil() }
        }
    }
}
