import SwiftUI

struct SavedAnswerView: View {
    @EnvironmentObject private var desk: StudyDesk
    let id: UUID

    var body: some View {
        if let entry = desk.entries.first(where: { $0.id == id }) {
            AnswerView(prompt: entry.prompt, savedOnly: true)
        } else {
            PageScreen("إجابة محفوظة") {
                Hint("لم تعد هذه الإجابة في سجلّ الجهاز. لم نرسل أي سؤال جديد.")
            }
        }
    }
}

struct AnswerView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var desk: StudyDesk
    let prompt: StudyPrompt
    var savedOnly = false
    var localApproved = false
    @State private var pending: StudyPrompt?

    var body: some View {
        PageScreen(prompt.mode.label, subtitle: prompt.only?.shortTitle ?? prompt.book?.shortTitle ?? "نصوص ومصادر") {
            RoundButton("clock.arrow.circlepath", "أسئلتك", tint: .white, fill: .white.opacity(0.15)) { store.push(.history) }
        } content: {
            StudyResponse(prompt: prompt, savedOnly: savedOnly, localApproved: localApproved) { request in
                store.open(request.book, at: request.spot, mark: request.mark)
            } follow: { next in
                if next.local && desk.cached(next) == nil { pending = next.bounded }
                else { store.push(.ask(next.bounded)) }
            }
        }
        .sheet(isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } })) {
            if let next = pending {
                StudyConsent(prompt: next, continuing: false) {
                    pending = nil
                    store.push(.ask(next, localApproved: true))
                } cancel: { pending = nil }
            }
        }
    }
}

struct StudyResponse: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var desk: StudyDesk
    let prompt: StudyPrompt
    var savedOnly = false
    var localApproved = false
    private var maySend: Bool { !savedOnly && (!prompt.local || localApproved) }
    let open: (ReadingRequest) -> Void
    let follow: (StudyPrompt) -> Void
    @State private var reply: StudyReply?
    @State private var stage = StudyStage()
    @State private var failure = ""
    @State private var exhausted = false
    @State private var saved = false
    @State private var attempt = 0
    @State private var copied = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var share: ShareItem?
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if prompt.mode == .ask || prompt.mode == .page {
                Text(prompt.title).font(.titleInk(23)).foregroundColor(Ink.text).textSelection(.enabled)
            } else {
                Label(prompt.mode.label, systemImage: prompt.mode.icon).font(.titleInk(21)).foregroundColor(Ink.text)
            }
            if !prompt.pick.isEmpty {
                Text(prompt.pick).font(.manuscript(19)).lineLimit(4).lineSpacing(5)
                    .foregroundColor(Ink.brass).tile(Ink.parchment)
            }
            if let reply {
                if saved {
                    Label("إجابة محفوظة، لم يُخصم سؤال من حصتك", systemImage: "checkmark.circle.fill")
                        .font(.waqti(14, bold: true)).foregroundColor(Ink.teal)
                }
                result(reply)
                if !reply.plain && !reply.none {
                    continuation(reply)
                }
            } else if !maySend && !failure.isEmpty {
                InlineProblem(failure)
            } else if exhausted {
                InlineProblem(failure)
                Hint("يمكنك فتح إجاباتك المحفوظة من سجل الأسئلة.")
                if prompt.book == nil && prompt.only == nil {
                    ActionButton("ابحث في النصوص", "magnifyingglass") {
                        store.push(.fullText(prompt.text, prompt.categories))
                    }
                }
            } else if !failure.isEmpty {
                Retry(text: failure) { attempt += 1 }
            } else {
                progress
            }
        }
        .task(id: attempt) { if reply == nil { await request() } }
        .sheet(item: $share) { ActivitySheet(item: $0) }
    }

    private var progress: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 16) {
                ProgressView().tint(Ink.teal)
                Text(stage.title).font(.waqti(17, bold: true)).foregroundColor(Ink.text)
            }
            if !stage.detail.isEmpty { Text(stage.detail).font(.waqti(14)).foregroundColor(Ink.muted) }
            ForEach(stage.sources.indices, id: \.self) { i in
                let item = stage.sources[i]
                Button { visit(item) } label: {
                    HStack {
                        Image(systemName: "book").foregroundColor(Ink.brass)
                        Text(item.source).font(.waqti(14)).multilineTextAlignment(.leading).foregroundColor(Ink.teal)
                    }
                }
            }
        }.tile()
    }

    @ViewBuilder private func result(_ response: StudyReply) -> some View {
        if response.none || response.outside {
            Text(response.outside ? "خارج موضوعات المكتبة" : "لم نجد نصًا كافيًا")
                .font(.titleInk(21)).foregroundColor(Ink.text)
            Hint(response.outside ? "جرّب سؤالًا في التفسير أو الحديث أو الفقه أو التاريخ أو الأدب أو اللغة." :
                    "جرّب صياغة أخرى أو كلمات أقرب إلى ألفاظ الكتب.")
        } else if response.plain {
            Hint(response.spent ? "انتهت حصة الصياغة اليوم. هذه مواضع من المكتبة تتصل بسؤالك." :
                    "تعذّرت الصياغة الذكية. وجدنا هذه المواضع في المكتبة الشاملة.")
        }
        if response.pages > 0 && !response.points.isEmpty {
            let count = Set(response.points.flatMap { $0.sources }).count
            HStack(spacing: 10) {
                Image(systemName: "checkmark.seal").font(.title2).foregroundColor(Ink.teal)
                VStack(alignment: .leading, spacing: 2) {
                    Text(count == 1 ? "شاهد من النص" : count == 2 ? "شاهدان من النص" : count < 11 ? "\(ar(count)) شواهد من النصوص" : "\(ar(count)) شاهدًا")
                        .font(.waqti(14, bold: true)).foregroundColor(Ink.teal)
                    Text("شمل البحث \(ar(response.pages)) صفحة من \(ar(response.books)) كتاب")
                        .font(.waqti(13)).foregroundColor(Ink.muted)
                }
                Spacer()
            }.tile(Ink.mist, radius: 18, padding: 12)
        }
        if !response.lead.isEmpty {
            Text(response.lead).font(.manuscript(23)).foregroundColor(Ink.text).lineSpacing(7).textSelection(.enabled)
        }
        ForEach(response.points.indices, id: \.self) { i in
            point(response.points[i], index: i)
        }
        if !response.quiz.isEmpty {
            StudyExam(items: response.quiz, visit: visit)
        }
        if !response.seen.isEmpty {
            if response.plain || response.none {
                ForEach(response.seen.indices, id: \.self) { i in CitationRow(cite: response.seen[i], visit: visit) }
            } else {
                DisclosureGroup("مواضع أخرى في البحث  ·  \(ar(response.seen.count))") {
                    VStack(spacing: 12) {
                        ForEach(response.seen.indices, id: \.self) { i in CitationRow(cite: response.seen[i], visit: visit) }
                    }.padding(.top, 10)
                }.font(.waqti(16, bold: true)).foregroundColor(Ink.teal)
            }
        }
        authors(response)
        if !response.plain && !response.none {
            Hint("صاغ الذكاء الاصطناعي هذه الإجابة وقد يخطئ. راجع النصوص في مواضعها، واستفتِ أهل العلم في مسألتك.")
        }
    }

    private func point(_ item: StudyPoint, index: Int) -> some View {
        let tagged = [.people, .words, .hadith, .compare].contains(prompt.mode)
        let split = item.text.split(separator: ":", maxSplits: 1).map(String.init)
        return VStack(alignment: .leading, spacing: 10) {
            if tagged, split.count == 2, split[0].count < 80 {
                Text(split[0].trimmed).font(.titleInk(20)).foregroundColor(Ink.teal)
                Text(split[1].trimmed).font(.waqti(17)).lineSpacing(5).textSelection(.enabled)
            } else {
                HStack(alignment: .top, spacing: 10) {
                    Text(ar(index + 1)).font(.waqti(14, bold: true)).foregroundColor(Ink.brass)
                        .frame(width: 26, height: 26).overlay(Circle().stroke(Ink.gold))
                    Text(item.text).font(.waqti(16, bold: true)).lineSpacing(5).textSelection(.enabled)
                }
            }
            ForEach(item.sources.indices, id: \.self) { i in CitationRow(cite: item.sources[i], visit: visit) }
        }.foregroundColor(Ink.text)
    }

    @ViewBuilder private func authors(_ response: StudyReply) -> some View {
        let sources = response.points.flatMap(\.sources).map(\.bookNumber).unique()
        let books = sources.compactMap { store.catalog.book($0) }.filter { $0.death > 0 && !$0.author.isEmpty }
            .sorted { $0.death < $1.death }
        if books.count > 1 {
            VStack(alignment: .leading, spacing: 9) {
                Heading("أصحاب هذه الكتب عبر القرون")
                ForEach(books) { b in
                    Button {
                        open(ReadingRequest(book: b))
                    } label: {
                        HStack(spacing: 11) {
                            Cover(book: b, width: 39)
                            VStack(alignment: .leading) {
                                Text(b.author).font(.waqti(15, bold: true)).foregroundColor(Ink.text)
                                Text("ت \(ar(b.death)) هـ").font(.waqti(14)).foregroundColor(Ink.brass)
                            }
                        }.multilineTextAlignment(.leading)
                    }
                }
            }.tile()
        }
    }

    private func continuation(_ response: StudyReply) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            if !response.points.isEmpty || !response.lead.isEmpty {
                let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 9))
                layout {
                    ActionButton(copied ? "نُسخ الجواب" : "انسخ مع المصادر", copied ? "checkmark" : "doc.on.doc", tint: .secondary) {
                        UIPasteboard.general.string = response.shared(title: prompt.title)
                        copied = true
                        Sensory.shared.tap()
                    }
                    .accessibilityIdentifier("answer.copy")
                    ActionButton("شارك الجواب", "square.and.arrow.up", tint: .secondary) {
                        share = .text(response.shared(title: prompt.title))
                    }
                    .accessibilityHint("تتضمّن المشاركة مراجع الجواب")
                }
            }
            if !response.follow.isEmpty { Heading("تعمّق في المسألة") }
            ForEach(response.follow.indices, id: \.self) { index in
                let next = response.follow[index]
                RowAction(icon: "arrow.turn.down.left", title: next) { follow(prompt.follow(next, lead: response.lead)) }
            }
            QueryAllowance()
            if prompt.local {
                Hint("عند المتابعة يُرسل نص الصفحة والتحديد مرة أخرى مع سياق السؤال.")
            }
            QuestionField(text: $text, hint: "تابع بسؤال عن الإجابة…") {
                follow(prompt.follow(text, lead: response.lead))
            }
        }
    }

    private func request() async {
        exhausted = false
        failure = ""
        stage = StudyStage()
        if let cached = desk.cached(prompt) {
            saved = true
            reply = cached
            return
        }
        guard maySend else {
            failure = "تعذّر فتح الإجابة المحفوظة ولم نرسل سؤالًا جديدًا."
            return
        }
        do {
            let answer = try await desk.answer(prompt, localApproved: localApproved) { update in
                if !Task.isCancelled { stage = update }
            }
            if !Task.isCancelled { reply = answer }
        } catch {
            if Task.isCancelled { return }
            exhausted = (error as? Fault)?.code == "yours"
            failure = problem(error).or("توقّف البحث. أعد المحاولة.")
        }
    }

    private func visit(_ cite: Citation) {
        if let request = cite.destination(catalog: store.catalog, prompt: prompt) { open(request) }
    }
}

private struct CitationRow: View {
    let cite: Citation
    let visit: (Citation) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !cite.quote.isEmpty {
                Text(cite.quote).font(.manuscript(21)).lineSpacing(7).textSelection(.enabled)
                    .foregroundColor(Ink.text).fixedSize(horizontal: false, vertical: true)
            }
            Button { visit(cite) } label: {
                HStack {
                    Text(cite.source).font(.waqti(14, bold: true)).foregroundColor(Ink.brass).multilineTextAlignment(.leading)
                    Spacer(minLength: 4)
                    if cite.here || (cite.bookNumber > 0 && cite.page > 0) {
                        Text(cite.here ? "في صفحتك" : "افتح").font(.waqti(14, bold: true)).foregroundColor(Ink.teal)
                        Image(systemName: "chevron.forward").font(.caption)
                    }
                }.contentShape(Rectangle()).frame(minHeight: 38)
            }
        }.tile(Ink.parchment, radius: 19, padding: 14)
    }
}

private struct StudyExam: View {
    let items: [StudyQuiz]
    let visit: (Citation) -> Void
    @State private var picks = [Int: Int]()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(items.indices, id: \.self) { i in
                let item = items[i]
                AnswerChoices(question: item.question, options: item.answers, choice: picks[i],
                              correct: picks[i] != nil ? item.answers.firstIndex(of: item.right) : nil) { j in picks[i] = j }
                if picks[i] != nil {
                    CitationRow(cite: item.cite, visit: visit)
                }
            }
            if picks.count == items.count {
                let score = items.indices.filter { i in picks[i] == items[i].answers.firstIndex(of: items[i].right) }.count
                Text("نتيجتك  ·  \(ar(score)) من \(ar(items.count))").font(.titleInk(22)).foregroundColor(Ink.teal)
                ActionButton("أعد الاختبار", "arrow.clockwise", tint: .secondary) { picks = [:] }
            }
        }
    }
}

struct AnswerChoices: View {
    let question: String
    let options: [String]
    let choice: Int?
    let correct: Int?
    var busy = false
    var pending: Int? = nil
    let choose: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(question).font(.waqti(18, bold: true)).foregroundColor(Ink.text).lineSpacing(6)
            ForEach(options.indices, id: \.self) { i in
                let right = i == correct
                let wrong = choice == i && correct != nil && !right
                Button { if choice == nil && !busy { choose(i) } } label: {
                    HStack(alignment: .center, spacing: 10) {
                        Text(options[i]).font(.waqti(16, bold: right)).multilineTextAlignment(.leading)
                        Spacer()
                        if right { Image(systemName: "checkmark.circle.fill").accessibilityLabel("الصحيح") }
                        else if wrong { Image(systemName: "xmark.circle").accessibilityLabel("إجابتك") }
                        else if choice == nil {
                            Image(systemName: pending == i ? "checkmark.circle.fill" : "circle")
                                .foregroundColor(pending == i ? Ink.brass : Ink.muted)
                        }
                    }
                    .foregroundColor(right ? .white : (wrong ? Ink.error : Ink.text))
                    .tile(right ? Ink.sea : (wrong || pending == i ? Ink.parchment : Ink.mist), radius: 15, padding: 13)
                }.buttonStyle(Pressed()).disabled(choice != nil || busy)
            }
        }
    }
}
