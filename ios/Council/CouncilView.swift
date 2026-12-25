import SwiftUI

struct CouncilLine: View {
    @EnvironmentObject private var store: Store

    var body: some View {
        Button { store.push(.council) } label: {
            HStack(spacing: 14) {
                if let circle = store.circle {
                    Cover(book: circle.cover, width: 58)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("مجلس القراءة").font(.waqti(14, bold: true)).foregroundColor(Ink.honey)
                        Text(circle.title).font(.titleInk(20)).foregroundColor(.white).lineLimit(2)
                        Text(detail(circle)).font(.waqti(14)).foregroundColor(.white.opacity(0.87))
                    }
                } else {
                    Image(systemName: "person.3.fill").font(.title).foregroundColor(Ink.honey)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("مجلس القراءة").font(.titleInk(21)).foregroundColor(.white)
                        Text("كتاب واحد نقرؤه معًا").font(.waqti(15)).foregroundColor(.white.opacity(0.87))
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward").foregroundColor(Ink.honey)
            }.multilineTextAlignment(.leading).padding(16).frame(maxWidth: .infinity)
                .background(NightSky(words: NightSky.allWords, moon: nil)).clipShape(RoundedRectangle(cornerRadius: 22))
        }.buttonStyle(Pressed())
    }

    private func detail(_ c: Council) -> String {
        if !c.joined { return c.members > 0 ? "انضم إلى \(ar(c.members)) من القرّاء" : "تعرّف إلى خطة القراءة" }
        if c.complete { return "أتممت المجلس  ·  \(ar(c.points)) نقطة" }
        if let due = c.due { return due.name + " ينتظرك" }
        if let first = c.days.first, first.day > c.today { return "يبدأ " + Day.label(first.day) }
        return "أتممت وِرد اليوم"
    }
}

struct CouncilView: View {
    @EnvironmentObject private var store: Store
    @State private var showRules = false
    @State private var working = false
    @State private var leave = false
    @State private var share: ShareItem?
    @State private var error = ""
    @State private var job: Task<Void, Never>?

    var body: some View {
        PageScreen("مجلس القراءة", subtitle: "نقرأ معًا ونتبادل الفوائد") {
            RoundButton("info.circle", "كيف تُحسب النقاط؟", tint: .white, fill: .white.opacity(0.14)) { showRules = true }
        } content: {
            if !store.circleError.isEmpty {
                Retry(text: store.circleError) { run { await store.loadCouncil() } }
                if store.circle != nil { Hint("نعرض آخر خطة محفوظة. حدّث المجلس للتحقق من حالته.") }
            }
            if let circle = store.circle {
                CouncilBanner(circle: circle)
                if !circle.prompt.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("كلمة المجلس").font(.waqti(14, bold: true)).foregroundColor(Ink.brass)
                        Text(circle.prompt).font(.waqti(16)).lineSpacing(5).foregroundColor(Ink.text)
                    }.tile(Ink.parchment)
                }
                InlineProblem(error)
                if working { Loading("نحدّث مجلسك…") }
                if circle.joined {
                    membership(circle)
                } else {
                    welcome(circle)
                }
                schedule(circle)
                if !circle.board.isEmpty { Scoreboard(members: circle.board) }
                if !circle.next.str("title").isEmpty {
                    Hint("الكتاب القادم «\(circle.next.str("title"))»  ·  \(Day.label(circle.next.str("start")))", icon: "calendar")
                }
                if store.admin {
                    RowAction(icon: "slider.horizontal.3", title: "إدارة هذا المجلس") { store.push(.manageCouncil(circle.id)) }
                }
                if circle.joined {
                    Button("غادر المجلس", role: .destructive) { leave = true }
                        .font(.waqti(15, bold: true)).foregroundColor(Ink.error).disabled(working)
                }
            } else if !store.circleKnown && store.circleError.isEmpty {
                Loading("نفتح المجلس…")
            } else if store.circleError.isEmpty {
                Text("لا مجلس منعقدًا الآن").font(.titleInk(21)).foregroundColor(Ink.text)
                Text("حين تختار الإدارة كتابًا جديدًا يظهر هنا، ويُقسَّم أورادًا نقرؤها معًا.").font(.waqti(15)).foregroundColor(Ink.muted)
                HowWeRead()
                if store.admin {
                    ActionButton("اختر كتاب المجلس", "plus") { store.push(.adminPlan(nil)) }
                }
            }
            RowAction(icon: "bubble.left.and.bubble.right", title: "آراء القرّاء في الكتب") { store.push(.posts(nil)) }
        }
        .task { await store.loadCouncil() }
        .refreshable { await store.loadCouncil() }
        .onDisappear { job?.cancel(); job = nil; working = false }
        .sheet(isPresented: $showRules) { CouncilRules() }
        .sheet(item: $share) { ActivitySheet(item: $0) }
        .confirmationDialog("تُحذف نقاطك وفوائدك من هذا المجلس ولا يمكن استعادتها.", isPresented: $leave,
                            titleVisibility: .visible) {
            Button("غادر المجلس", role: .destructive) {
                if let id = store.circle?.id { changeMembership(id, join: false) }
            }
            Button("إلغاء", role: .cancel) {}
        }
    }

    @ViewBuilder private func welcome(_ c: Council) -> some View {
        if store.logged && !store.needsLogin {
            ActionButton("انضم إلى المجلس", "person.2.fill", tint: .gilded) {
                changeMembership(c.id, join: true)
            }.disabled(working)
            Hint("يظهر اسمك وفوائدك ونقاطك لأعضاء المجلس.", icon: "person.crop.circle")
        } else {
            ActionButton("سجّل الدخول للانضمام", "person.crop.circle") { store.push(.account) }
        }
    }

    @ViewBuilder private func membership(_ c: Council) -> some View {
        Facts([(ar(c.points), "نقاطك"), (c.rank == 0 ? "—" : ar(c.rank), "ترتيبك"),
               ("\(ar(c.done.count)) من \(ar(c.days.count))", "أورادك")]).tile(Ink.mist)
        if c.complete {
            VStack(spacing: 13) {
                Image(systemName: "checkmark.seal.fill").font(.largeTitle).foregroundColor(Ink.brass)
                Text("أتممت المجلس").font(.titleInk(26)).foregroundColor(Ink.text)
                ActionButton("شارك شهادة الإتمام", "rosette", tint: .gilded) {
                    share = .diploma(name: store.name, book: c.cover, days: c.days.count, points: c.points)
                }
            }.tile(Ink.parchment)
        } else if let day = c.due {
            VStack(alignment: .leading, spacing: 8) {
                Text(day.day == c.today ? "وِرد اليوم" : "وِرد بانتظارك")
                    .font(.waqti(14, bold: true)).foregroundColor(Ink.brass)
                Text("\(day.name)  ·  \(day.rangeText)").font(.titleInk(22)).foregroundColor(Ink.text)
                if c.book(store.catalog) != nil {
                    ActionButton(working ? "نجهّز الكتاب…" : "اقرأ الورد", "book.fill") {
                        run { try await store.readWard(day, in: c) }
                    }.disabled(working)
                } else {
                    Text("اقرأ من نسختك الورقية، ثم سجّل إتمام الورد.").font(.waqti(15)).foregroundColor(Ink.muted)
                    ActionButton("أتممت الورد", "checkmark.circle") {
                        run {
                            try await store.completeWard(c.id, day.id)
                            try Task.checkCancellation()
                            store.push(.ward(c.id, day.id))
                        }
                    }.disabled(working)
                }
            }.tile(Ink.parchment)
        } else if let next = c.firstOpen {
            Hint("يُفتح \(next.name) في \(Day.label(next.day, format: "EEEE d MMMM")).", icon: "calendar")
        }
    }

    private func schedule(_ c: Council) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Heading("مسار القراءة")
            ForEach(c.days) { day in
                let done = c.done.contains(day.id)
                let active = c.joined && c.due?.id == day.id
                Button {
                    if done { store.push(.ward(c.id, day.id)) }
                    else if active {
                        if c.book(store.catalog) == nil { store.show("اقرأ من نسختك وسجّل الإتمام من أعلى المجلس.") }
                        else { run { try await store.readWard(day, in: c) } }
                    }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: done ? "checkmark.circle.fill" : (active ? "book.fill" : "lock"))
                            .font(.title3).foregroundColor(active ? Ink.brass : done ? Ink.teal : Ink.muted)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(day.name).font(.waqti(16, bold: true)).foregroundColor(Ink.text)
                            Text(day.rangeText).font(.waqti(14)).foregroundColor(Ink.muted)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 5) {
                            Text(Day.label(day.day)).font(.waqti(14)).foregroundColor(Ink.muted)
                            if done {
                                HStack {
                                    if c.answered.contains(day.id) { Image(systemName: "checklist").accessibilityLabel("أجبت") }
                                    if c.wrote.contains(day.id) { Image(systemName: "pencil").accessibilityLabel("شاركت فائدة") }
                                    Text("سؤال وفوائد")
                                }.font(.waqti(13, bold: true)).foregroundColor(Ink.teal)
                            }
                        }
                    }.multilineTextAlignment(.leading).tile(active ? Ink.parchment : Ink.card, radius: 16, padding: 13)
                }.buttonStyle(Pressed()).disabled(working || (!done && !active))
            }
        }
    }

    private func run(_ operation: @escaping @MainActor () async throws -> Void) {
        guard !working else { return }
        working = true
        error = ""
        job = Task { @MainActor in
            defer { if !Task.isCancelled { working = false } }
            do { try await operation() }
            catch { if !Task.isCancelled { self.error = problem(error) } }
        }
    }

    private func changeMembership(_ id: String, join: Bool) {
        run {
            _ = try await store.authorized(join ? "majlis/join" : "majlis/leave", ["id": id])
            await store.loadCouncil()
            if !Task.isCancelled { store.show(join ? "أهلًا بك في المجلس" : "غادرت المجلس") }
        }
    }
}

private struct CouncilBanner: View {
    let circle: Council

    var body: some View {
        HStack(spacing: 12) {
            Hourglass(kind: 0, fraction: circle.together,
                      running: circle.joined && circle.due != nil && circle.together < 1)
                .frame(width: 94, height: 153)
                .accessibilityLabel("تقدّم المجلس \(ar(Int(circle.together * 100))) بالمئة")
            VStack(alignment: .leading, spacing: 8) {
                Text(circle.title).font(.titleInk(24)).foregroundColor(.white)
                if !circle.author.isEmpty { Text(circle.author).font(.waqti(15)).foregroundColor(Ink.honey) }
                if let first = circle.days.first, let last = circle.days.last {
                    Text(Day.label(first.day) + " — " + Day.label(last.day))
                        .font(.waqti(14)).foregroundColor(.white.opacity(0.86))
                }
                Text("\(ar(circle.days.count)) وِردًا" + (circle.members > 0 ? "   ·   \(ar(circle.members)) قارئًا" : ""))
                    .font(.waqti(14, bold: true)).foregroundColor(.white)
                if circle.members > 0 { Meter(fraction: circle.together) }
            }
            Spacer(minLength: 0)
        }.padding(16).background(NightSky(glowX: 0.76, words: NightSky.allWords, moon: nil)).clipShape(RoundedRectangle(cornerRadius: 25))
    }
}

struct Scoreboard: View {
    let members: [Participant]
    var title = "أهل المجلس"
    var showWards = true
    var body: some View {
        Heading(title)
        ForEach(members) { member in
            HStack(spacing: 12) {
                ZStack {
                    if member.id < 3 { Rosette().fill(Ink.leaf) }
                    else { Circle().fill(Ink.faint) }
                    Text(ar(member.id + 1)).font(.waqti(15, bold: true)).foregroundColor(member.id < 3 ? Ink.darkGold : Ink.text)
                }.frame(width: 39, height: 39)
                VStack(alignment: .leading, spacing: 1) {
                    Text(member.name + (member.me ? "  ·  أنت" : "")).font(.waqti(16, bold: true)).foregroundColor(Ink.text)
                    if showWards { Text("\(ar(member.wards)) وِرد").font(.waqti(13)).foregroundColor(Ink.muted) }
                }
                Spacer()
                Text("\(ar(member.points)) نقطة").font(.waqti(15, bold: true)).foregroundColor(Ink.teal)
            }.tile(member.me ? Ink.mist : Ink.canvas, radius: 17, padding: 9)
                .accessibilityElement(children: .combine)
        }
    }
}

private struct CouncilRules: View {
    private let rows = [
        ("قراءة وِرد", 10), ("إتمامه في يومه", 5), ("إجابة صحيحة", 10), ("محاولة الإجابة", 2),
        ("أول فائدة في الوِرد", 5), ("شكر تلقّيته", 1), ("إتمام جميع الأوراد", 50)
    ]

    var body: some View {
        Panel("كيف تُحسب النقاط؟") {
            ForEach(rows.indices, id: \.self) { i in
                HStack {
                    Text(rows[i].0).font(.waqti(16))
                    Spacer()
                    Text("+" + ar(rows[i].1)).font(.waqti(16, bold: true)).foregroundColor(Ink.brass)
                }.tile()
            }
            Hint("يفتح كل وِرد في يومه بعد إتمام ما قبله. يمكنك تدارك ما فاتك بالترتيب.")
        }
    }
}

/// Before a circle opens: what waits for the reader in it.
private struct HowWeRead: View {
    private let steps = [("كتاب واحد", "تختاره الإدارة، ويُقسَّم أورادًا قصيرة بأيامها."), ("وِردك كل يوم", "تقرؤه متى شئت من يومك، وتسجّل إتمامه."),
                         ("سؤال وفائدة", "تجيب عن سؤال الورد، وتكتب ما بقي معك، وتقرأ فوائد غيرك."), ("شهادة إتمام", "لمن ختم الكتاب مع المجلس.")]
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("كيف نقرأ معًا؟").font(.titleInk(19)).foregroundColor(Ink.text)
            ForEach(steps.indices, id: \.self) { i in
                HStack(alignment: .top, spacing: 14) {
                    Text(ar(i + 1)).font(.waqti(14, bold: true)).foregroundColor(Ink.brass)
                        .frame(width: 30, height: 30).overlay(Circle().stroke(Ink.gold, lineWidth: 1.2))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(steps[i].0).font(.waqti(16, bold: true)).foregroundColor(Ink.text)
                        Text(steps[i].1).font(.waqti(14)).foregroundColor(Ink.muted).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }.tile(radius: 24, padding: 18)
    }
}
