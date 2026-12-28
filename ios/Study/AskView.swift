import SwiftUI

struct QuestionDraft {
    var text = ""
    var scope = 0
}

/// A kind of question the books answer: a beginning to be completed, and examples of it.
struct QuestionStart: Equatable {
    let name: String
    let words: String
    let hint: String
    let tries: [String]

    static let all = [
        QuestionStart(name: "معنى كلمة", words: "ما معنى كلمة ", hint: "اكتب الكلمة",
                      tries: ["ما معنى كلمة مغبون؟", "ما معنى كلمة القنوت؟", "ما معنى كلمة الورع؟"]),
        QuestionStart(name: "صحة حديث", words: "هل يصح حديث ", hint: "اكتب طرف الحديث",
                      tries: ["هل يصح حديث «اطلبوا العلم ولو في الصين»؟", "هل يصح حديث «اختلاف أمتي رحمة»؟"]),
        QuestionStart(name: "ترجمة عالم", words: "من هو ", hint: "اكتب اسم العالم",
                      tries: ["من هو سيبويه؟", "من هو ابن الجوزي؟", "من هو سعيد بن المسيب؟"]),
        QuestionStart(name: "الفرق بين", words: "ما الفرق بين ", hint: "اكتب الشيئين",
                      tries: ["ما الفرق بين الحمد والشكر؟", "ما الفرق بين الخوف والخشية؟"]),
        QuestionStart(name: "حكم مسألة", words: "ما حكم ", hint: "اكتب المسألة بتفصيلها",
                      tries: ["ما حكم صيام الست من شوال؟", "ما حكم المسح على الجوارب؟"])
    ]
    static func of(_ text: String) -> QuestionStart? { all.first { $0.words.trimmed == text.trimmed } }
}

struct AskView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var desk: StudyDesk
    @Binding var draft: QuestionDraft
    var only: Book? = nil
    var inner = false
    @State private var suggested: [Book] = []
    @State private var matches: [RecallHit] = []
    @State private var dividing = false
    @State private var call = 0
    private var start: QuestionStart? { only == nil ? QuestionStart.of(draft.text) : nil }
    /// The beginning alone is not a question yet.
    private var empty: Bool { draft.text.trimmed.isEmpty || start != nil }
    private func send() { if start == nil { store.push(.ask(question)) } }
    private struct Lookup: Equatable {
        let owner: String
        let prompt: StudyPrompt
        let ready: Bool
        let entries: [UUID]
        let marks: [ReadingQuote]
    }
    private var lookup: Lookup {
        Lookup(owner: store.owner, prompt: question, ready: store.ready,
               entries: desk.entries.map { $0.id }, marks: store.quotes)
    }

    private var halls: [DirectoryGroup] { store.catalog.directory.halls }
    private var categories: [Int] { halls[safe: draft.scope - 1]?.numbers ?? [] }
    private var question: StudyPrompt {
        StudyPrompt(text: draft.text.trimmed, categories: categories, only: only)
    }
    private var recent: [StudyEntry] {
        Array(desk.entries.filter { entry in
            (only == nil || entry.prompt.only?.id == only?.id || entry.prompt.book?.id == only?.id) &&
                (draft.text.trimmed.isEmpty || entry.prompt.title.folded.contains(draft.text.folded))
        }.prefix(4))
    }

    var body: some View {
        Group {
            if inner || only != nil {
                PageScreen(only == nil ? "اسأل الكتب" : "اسأل هذا الكتاب",
                           subtitle: "مع كل اقتباس طريق إلى موضعه", back: inner) { history } content: {
                    if let only { BookRow(book: only, note: "البحث محصور في هذا الكتاب") }
                    QueryAllowance()
                    QuestionField(text: $draft.text, hint: "ما الذي تبحث عنه؟", call: call, send: send)
                    below
                }
            } else {
                HeroScreen { hero } content: {
                    QuestionField(text: $draft.text, hint: "عمّ تريد أن تسأل؟", raised: true, call: call, send: send)
                    below
                }
            }
        }
        .task { await desk.count() }
        .task(id: lookup) { await suggest() }
        .sheet(isPresented: $dividing) { EstateSheet { store.push(.ask($0)) } }
    }

    private var history: some View {
        RoundButton("clock.arrow.circlepath", "أسئلتك السابقة", tint: .white, fill: .white.opacity(0.15)) {
            store.push(.history)
        }
    }

    /// The same first sight as on Android: the reader's own glass, what this page is, and the grains left today.
    private var hero: some View {
        VStack(spacing: 7) {
            GlassDial(kind: store.glass, material: store.readingSand, progress: 0.42, sand: 0.42, flowing: true, compact: true,
                      daily: store.dailyFraction)
                .frame(width: 124, height: 124).accessibilityHidden(true)
            Text("اسأل الكتب").font(.titleInk(30)).foregroundColor(.white).accessibilityAddTraits(.isHeader)
            Text("الجواب من الكتب وحدها، ومع كل قولٍ موضعه").font(.waqti(14)).foregroundColor(.white.opacity(0.86))
                .multilineTextAlignment(.center)
            HStack(spacing: 7) {
                ForEach(0..<min(10, max(1, desk.cap)), id: \.self) { i in
                    Circle().fill(i < desk.left ? Ink.gold : .clear)
                        .overlay(Circle().stroke(i < desk.left ? .clear : Color.white.opacity(0.5), lineWidth: 1.2)).frame(width: 9, height: 9)
                }
                Text(leftToday).font(.waqti(13)).foregroundColor(.white.opacity(0.86))
            }.padding(.top, 2).accessibilityElement(children: .combine)
        }
        .frame(maxWidth: .infinity)
        .overlay(alignment: .topTrailing) { history }
        .padding(.horizontal, 19)
    }

    private var leftToday: String {
        switch desk.left {
        case 0: return "تتجدد أسئلتك غدًا"
        case 1: return "بقي لك سؤال اليوم"
        case 2: return "بقي لك سؤالان اليوم"
        default: return "بقي لك \(ar(desk.left)) \(unit(desk.left, "أسئلة", "سؤالًا", "سؤال")) اليوم"
        }
    }

    @ViewBuilder private var below: some View {
            if draft.text.trimmed.count > 1, !matches.contains(where: { $0.exact }), desk.cached(question) != nil {
                Label("ستفتح إجابتك المحفوظة دون خصم سؤال.", systemImage: "checkmark.circle.fill")
                    .font(.waqti(14, bold: true)).foregroundColor(Ink.teal)
            }
            filters
            if only == nil && empty { beginnings }
            if !matches.isEmpty { RecallResults(items: matches) }
            if !empty, draft.text.trimmed.count > 1, only == nil {
                ActionButton("ابحث في النصوص دون استخدام سؤال", "magnifyingglass", tint: .secondary) {
                    store.push(.fullText(draft.text.trimmed, categories))
                }
                if !suggested.isEmpty {
                    Heading("كتب من الفهرس")
                    ForEach(suggested) { book in BookRow(book: book) }
                }
            }
            if draft.text.trimmed.isEmpty && !recent.isEmpty {
                Heading("من أسئلتك", more: "كل الأسئلة") { store.push(.history) }
                ForEach(recent) { entry in AskedRow(entry: entry) }
            }
            if empty { prompts }
    }

    private var beginnings: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(start.map { $0.hint + "، ثم أرسل" } ?? "ابدأ سؤالك بـ").font(.waqti(14, bold: start != nil))
                .foregroundColor(start == nil ? Ink.muted : Ink.brass)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(QuestionStart.all, id: \.name) { item in
                        Chip(item.name, selected: item == start) {
                            if item == start { draft.text = "" } else { draft.text = item.words; call += 1 }
                        }
                    }
                }
            }
        }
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
                    Button { dividing = true } label: {
                        Label("قسمة تركة", systemImage: "person.3").font(.waqti(15, bold: true))
                            .foregroundColor(Ink.teal).padding(12).background(Ink.mist, in: Capsule())
                    }.accessibilityIdentifier("ask.estate")
                    Spacer()
                }
            }
        }
    }

    private var prompts: some View {
        let ideas = start?.tries ?? (only == nil ?
            ["كيف كان العلماء يحفظون أوقاتهم؟", "ما الفرق بين الحمد والشكر؟",
             "لماذا سُمّي سيبويه بهذا الاسم؟", "متى يكون الصمت خيرًا من الكلام؟"] :
            ["ما موضوع هذا الكتاب؟", "ما أهم ما ينصح به المؤلف؟", "ماذا قال عن العلم والعمل؟"])
        return VStack(alignment: .leading, spacing: 10) {
            Heading(start == nil ? "جرّب سؤالًا" : "أمثلة")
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
        matches = []
        let term = question
        guard term.text.count > 1 else { return }
        do { try await Task.sleep(for: .milliseconds(165)) } catch { return }
        let catalog = store.catalog
        let ready = store.ready
        let profile = store.owner
        let history = desk.entries
        let marks = store.quotes
        let search = Task.detached(priority: .userInitiated) { () -> ([RecallHit], [Book]) in
            let local = ReadingRecall.find(term, history: history, marks: marks)
            guard term.only == nil, ready, !Task.isCancelled else { return (local, []) }
            return (local, catalog.find(term.text, categories: term.categories, limit: 5))
        }
        let results = await withTaskCancellationHandler(operation: { await search.value }, onCancel: { search.cancel() })
        if !Task.isCancelled && store.owner == profile && term == question {
            matches = results.0
            suggested = results.1
        }
    }
}

private struct RecallResults: View {
    @EnvironmentObject private var store: Store
    let items: [RecallHit]
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "bookmark.fill").foregroundColor(Ink.honey)
                Text("من قراءاتك").font(.titleInk(18)).foregroundColor(.white)
                Spacer()
                Text("على جهازك  ·  بلا خصم").font(.waqti(12, bold: true)).foregroundColor(.white)
            }
            .padding(.horizontal, 15).padding(.vertical, 12)
            .background(NightSky(horizon: 0.84, glowX: 0.36, style: store.sky, words: NightSky.allWords, moon: nil).clipped())
            ForEach(items) { hit in
                if items.first?.id != hit.id { Divider().padding(.horizontal, 14) }
                Button { open(hit) } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 7) {
                            Text(hit.exact ? "الجواب نفسه محفوظ" : hit.mark == nil ? "جواب محفوظ" : "من تظليلاتك")
                                .font(.waqti(13, bold: true)).foregroundColor(Ink.teal)
                            if let mark = hit.mark {
                                Text(mark.place).font(.waqti(12)).foregroundColor(Ink.muted)
                            }
                            Spacer()
                            Image(systemName: "chevron.forward").font(.caption).foregroundColor(Ink.brass)
                        }
                        Text(hit.title).font(.titleInk(17)).foregroundColor(Ink.text).lineLimit(2)
                        if !hit.excerpt.isEmpty {
                            Text(hit.excerpt).font(.waqti(15)).foregroundColor(Ink.muted).lineLimit(2)
                        }
                    }
                    .multilineTextAlignment(.leading).padding(.horizontal, 14).padding(.vertical, 12)
                    .contentShape(Rectangle())
                }.buttonStyle(Pressed()).accessibilityIdentifier(hit.exact ? "recall.exact" : "recall.related")
            }
        }
        .background(Ink.card).clipShape(RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(Ink.faint))
    }

    private func open(_ hit: RecallHit) {
        if let id = hit.entry { store.push(.savedAnswer(id)); return }
        guard let mark = hit.mark, let book = store.find(mark.book) else {
            store.notice = "لم يعد الكتاب متاحًا على الجهاز"
            return
        }
        if book.readable {
            let place = Spot(page: mark.page, paragraph: mark.paragraph, offset: max(0, mark.start))
            store.open(book, at: place, mark: mark.text)
        } else { store.push(.book(book)) }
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
    /// On the sky of the first sight it stands above the sheet, with a shadow of its own.
    var raised = false
    /// Each new number brings the cursor to the field.
    var call = 0
    let send: () -> Void
    @FocusState private var editing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField(hint, text: $text, axis: .vertical)
                .focused($editing).lineLimit(2...6).font(.waqti(18))
                .foregroundColor(Ink.text).padding(.horizontal, 5)
                .onChange(of: call) { _ in editing = true }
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
        }.tile(raised ? Ink.canvas : Ink.card, radius: 24, padding: 13)
            .overlay(RoundedRectangle(cornerRadius: 24).stroke(editing ? Ink.teal : Ink.faint))
            .compositingGroup().shadow(color: .black.opacity(raised ? 0.16 : 0), radius: 14, y: 6)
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
