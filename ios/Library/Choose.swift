import SwiftUI

/// A chosen book: its hall, its level from easy (1) to dense (3), and a line that describes it. The list is picks.tsv, the same on Android.
struct Pick: Equatable {
    let number: Int
    let hall: Int
    let level: Int
    let line: String

    static func parse(_ text: String) -> [Pick] {
        text.split(whereSeparator: \.isNewline).compactMap { row in
            let f = row.split(separator: "\t", omittingEmptySubsequences: false)
            guard f.count == 4, let n = Int(f[0]), let hall = Int(f[1]), let level = Int(f[2]) else { return nil }
            return Pick(number: n, hall: hall, level: level.bounded(1...3), line: String(f[3]))
        }
    }
    static let all = parse(Assets.text("picks", "tsv"))
    static let lengths = ["أي طول", "قصير", "متوسط", "طويل"]

    /// Minutes at the usual pace, or at the reader's own pace in that book once it is known.
    static func minutes(pages: Int, pace: Int = 0) -> Int { max(1, pages * (pace > 0 ? pace : 75) / 60) }
    /// 1 up to two hours and a half, 2 up to five, 3 beyond.
    static func length(_ minutes: Int) -> Int { minutes <= 150 ? 1 : minutes <= 300 ? 2 : 3 }
    static func days(_ minutes: Int, goal: Int) -> Int { (minutes + goal - 1) / max(1, goal) }
    /// 0 when the length of the book is not known.
    static func length(of book: Book) -> Int { book.volumes > 1 ? 3 : book.length == 0 ? 0 : length(minutes(pages: book.length)) }
    static func daysText(_ n: Int) -> String { counted(n, one: "يوم واحد", two: "يومين", few: "أيام", many: unit(n, "أيام", "يومًا", "يوم")) }

    /// The same order all day, another one tomorrow.
    static func shuffled<T>(_ list: [T], seed: Int) -> [T] {
        var state = UInt64(truncatingIfNeeded: seed) &* 6364136223846793005 &+ 1442695040888963407
        var out = list
        for i in out.indices.reversed() where i > 0 {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            out.swapAt(i, Int((state >> 33) % UInt64(i + 1)))
        }
        return out
    }
}

/// Two questions, then one book and not a long list.
struct ChooseView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var hall = -1
    @State private var length = 0
    @State private var turn = 0
    private var seed: Int { max(0, Day.distance("1970-01-01", store.day)) }

    private var found: [(pick: Pick, book: Book)] {
        let list = Pick.all.compactMap { p in store.catalog.book(p.number).map { (pick: p, book: $0) } }
            .filter { (hall < 0 || $0.pick.hall == hall) && (length == 0 || Pick.length(of: $0.book) == length) && !store.done($0.book) }
        let taste = store.taste, level = length == 0 ? taste : Taste(reader: taste.reader)
        // what the reader has not opened yet comes first, then what suits the tastes that he told
        func gap(_ item: (pick: Pick, book: Book)) -> Int {
            (store.progress(item.book) > 0 ? 100 : 0) + (hall < 0 && !taste.likes.isEmpty && !taste.likes.contains(item.pick.hall) ? 20 : 0)
                + level.away(level: item.pick.level, minutes: Pick.minutes(pages: item.book.length))
        }
        return Pick.shuffled(list, seed: seed).enumerated().map { (at: $0.offset, gap: gap($0.element), item: $0.element) }
            .sorted { $0.gap != $1.gap ? $0.gap < $1.gap : $0.at < $1.at }.map { $0.item }
    }

    var body: some View {
        let list = found
        PageScreen("اختر لي كتابًا", subtitle: "قل لنا ما تحب وكم يطول، ونقترح كتابًا واحدًا") {
            Text("ماذا تحب أن تقرأ؟").font(.waqti(15)).foregroundColor(Ink.muted)
            Choices(["أي مجال"] + store.catalog.directory.halls.map(\.title), hall + 1) { hall = $0 - 1; turn = 0 }
            Text("كم يطول؟").font(.waqti(15)).foregroundColor(Ink.muted)
            Choices(Pick.lengths, length) { length = $0; turn = 0 }
            if !store.ready { Loading("نفتح المكتبة…") }
            else if list.isEmpty {
                Hint("ليس في المختارات كتاب بهذا الطول في هذا المجال.")
                ActionButton("أي طول", "arrow.counterclockwise", tint: .secondary) { length = 0; turn = 0 }
            } else {
                let item = list[turn % list.count]
                Proposal(pick: item.pick, book: item.book, other: list.count < 2 ? nil : {
                    withAnimation(.easeInOut(duration: 0.32)) { turn += 1 }
                }).id(item.book.id)
                    .transition(reduce ? .opacity : .asymmetric(insertion: .opacity.combined(with: .offset(x: -26)), removal: .opacity))
            }
            RowAction(icon: "books.vertical", title: "تصفّح المكتبة كلها", detail: store.ready ? booksNamed(store.catalog.books.count) : "") {
                store.select(.library)
            }
        }
    }
}

private struct Proposal: View {
    @EnvironmentObject private var store: Store
    let pick: Pick
    let book: Book
    let other: (() -> Void)?

    var body: some View {
        let minutes = Pick.minutes(pages: book.length, pace: store.pace(book))
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        VStack(spacing: 9) {
            Button { store.push(.book(book)) } label: { Cover(book: book, width: 112).shadow(color: .black.opacity(0.2), radius: 12, y: 7) }
                .buttonStyle(Pressed()).padding(.bottom, 10)
            Text(book.shortTitle).font(.titleInk(25)).foregroundColor(Ink.text)
            Text(book.author).font(.waqti(15)).foregroundColor(Ink.muted)
            Text(pick.line).font(.manuscript(20)).lineSpacing(5).foregroundColor(Ink.text).padding(.vertical, 3)
            Label("بوِردك تختمه في " + Pick.daysText(Pick.days(minutes, goal: store.goal)), systemImage: "hourglass")
                .font(.waqti(14, bold: true)).foregroundColor(Ink.teal)
                .padding(.horizontal, 15).padding(.vertical, 9).background(Ink.mist, in: Capsule())
            Text("\(pagesNamed(book.length))، نحو \(roughly(minutes))").font(.waqti(14)).foregroundColor(Ink.muted)
            HStack(spacing: 10) {
                ActionButton(store.progress(book) > 0 ? "أكمل القراءة" : "ابدأ القراءة", "book") { store.open(book) }
                if let other {
                    RoundButton("arrow.clockwise", "اقترح غيره", size: 50, action: other).accessibilityIdentifier("choose.another")
                }
                RoundButton(store.saved(book) ? "bookmark.fill" : "bookmark", store.saved(book) ? "محفوظ" : "احفظه لوقت آخر",
                            tint: store.saved(book) ? Ink.gold : Ink.teal, size: 50) { store.save(book) }
            }.padding(.top, 9)
        }
        .multilineTextAlignment(.center).padding(.horizontal, 18).padding(.vertical, 24).frame(maxWidth: .infinity)
        .background(Ink.parchment, in: shape).overlay(shape.stroke(Ink.gold.opacity(0.25)))
    }
}

/// The way in: three covers and a line.
struct ChooseLine: View {
    @EnvironmentObject private var store: Store
    var title = "اختر لي كتابًا"
    var line = "سؤالان، ثم كتاب يناسب وقتك"
    var name = "choose.open"
    var action: (() -> Void)?
    var body: some View {
        let seed = max(0, Day.distance("1970-01-01", store.day))
        let covers = Array(Pick.shuffled(Pick.all, seed: seed).compactMap { store.catalog.book($0.number) }.prefix(3))
        Button { if let action { action() } else { store.push(.choose) } } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.titleInk(21)).foregroundColor(.white)
                    Text(line).font(.waqti(14)).foregroundColor(.white.opacity(0.88)).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                ZStack {
                    ForEach(covers.indices, id: \.self) { i in
                        Cover(book: covers[i], width: 41).rotationEffect(.degrees(Double(i - 1) * -9))
                            .offset(x: CGFloat(i - 1) * -21, y: i == 1 ? 0 : 4)
                    }
                }.frame(width: 90, height: 66).accessibilityHidden(true)
                Image(systemName: "chevron.forward").foregroundColor(Ink.honey)
            }
            .padding(.horizontal, 17).padding(.vertical, 13).frame(minHeight: 88)
            .background(NightSky(horizon: 0.84, glowX: 0.3, style: store.sky, words: NightSky.allWords, moon: nil))
            .clipShape(RoundedRectangle(cornerRadius: 24))
        }.buttonStyle(Pressed()).accessibilityIdentifier(name)
    }
}
