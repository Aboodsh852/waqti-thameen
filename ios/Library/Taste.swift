import SwiftUI

/// What a reader told of his tastes: the halls he likes, what kind of reader he is (1 begins, 2 reads now and then, 3 reads always),
/// and which book suits him now (1 is done in days, 2 stays for weeks). Zero: not said. Android keeps the same keys and offers the same books (Taste.kt).
struct Taste: Equatable {
    var likes: Set<Int> = []
    var reader = 0
    var span = 0
    var told: Bool { !likes.isEmpty || reader > 0 || span > 0 }

    init(likes: Set<Int> = [], reader: Int = 0, span: Int = 0) {
        self.likes = likes
        self.reader = reader
        self.span = span
    }

    init(_ data: JSON) {
        likes = Set(data.str("taste-likes").split(separator: ",").compactMap { Int($0) }.filter { (0...7).contains($0) })
        reader = data.int("taste-reader").bounded(0...3)
        span = data.int("taste-span").bounded(0...2)
    }

    func write(_ data: inout JSON) {
        data["taste-likes"] = likes.sorted().map(String.init).joined(separator: ",")
        data["taste-reader"] = reader
        data["taste-span"] = span
        data["taste-asked"] = true
    }

    private static let byLevel = [[0, 0, 0], [0, 4, 9], [1, 0, 4], [3, 1, 0]]
    private static let byLength = [[0, 0, 0], [0, 3, 8], [5, 1, 0]]
    /// How far a book is from what he told: zero suits him wholly, and what reaches `far` does not suit him.
    func away(level: Int, minutes: Int) -> Int { Self.byLevel[reader][level - 1] + Self.byLength[span][Pick.length(minutes) - 1] }
    private static let far = 8

    /// A number from 0 to 999 that mixes books of equal worth. It changes with the turn, so the offers renew themselves.
    static func mix(_ id: Int, _ turn: Int) -> Int {
        var x = (id * 73_856_093 + turn * 19_349_663) & 0x7fff_ffff
        x = ((x ^ (x >> 13)) * 1_274_126_177) & 0x7fff_ffff
        return (x ^ (x >> 16)) % 1000
    }

    private struct Item {
        let pick: Pick, away: Int, order: Int
        static func before(_ a: Item, _ b: Item) -> Bool { a.order != b.order ? a.order < b.order : a.pick.number < b.pick.number }
    }

    /// What suits him from every hall he likes, one of each and then a second, then what suits him elsewhere, then the rest of his halls.
    func offers(from all: [Pick], turn: Int, count: Int, minutes: (Pick) -> Int) -> [Pick] {
        let items = all.map { p -> Item in
            let gap = away(level: p.level, minutes: minutes(p))
            return Item(pick: p, away: gap, order: gap * 1000 + Self.mix(p.number, turn) * 2)
        }
        func woven(_ list: [Item]) -> [Pick] {
            let rows = Dictionary(grouping: list) { $0.pick.hall }.values.map { $0.sorted(by: Item.before) }
            let longest = rows.map { $0.count }.max() ?? 0
            return (0..<longest).flatMap { i in rows.compactMap { $0[safe: i] }.sorted(by: Item.before).map { $0.pick } }
        }
        let mine = items.filter { likes.isEmpty || likes.contains($0.pick.hall) }
        let rest = items.filter { !likes.isEmpty && !likes.contains($0.pick.hall) }
        let near = woven(mine.filter { $0.away < Self.far }) + woven(rest.filter { $0.away < Self.far })
        return Array((near + woven(mine.filter { $0.away >= Self.far })).prefix(count))
    }

    /// Where the offers come from.
    var said: String {
        let names = likes.sorted().compactMap { Liking.all[safe: $0]?.title }
        if names.count == Liking.all.count { return "اخترناها من كل المجالات" }
        if names.count > 3 { return "اخترناها من \(ar(names.count)) مجالات تحبها" }
        if !names.isEmpty { return "اخترناها من " + names.joined(separator: "، و") }
        if reader > 0 { return ["كتب سهلة تبدأ بها", "كتب واضحة من القديم والحديث", "كتب متينة لمن اعتاد القراءة"][reader - 1] }
        return span == 1 ? "كتب تُختم في أيام" : "كتب تصحبك أسابيع"
    }

    static let readers = [("أبدأ الآن", "كتب سهلة قريبة العبارة", "leaf"), ("أقرأ بين حين وآخر", "كتب واضحة من القديم والحديث", "book"),
                          ("القراءة عادتي", "ومعها أمهات الكتب", "books.vertical")]
    static let spans = [("يُختم في أيام", 1), ("يصحبني أسابيع", 2), ("لا فرق", 0)]
}

/// A field as a reader is asked about it, in words nearer to him than the names of the halls. The order is that of the halls.
struct Liking {
    let title: String, line: String, icon: String
    static let all = [
        Liking(title: "القرآن", line: "تفسيره وعلومه", icon: "book"), Liking(title: "الحديث", line: "كلام النبي ﷺ وشروحه", icon: "quote.opening"),
        Liking(title: "السيرة والتاريخ", line: "سِيَر الناس وأخبارهم", icon: "safari"), Liking(title: "تزكية النفس", line: "ما يليّن القلب ويهذّبه", icon: "leaf"),
        Liking(title: "الأدب واللغة", line: "قصص وحِكَم وشعر", icon: "pencil.tip"), Liking(title: "الفقه", line: "أحكام العبادة والحياة", icon: "scroll"),
        Liking(title: "العقيدة", line: "أصول الإيمان", icon: "checkmark.seal"), Liking(title: "فكر ومعارف", line: "حضارة وعلوم ورحلات", icon: "globe")
    ]
}

/// A book offered to this reader.
struct Offer: Identifiable {
    let pick: Pick, book: Book
    var id: Int { pick.number }
}

extension Store {
    var taste: Taste { Taste(data) }
    func tell(_ taste: Taste) { edit { taste.write(&$0) } }

    /// After signing in, once the shelf of the account is here: what he said before goes with him, and whoever was never asked is asked once.
    func welcome(_ said: Taste) {
        guard !taste.told, !data.flag("taste-asked") else { return }
        if said.told { tell(said) } else {
            set("taste-asked", true)
            push(.tastes)
        }
    }

    /// Books that he has not opened yet. They stay three days, so that they do not change before he has chosen.
    func offers(_ count: Int = 8) -> [Offer] {
        var books = [Int: Book]()
        let new = Pick.all.filter { p in
            guard let book = catalog.book(p.number), !done(book), progress(book) == 0 else { return false }
            books[p.number] = book
            return true
        }
        let turn = max(0, Day.distance("1970-01-01", day)) / 3
        return taste.offers(from: new, turn: turn, count: count) { Pick.minutes(pages: books[$0.number]?.length ?? 0) }
            .compactMap { p in books[p.number].map { Offer(pick: p, book: $0) } }
    }
}

/// «كتب تناسبك» on the first page. Who was never asked finds an invitation in its place, but a new reader has «من أين تبدأ؟».
struct ForYou: View {
    @EnvironmentObject private var store: Store
    @ScaledMetric(relativeTo: .body) private var high: CGFloat = 140
    let first: Bool

    var body: some View {
        if store.ready {
            if store.taste.told { offers } else if !first { TasteLine() }
        }
    }

    @ViewBuilder private var offers: some View {
        let list = store.offers()
        if let top = list.first {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Heading("كتب تناسبك", more: "غيّر ميولك") { store.push(.tastes) }
                    Text(store.taste.said).font(.waqti(14)).foregroundColor(Ink.muted)
                }
                if first { FirstBook(book: top.book, line: top.pick.line) }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(list.dropFirst(first ? 1 : 0)) { Suggested(pick: $0.pick, book: $0.book, high: min(high, 210)) }
                        Button { store.push(.choose) } label: {
                            VStack(spacing: 10) {
                                Image(systemName: "dice").font(.system(size: 24)).accessibilityHidden(true)
                                Text("اختر لي كتابًا").font(.waqti(14, bold: true)).multilineTextAlignment(.center)
                            }
                            .foregroundColor(Ink.teal).padding(12).frame(width: 122, height: min(high, 210))
                            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Ink.faint, lineWidth: 1.2))
                        }.buttonStyle(Pressed())
                    }.padding(.horizontal, 20)
                }.padding(.horizontal, -20)
            }
        }
    }
}

private struct Suggested: View {
    @EnvironmentObject private var store: Store
    let pick: Pick
    let book: Book
    let high: CGFloat

    var body: some View {
        Button { store.push(.book(book)) } label: {
            HStack(spacing: 14) {
                Cover(book: book, width: 72)
                VStack(alignment: .leading, spacing: 3) {
                    Text(book.shortTitle).font(.titleInk(18)).foregroundColor(Ink.text).lineLimit(2)
                    Text(pick.line).font(.waqti(13)).foregroundColor(Ink.muted).lineLimit(2)
                    Spacer(minLength: 0)
                    HStack(spacing: 5) {
                        Image(systemName: "hourglass").font(.system(size: 11, weight: .semibold))
                        Text("تختمه في " + Pick.daysText(Pick.days(Pick.minutes(pages: book.length), goal: store.goal))).font(.waqti(13, bold: true)).lineLimit(1).minimumScaleFactor(0.8)
                    }.foregroundColor(Ink.brass)
                }
                .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(13).frame(width: 286, height: high)
            .background(Ink.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(Pressed()).accessibilityElement(children: .combine)
    }
}

struct TasteLine: View {
    @EnvironmentObject private var store: Store
    var body: some View {
        ChooseLine(title: "ماذا تحب أن تقرأ؟", line: "سؤالان قصيران، ثم كتب تناسبك هنا", name: "taste.open") { store.push(.tastes) }
    }
}
