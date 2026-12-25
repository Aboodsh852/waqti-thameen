import SwiftUI

struct AccountGate: View {
    @EnvironmentObject private var store: Store
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Hint(store.needsLogin ? "انتهت جلستك. سجّل الدخول من جديد للمتابعة." : "ادخل بحسابك لتشارك القرّاء.", icon: "person.crop.circle")
            ActionButton("تسجيل الدخول", "person") { store.push(.account) }
        }
    }
}

struct PostsView: View {
    let book: Book?
    var body: some View {
        PageScreen("آراء القرّاء", subtitle: book?.shortTitle ?? "أحدث ما كتبه القرّاء") { PostsFeed(book: book) }
    }
}

private struct BookPost: Identifiable {
    let id: String
    let book: String
    let title: String
    let person: String
    let mine: Bool
    let stars: Int
    let text: String
    init(_ j: JSON) {
        id = j.str("id")
        book = j.str("book")
        title = j.str("title")
        person = j.str("name")
        mine = j.flag("mine")
        stars = j.int("stars").bounded(0...5)
        text = j.str("body")
    }
}

struct PostsFeed: View {
    @EnvironmentObject private var store: Store
    let book: Book?
    @State private var posts: [BookPost]?
    @State private var error = ""
    @State private var text = ""
    @State private var stars = 0
    @State private var flag: BookPost?
    @State private var busy = false

    var body: some View {
        Group {
            if !store.logged || store.needsLogin {
                AccountGate()
            } else {
                if let book { editor(book) }
                if !error.isEmpty {
                    Retry(text: error) { Task { await load() } }
                }
                if let posts {
                    Heading("آراء القرّاء", more: "تحديث") { Task { await load() } }
                    if posts.isEmpty { Hint("لا آراء منشورة بعد.", icon: "bubble.right") }
                    ForEach(posts) { post in row(post) }
                } else if error.isEmpty {
                    Loading("نقرأ الآراء…")
                }
            }
        }.task(id: store.owner) { await load() }
    }

    private func editor(_ book: Book) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Heading("ما رأيك في الكتاب؟")
            HStack(spacing: 4) {
                ForEach(1...5, id: \.self) { i in
                    Button { stars = stars == i ? 0 : i } label: {
                        Image(systemName: stars >= i ? "star.fill" : "star")
                            .font(.title2).foregroundColor(Ink.brass).frame(width: 42, height: 44)
                    }.accessibilityLabel("\(ar(i)) من خمس نجوم")
                }
            }.disabled(busy)
            InputArea(label: "اكتب رأيك ليقرأه الآخرون", value: $text, maxLength: 600).disabled(busy)
            ActionButton("انشر رأيك", "paperplane.fill") {
                let payload: JSON = ["book": book.id, "title": book.title.clipped(150),
                                     "body": text.trimmed, "stars": stars]
                Task { await load(action: "posts", data: payload) }
            }.disabled(busy || text.trimmed.count < 3)
        }
    }

    private func row(_ post: BookPost) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(post.person).font(.waqti(16, bold: true)).foregroundColor(Ink.teal)
                Spacer()
                RoundButton(post.mine ? "trash" : "flag", post.mine ? "احذف" : "أبلغ", tint: Ink.muted, fill: .clear) {
                    flag = post
                }.disabled(busy)
                    .confirmationDialog(post.mine ? "حذف رأيك؟" : "إبلاغ الإدارة وإخفاء المشاركة؟",
                                        isPresented: Binding(get: { flag?.id == post.id }, set: { if !$0 { flag = nil } }),
                                        titleVisibility: .visible) {
                        Button(post.mine ? "احذف" : "أبلغ وأخفِ", role: .destructive) {
                            Task { await load(action: post.mine ? "remove" : "report", data: ["id": post.id]) }
                        }
                        if !post.mine {
                            Button("احظر \(post.person)", role: .destructive) {
                                Task { await load(action: "block", data: ["post": post.id]) }
                            }
                        }
                        Button("إلغاء", role: .cancel) {}
                    }
            }
            if book == nil {
                if let source = store.find(post.book) {
                    Button { store.push(.book(source)) } label: {
                        Label(source.shortTitle, systemImage: "book").font(.waqti(15, bold: true))
                            .multilineTextAlignment(.leading).foregroundColor(Ink.teal)
                    }
                } else { Text(post.title).font(.waqti(15, bold: true)).foregroundColor(Ink.muted) }
            }
            if post.stars > 0 {
                HStack(spacing: 3) {
                    ForEach(1...5, id: \.self) { i in Image(systemName: i <= post.stars ? "star.fill" : "star") }
                }.font(.caption).foregroundColor(Ink.brass)
                    .accessibilityElement(children: .ignore).accessibilityLabel("\(ar(post.stars)) من خمس نجوم")
            }
            Text(post.text).font(.waqti(16)).lineSpacing(5).textSelection(.enabled).foregroundColor(Ink.text)
        }.tile()
    }

    private func load(action: String? = nil, data: JSON = [:]) async {
        guard store.logged, !busy else { return }
        error = ""
        busy = true
        defer { busy = false }
        do {
            if let action {
                _ = try await store.authorized(action, data)
                if action == "posts" { text = ""; stars = 0 }
            }
            let query = book.map { "?book=" + $0.id.urlValue } ?? ""
            let result = try await store.authorized("posts" + query)
            posts = result.rows("items").map(BookPost.init)
        } catch { self.error = problem(error) }
    }
}

/// Those whom the reader blocked, to lift it when they wish.
struct BlockedReaders: View {
    @EnvironmentObject private var store: Store
    @State private var list: [JSON]?
    @State private var error = ""
    @State private var busy = false

    var body: some View {
        PageScreen("المحظورون") {
            Hint("لا ترى ما يكتبه من حظرته، ولا يرى ما تكتب.")
            if !error.isEmpty { Retry(text: error) { Task { await load() } } }
            if let list {
                if list.isEmpty { Text("لم تحظر أحدًا.").font(.waqti(16)).foregroundColor(Ink.text) }
                ForEach(list.indices, id: \.self) { i in
                    HStack {
                        Text(list[i].str("name")).font(.waqti(16, bold: true)).foregroundColor(Ink.text)
                        Spacer()
                        Button("ارفع الحظر") { Task { await load(lifting: list[i].str("id")) } }
                            .font(.waqti(15, bold: true)).foregroundColor(Ink.teal).disabled(busy)
                    }.tile()
                }
            } else if error.isEmpty { Loading("نقرأ القائمة…") }
        }.task { await load() }
    }

    private func load(lifting id: String? = nil) async {
        guard store.logged, !busy else { return }
        busy = true
        error = ""
        defer { busy = false }
        do {
            if let id { _ = try await store.authorized("unblock", ["id": id]) }
            list = try await store.authorized("blocks").rows("items")
        } catch { self.error = problem(error) }
    }
}

struct DailyQuizView: View {
    @EnvironmentObject private var store: Store
    @State private var quiz: JSON?
    @State private var selected: Int?
    @State private var error = ""
    @State private var busy = false

    var body: some View {
        PageScreen("سؤال اليوم", subtitle: "محاولة واحدة في اليوم") {
            if !store.logged || store.needsLogin {
                AccountGate()
            } else {
                if !error.isEmpty { Retry(text: error) { Task { await load() } } }
                if let quiz {
                    let score = quiz.int("score", -1)
                    let right = quiz.int("correct", -1)
                    let answered = score >= 0
                    let board = quiz.rows("board").enumerated().map { i, j in
                        Participant(id: i, name: j.str("name"), points: j.int("points"), wards: 0, me: false)
                    }
                    Text(Day.label(quiz.str("day"), format: "EEEE d MMMM")).font(.waqti(15, bold: true))
                        .foregroundColor(Ink.brass)
                    AnswerChoices(question: quiz.str("question"), options: quiz.strings("options"),
                                  choice: answered ? selected ?? -1 : nil, correct: answered ? right : nil,
                                  busy: busy, pending: answered ? nil : selected) { selected = $0 }
                    if answered {
                        Hint(score > 0 ? "إجابة صحيحة! حصلت على \(ar(score)) نقاط." : "ظهرت الإجابة الصحيحة. غدًا سؤال جديد.",
                             icon: score > 0 ? "star.fill" : "sunrise")
                    } else {
                        ActionButton("تأكيد الإجابة", "checkmark.circle") {
                            if let selected { Task { await load(answer: selected) } }
                        }.disabled(selected == nil || busy)
                    }
                    if !board.isEmpty {
                        Scoreboard(members: board, title: "متصدّرو آخر سبعة أيام", showWards: false)
                    }
                } else if error.isEmpty { Loading("نجهّز السؤال…") }
            }
        }.task { await load() }.refreshable { await load() }
    }

    private func load(answer: Int? = nil) async {
        guard store.logged, !busy else { return }
        error = ""
        busy = true
        defer { busy = false }
        do {
            var body: JSON?
            if let answer, let quiz { body = ["day": quiz.str("day"), "answer": answer] }
            let result = try await store.authorized("quiz", body)
            if result.str("day") != quiz?.str("day") || answer == nil { selected = nil }
            quiz = result
        } catch { self.error = problem(error) }
    }
}
