import SwiftUI

struct QuestionDraft {
    var text = ""
    var deep = false
    var scope = 0
}

struct AskView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var desk: StudyDesk
    @Binding var draft: QuestionDraft
    var only: Book? = nil
    var inner = false
    @State private var suggested: [Book] = []

    private var halls: [DirectoryGroup] { store.catalog.directory.halls }
    private var categories: [Int] { halls[safe: draft.scope - 1]?.numbers ?? [] }
    private var question: StudyPrompt {
        StudyPrompt(text: draft.text.trimmed, deep: draft.deep, categories: categories, only: only)
    }
    private var recent: [StudyEntry] {
        Array(desk.entries.filter { entry in
            (only == nil || entry.prompt.only?.id == only?.id || entry.prompt.book?.id == only?.id) &&
                (draft.text.trimmed.isEmpty || entry.prompt.title.folded.contains(draft.text.folded))
        }.prefix(4))
    }

    var body: some View {
        PageScreen(only == nil ? "اسأل الكتب" : "اسأل هذا الكتاب",
                   subtitle: "مع كل اقتباس طريق إلى موضعه", back: inner) {
            RoundButton("clock.arrow.circlepath", "أسئلتك السابقة", tint: .white, fill: .white.opacity(0.15)) {
                store.push(.history)
            }
        } content: {
            if let only { BookRow(book: only, note: "البحث محصور في هذا الكتاب") }
            QueryAllowance()
            QuestionField(text: $draft.text, hint: "ما الذي تبحث عنه؟") { store.push(.ask(question)) }
            if draft.text.trimmed.count > 1, desk.cached(question) != nil {
                Label("ستفتح إجابتك المحفوظة دون خصم سؤال.", systemImage: "checkmark.circle.fill")
                    .font(.waqti(14, bold: true)).foregroundColor(Ink.teal)
            }
            filters
            if draft.text.trimmed.count > 1, only == nil {
                ActionButton("ابحث في النصوص دون استخدام سؤال", "magnifyingglass", tint: .secondary) {
                    store.push(.fullText(draft.text.trimmed, categories))
                }
                if !suggested.isEmpty {
                    Heading("كتب من الفهرس")
                    ForEach(suggested) { book in BookRow(book: book) }
                }
            }
            if !recent.isEmpty {
                Heading("من أسئلتك", more: "كل الأسئلة") { store.push(.history) }
                ForEach(recent) { entry in AskedRow(entry: entry) }
            }
            if draft.text.trimmed.isEmpty { prompts }
        }
        .task { await desk.count() }
        .task(id: "\(draft.text)|\(draft.scope)|\(store.ready)") { await suggest() }
    }

    private var filters: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                if only == nil {
                    Menu {
                        Button("المكتبة كلها") { draft.scope = 0 }
                        ForEach(halls.indices, id: \.self) { i in Button(halls[i].title) { draft.scope = i + 1 } }
                    } label: {
                        HStack {
                            Image(systemName: "books.vertical")
                            Text(halls[safe: draft.scope - 1]?.title ?? "المكتبة كلها").font(.waqti(15, bold: true))
                            Image(systemName: "chevron.down").font(.caption)
                        }.foregroundColor(Ink.teal).padding(12).background(Ink.mist, in: Capsule())
                    }
                    Spacer()
                }
                Chip(draft.deep ? "محقّق" : "سريع", selected: draft.deep, icon: draft.deep ? "checkmark.seal" : "bolt") { draft.deep.toggle() }
            }
            if draft.deep {
                Text("يوسّع البحث في الأقوال والأدلّة وقد يستغرق وقتًا أطول.")
                    .font(.waqti(14)).foregroundColor(Ink.muted)
            }
        }
    }

    private var prompts: some View {
        let ideas = only == nil ?
            ["كيف كان العلماء يحفظون أوقاتهم؟", "ما الفرق بين الحمد والشكر؟",
             "لماذا سُمّي سيبويه بهذا الاسم؟", "متى يكون الصمت خيرًا من الكلام؟"] :
            ["ما موضوع هذا الكتاب؟", "ما أهم ما ينصح به المؤلف؟", "ماذا قال عن العلم والعمل؟"]
        return VStack(alignment: .leading, spacing: 10) {
            Heading("جرّب سؤالًا")
            ForEach(ideas.indices, id: \.self) { i in
                let title = ideas[i]
                Button { draft.text = title } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "text.bubble").foregroundColor(Ink.brass)
                        Text(title).font(.waqti(16)).multilineTextAlignment(.leading).foregroundColor(Ink.text)
                        Spacer()
                        Image(systemName: "arrow.up.forward").font(.caption).foregroundColor(Ink.teal)
                    }.tile(Ink.card, radius: 18, padding: 13)
                }.buttonStyle(Pressed()).accessibilityIdentifier("question.example.\(i)")
            }
        }
    }

    private func suggest() async {
        suggested = []
        guard only == nil, draft.text.trimmed.count > 1, store.ready else { return }
        do { try await Task.sleep(for: .milliseconds(180)) } catch { return }
        let catalog = store.catalog
        let term = draft.text
        let cats = categories
        let results = await Task.detached(priority: .userInitiated) {
            catalog.find(term, categories: cats, limit: 5)
        }.value
        if !Task.isCancelled { suggested = results }
    }
}

struct QueryAllowance: View {
    @EnvironmentObject private var desk: StudyDesk
    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 4) {
                ForEach(0..<min(10, max(1, desk.cap)), id: \.self) { i in
                    Image(systemName: i < desk.left ? "drop.fill" : "drop").font(.caption)
                        .foregroundColor(i < desk.left ? Ink.brass : Ink.muted)
                }
            }.accessibilityHidden(true)
            Text(desk.left == 0 ? "تتجدّد أسئلتك غدًا" : "المتبقي اليوم   \(ar(desk.left)) من \(ar(desk.cap))")
                .font(.waqti(14, bold: true)).foregroundColor(Ink.muted)
        }
    }
}

struct QuestionField: View {
    @Binding var text: String
    let hint: String
    let send: () -> Void
    @FocusState private var editing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField(hint, text: $text, axis: .vertical)
                .focused($editing).lineLimit(2...6).font(.waqti(18))
                .foregroundColor(Ink.text).padding(.horizontal, 5)
                .onChange(of: text) { if $0.utf16.count > 600 { text = $0.clipped(600) } }
            HStack {
                VoiceButton { text = $0 }
                if editing && !text.isEmpty {
                    RoundButton("xmark", "امسح النص", size: 40) { text = "" }
                }
                Spacer()
                if text.utf16.count > 510 {
                    Text("\(ar(text.utf16.count)) / ٦٠٠").font(.waqti(13)).foregroundColor(Ink.muted)
                }
                RoundButton("arrow.up", "أرسل السؤال", tint: .white,
                            fill: text.trimmed.count > 1 ? Ink.sea : Ink.muted) {
                    editing = false
                    send()
                }.disabled(text.trimmed.count < 2).accessibilityIdentifier("question.send")
            }
        }.tile(Ink.card, radius: 24, padding: 13)
            .overlay(RoundedRectangle(cornerRadius: 24).stroke(editing ? Ink.teal : Ink.faint))
    }
}

private struct AskedRow: View {
    @EnvironmentObject private var store: Store
    let entry: StudyEntry
    var body: some View {
        let q = entry.prompt
        let date = Day.label(entry.day)
        let source = q.book?.shortTitle ?? q.only?.shortTitle ?? q.mode.label
        RowAction(icon: q.mode.icon, title: q.title, detail: source + "  ·  " + date) { store.push(.savedAnswer(entry.id)) }
    }
}

struct HistoryView: View {
    @EnvironmentObject private var desk: StudyDesk
    @State private var clear = false
    @State private var search = ""
    private var history: [StudyEntry] {
        let term = search.folded
        return desk.entries.filter { entry in
            let q = entry.prompt
            return term.isEmpty || [q.title, q.book?.title ?? "", q.only?.title ?? "", q.pick].joined(separator: " ").folded.contains(term)
        }
    }

    var body: some View {
        PageScreen("أسئلتك", subtitle: "آخر ٦٠ إجابة محفوظة على هذا الجهاز") {
            if !desk.entries.isEmpty || desk.historyError {
                RoundButton("trash", "امسح الأسئلة", tint: .white, fill: .white.opacity(0.14)) { clear = true }
            }
        } content: {
            if desk.historyError { InlineProblem("تعذّر الوصول إلى نسخة السجل على الجهاز.") }
            if !desk.entries.isEmpty { QueryBar("ابحث في أسئلتك", query: $search) }
            if history.isEmpty {
                Hint(desk.entries.isEmpty ? "لا أسئلة محفوظة بعد." : "لم نجد سؤالًا يطابق بحثك.")
            } else {
                ForEach(history) { entry in AskedRow(entry: entry) }
            }
        }
        .confirmationDialog("حذف سجل الأسئلة والأجوبة من هذا الجهاز؟", isPresented: $clear, titleVisibility: .visible) {
            Button("امسح السجل", role: .destructive) { desk.forget() }
            Button("إلغاء", role: .cancel) {}
        }
    }
}
