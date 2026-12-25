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
    @Environment(\.openURL) private var openURL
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
                Text.book(prompt.pick.upTo(130)).font(.manuscript(19)).lineLimit(7).lineSpacing(5)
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
                Retry(text: failure, alone: false) { attempt += 1 }
            } else {
                progress
            }
        }
        .task(id: attempt) { if reply == nil { await request() } }
        .sheet(item: $share) { ActivitySheet(item: $0) }
    }

    private var progress: some View {
        VStack(alignment: .leading, spacing: 10) {
            if prompt.mode == .ask && stage.sources.isEmpty {
                AnswerSteps(stage: stage).padding(.vertical, 6)
            } else {
                HStack(spacing: 16) {
                    ProgressView().tint(Ink.teal)
                    Text(stage.title).font(.waqti(17, bold: true)).foregroundColor(Ink.text)
                }
                if !stage.detail.isEmpty { Text(stage.detail).font(.waqti(14)).foregroundColor(Ink.muted) }
            }
            ForEach(stage.sources.indices, id: \.self) { i in
                let item = stage.sources[i]
                Button { visit(item) } label: {
                    HStack {
                        Image(systemName: "book").foregroundColor(Ink.brass)
                        Text(item.source.held).font(.waqti(14)).multilineTextAlignment(.leading).foregroundColor(Ink.teal)
                    }
                }
            }
        }.tile()
    }

    @ViewBuilder private func result(_ response: StudyReply) -> some View {
        if response.none || response.outside {
            Text(ToldAnswer.missing[response.kind] ?? (response.outside ? "خارج موضوعات المكتبة" : "لم نجد نصًا كافيًا"))
                .font(.titleInk(21)).foregroundColor(Ink.text)
            if ToldAnswer.missing[response.kind] == nil { Hint(response.outside ? "جرّب سؤالًا في التفسير أو الحديث أو الفقه أو التاريخ أو الأدب أو اللغة." :
                    "جرّب صياغة أخرى أو كلمات أقرب إلى ألفاظ الكتب.") }
        } else if response.plain {
            Hint(response.spent ? "انتهت حصة الصياغة اليوم. هذه مواضع من المكتبة تتصل بسؤالك." :
                    "تعذّرت الصياغة الذكية. وجدنا هذه المواضع في المكتبة الشاملة.")
        }
        if !response.kind.isEmpty && response.kind != "where" && !response.none {
            ToldAnswer(response: response, visit: visit)
        } else if !response.level.isEmpty && !response.none {
            FoundAnswer(response: response, visit: visit)
        } else {
            written(response)
        }
    }

    /// answers written from the passages: a page explained, compared or summed up, and the older answers kept on the device
    @ViewBuilder private func written(_ response: StudyReply) -> some View {
        if response.pages > 0 && !response.points.isEmpty {
            let count = Set(response.points.flatMap { $0.sources }).count
            HStack(spacing: 10) {
                Image(systemName: "checkmark.seal").font(.title2).foregroundColor(Ink.teal)
                VStack(alignment: .leading, spacing: 2) {
                    Text(count == 1 ? "شاهد من النص" : count == 2 ? "شاهدان من النص" : count < 11 ? "\(ar(count)) شواهد من النصوص" : "\(ar(count)) شاهدًا")
                        .font(.waqti(14, bold: true)).foregroundColor(Ink.teal)
                    Text("شمل البحث \(pagesCounted(response.pages)) من \(booksCounted(response.books))")
                        .font(.waqti(13)).foregroundColor(Ink.muted)
                }
                Spacer()
            }.tile(Ink.mist, radius: 18, padding: 12)
        }
        if !response.lead.isEmpty {
            Text.book(response.lead).font(.manuscript(23)).foregroundColor(Ink.text).lineSpacing(7).textSelection(.enabled)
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
        if !response.plain && !response.none && response.level.isEmpty {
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
            FlagAnswer(prompt: prompt, lead: response.lead.or(response.points.map(\.text).joined(separator: "\n")))
            if !response.follow.isEmpty { Heading(response.level.isEmpty ? "تعمّق في المسألة" : "مسائل قريبة") }
            ForEach(response.follow.indices, id: \.self) { index in
                let next = response.follow[index]
                // a matter beside this one is the title of another fatwa: it is asked on its own, without this answer before it
                RowAction(icon: "arrow.turn.down.left", title: next) {
                    follow(response.level.isEmpty ? prompt.follow(next, lead: response.lead) : StudyPrompt(text: next))
                }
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
        else if let link = cite.link { openURL(link) }
    }
}

/// Where the answer stands: four steps, those done and the one under way.
private struct AnswerSteps: View {
    let stage: StudyStage
    @State private var beat = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    private let titles = ["نفهم سؤالك", "نبحث في كتب المكتبة كلها", "نقرأ ما وجدنا", "نراجع الجواب على سؤالك"]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(titles.indices, id: \.self) { i in
                HStack(alignment: .top, spacing: 14) {
                    VStack(spacing: 0) {
                        ZStack {
                            if i < stage.step {
                                Circle().fill(Ink.gold)
                                Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundColor(Color(rgb: 0x3A2903))
                            } else {
                                Circle().stroke(i == stage.step ? Ink.teal : Ink.muted.opacity(0.3), lineWidth: 1.5)
                                if i == stage.step { Circle().fill(Ink.teal).frame(width: 11, height: 11).opacity(beat ? 1 : 0.35) }
                            }
                        }.frame(width: 26, height: 26)
                        if i < titles.count - 1 {
                            Rectangle().fill(i < stage.step ? Ink.gold.opacity(0.6) : Ink.muted.opacity(0.3)).frame(width: 1.5).frame(minHeight: 22, maxHeight: .infinity)
                        }
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(titles[i]).font(.waqti(16, bold: i == stage.step)).foregroundColor(i <= stage.step ? Ink.text : Ink.muted.opacity(0.75))
                        if i == stage.step, !stage.detail.isEmpty { Text(stage.detail).font(.waqti(13)).foregroundColor(Ink.muted).lineLimit(2) }
                    }.padding(.bottom, 18)
                }.fixedSize(horizontal: false, vertical: true)
            }
        }
        .onAppear { if !reduce { withAnimation(.easeInOut(duration: 0.76).repeatForever(autoreverses: true)) { beat = true } } else { beat = true } }
        .accessibilityElement(children: .ignore).accessibilityLabel(titles[min(stage.step, titles.count - 1)])
    }
}

/// The books' own words: the ruling and its source, its proof and detail, then each school from its own books. No sentence here is written by a machine.
private struct FoundAnswer: View {
    let response: StudyReply
    let visit: (Citation) -> Void
    @State private var school = 0
    @State private var showsAsker: Bool

    init(response: StudyReply, visit: @escaping (Citation) -> Void) {
        self.response = response
        self.visit = visit
        _showsAsker = State(initialValue: response.level != "sure")
    }

    private var sure: Bool { response.level == "sure" }
    private var searched: String {
        "النصوص منقولة من كتبها بلفظها." + (response.allBooks > 0 ? " وبُحث لك في \(booksNamed(response.allBooks)) و\(ar(response.allFatwas / 1000)) ألف فتوى." : "")
    }
    private var heading: String {
        if sure { return response.split ? "للعلماء في مسألتك أقوال" : "جواب مسألتك" }
        if response.level == "part" { return "جواب بعض ما سألت" }
        return response.level == "near" ? "أقرب جواب في الكتب" : "مسألة قريبة من مسألتك"
    }
    private func points(_ kind: String) -> [StudyPoint] { response.points.filter { $0.kind == kind && !$0.sources.isEmpty } }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let from = response.from, !response.lead.isEmpty { ruling(from) }
            else { Hint("لم نجد نصًّا في مسألتك بعينها، وهذه أقرب نصوص الكتب إليها.") }
            if !response.note.isEmpty {
                Label(response.note, systemImage: "info.circle").font(.waqti(15)).foregroundColor(Ink.text)
                    .frame(maxWidth: .infinity, alignment: .leading).tile(Ink.mist, radius: 18, padding: 14)
            }
            part("قول آخر في المسألة", points("other"))
            part("موضع ذكر الخلاف", points("dispute"))
            part("مواضع تكلم فيها العلماء", points("place"))
            part("تتمة الجواب", points("rest"))
            part("الدليل", points("proof"))
            part("تفصيل ينفعك", points("more"))
            schools(points("school"))
            part("من كتب أخرى", points("book"))
            part("للاستئناس: من الفتاوى المعاصرة", points("fatwa"))
            if response.pages > 0 {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.seal").foregroundColor(Ink.teal)
                    Text(searched).font(.waqti(13)).foregroundColor(Ink.muted)
                    Spacer(minLength: 0)
                }.tile(Ink.mist, radius: 18, padding: 12)
            }
            Hint("اختار الذكاء الاصطناعي هذه المواضع، ولم يكتب منها كلمة. ليست فتوى في حالك أنت، فاسأل أهل العلم فيما يخصك.")
        }
    }

    private func ruling(_ from: Citation) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 9) {
                Image(systemName: sure && !response.split ? "checkmark" : "book").font(.footnote.bold())
                    .foregroundColor(sure ? Color(rgb: 0x3A2903) : Ink.teal).frame(width: 27, height: 27)
                    .background(sure ? Ink.gold : Ink.mist, in: Circle())
                Text(heading)
                    .font(.waqti(15, bold: true)).foregroundColor(sure ? Ink.brass : Ink.teal)
            }
            if response.level == "part" {
                ForEach(response.parts.indices, id: \.self) { i in
                    Label(response.parts[i].ask, systemImage: response.parts[i].told ? "checkmark" : "minus")
                        .font(.waqti(14)).foregroundColor(response.parts[i].told ? Ink.text : Ink.muted)
                        .accessibilityValue(response.parts[i].told ? "أجاب عنه النص" : "لم يجب عنه النص")
                }
            } else if !sure {
                Text(response.level == "near" ? "لم نجد في الكتب مسألتك بكل تفاصيلها. قارن بين حالك وحال السائل." : "هذه ليست مسألتك نفسها. اقرأها للفائدة، ولا تأخذ منها حكمك.")
                    .font(.waqti(14)).foregroundColor(Ink.muted)
            } else if response.split {
                Text("هذا قول منها بلفظ كتابه، وبقية الأقوال تحته من كتبها.").font(.waqti(14)).foregroundColor(Ink.muted)
            }
            if !response.by.isEmpty { Text(response.by).font(.waqti(14)).foregroundColor(Ink.muted) }
            Text.book(response.lead).font(.manuscript(22)).foregroundColor(Ink.text).lineSpacing(8).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            Button { visit(from) } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(from.title).font(.waqti(14, bold: true)).foregroundColor(Ink.text)
                        if !from.house.isEmpty { Text(from.house.held).font(.waqti(13)).foregroundColor(Ink.brass) }
                        if !from.chapter.isEmpty { Text(from.chapter).font(.waqti(13)).foregroundColor(Ink.muted).lineLimit(1) }
                    }.multilineTextAlignment(.leading)
                    Spacer(minLength: 6)
                    Text(from.place.hasPrefix("ج") || from.place.hasPrefix("ص") ? "افتح الكتاب" : "اقرأها كاملة").font(.waqti(13, bold: true)).foregroundColor(Ink.teal)
                    Image(systemName: "chevron.forward").font(.caption).foregroundColor(Ink.teal)
                }.contentShape(Rectangle()).frame(minHeight: 40)
            }
            if response.asked.count > 24 {
                VStack(alignment: .leading, spacing: 5) {
                    Button { withAnimation(.easeInOut(duration: 0.22)) { showsAsker.toggle() } } label: {
                        HStack {
                            Text("سؤال صاحب الفتوى").font(.waqti(13, bold: true))
                            Spacer()
                            Image(systemName: "chevron.down").font(.caption).rotationEffect(.degrees(showsAsker ? 180 : 0))
                        }.foregroundColor(Ink.teal).contentShape(Rectangle())
                    }
                    if showsAsker { Text(response.asked).font(.waqti(15)).foregroundColor(Ink.muted).lineLimit(9).lineSpacing(4) }
                }.tile(Ink.mist, radius: 16, padding: 12)
            }
        }
        .tile(Ink.parchment, radius: 26, padding: 18)
        .overlay(RoundedRectangle(cornerRadius: 26).stroke(sure ? Ink.gold : Color.clear, lineWidth: 1.2))
    }

    @ViewBuilder private func part(_ title: String, _ list: [StudyPoint]) -> some View {
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Heading(title)
                ForEach(list.indices, id: \.self) { i in
                    ForEach(list[i].sources.indices, id: \.self) { j in CitationRow(cite: list[i].sources[j], visit: visit) }
                }
            }
        }
    }

    @ViewBuilder private func schools(_ list: [StudyPoint]) -> some View {
        if !list.isEmpty {
            let now = min(school, list.count - 1)
            VStack(alignment: .leading, spacing: 11) {
                Heading(list.count > 1 ? "أقوال المذاهب من كتبها" : "من كتب المذهب")
                HStack(spacing: 7) {
                    ForEach(list.indices, id: \.self) { i in
                        Button { withAnimation(.easeInOut(duration: 0.22)) { school = i } } label: {
                            Text(list[i].text.replacingOccurrences(of: "عند ", with: "")).font(.waqti(14, bold: true)).lineLimit(1).minimumScaleFactor(0.7)
                                .foregroundColor(i == now ? .white : Ink.teal).padding(.horizontal, 11).padding(.vertical, 9)
                                .frame(maxWidth: list.count > 2 ? .infinity : nil).background(i == now ? Ink.sea : Ink.mist, in: Capsule())
                        }.accessibilityAddTraits(i == now ? .isSelected : [])
                    }
                }
                ForEach(list[now].sources.indices, id: \.self) { j in CitationRow(cite: list[now].sources[j], visit: visit) }
            }
        }
    }
}

struct CitationRow: View {
    let cite: Citation
    let visit: (Citation) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !cite.quote.isEmpty {
                Text.book(cite.quote).font(.manuscript(21)).lineSpacing(7).textSelection(.enabled)
                    .foregroundColor(Ink.text).fixedSize(horizontal: false, vertical: true)
            }
            Button { visit(cite) } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(cite.source.held).font(.waqti(14, bold: true)).foregroundColor(Ink.brass)
                        if !cite.chapter.isEmpty { Text(cite.chapter).font(.waqti(13)).foregroundColor(Ink.muted).lineLimit(1) }
                        if !cite.via.isEmpty { Text("عن " + cite.via).font(.waqti(13)).foregroundColor(Ink.muted).lineLimit(1) }
                    }.multilineTextAlignment(.leading)
                    Spacer(minLength: 4)
                    if cite.opens {
                        Text(cite.here ? "في صفحتك" : cite.inLibrary ? "افتح" : "المصدر").font(.waqti(14, bold: true)).foregroundColor(Ink.teal)
                        Image(systemName: "chevron.forward").font(.caption)
                    }
                }.contentShape(Rectangle()).frame(minHeight: 38)
            }.disabled(!cite.opens)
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

/// A reader says that an answer is wrong. What two readers reported is looked for anew.
private struct FlagAnswer: View {
    @EnvironmentObject private var desk: StudyDesk
    let prompt: StudyPrompt
    let lead: String
    @State private var asking = false
    @State private var sent = false
    @State private var error = ""
    private let reasons = [("matter", "ليس جواب سؤالي"), ("wrong", "النص أو المصدر غير صحيح"), ("improper", "فيه ما لا يليق"), ("other", "سبب آخر")]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if sent {
                Label("وصلنا بلاغك عن هذا الجواب، شكرًا لك.", systemImage: "checkmark.circle").font(.waqti(14, bold: true)).foregroundColor(Ink.teal)
            } else {
                Button { asking = true } label: {
                    Label("أبلغ عن خطأ في هذا الجواب", systemImage: "flag").font(.waqti(14, bold: true)).foregroundColor(Ink.muted)
                        .frame(minHeight: 36).contentShape(Rectangle())
                }.accessibilityIdentifier("answer.flag")
            }
            InlineProblem(error)
        }
        .confirmationDialog("ما الخطأ في الجواب؟", isPresented: $asking, titleVisibility: .visible) {
            ForEach(reasons, id: \.0) { reason, name in
                Button(name) {
                    error = ""
                    Task {
                        do { try await desk.flag(prompt, reason: reason, lead: lead); sent = true }
                        catch { self.error = problem(error) }
                    }
                }
            }
            Button("إلغاء", role: .cancel) {}
        } message: { Text("يصلنا نص السؤال والجواب والسبب، ولا يصلنا اسمك.") }
    }
}
