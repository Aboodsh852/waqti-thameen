import SwiftUI

struct PassagePanel: View {
    @EnvironmentObject private var store: Store
    @ObservedObject var reader: ReaderModel
    let selection: PassageSelection
    @State private var level = 0
    @State private var category = -1
    @State private var share: ShareItem?
    @State private var ask = false
    @State private var hits: [PassageHit]?
    @State private var error = ""
    @State private var copied = false

    init(reader: ReaderModel, selection: PassageSelection) {
        self.reader = reader
        self.selection = selection
        _level = State(initialValue: selection.startWithWord ? 1 : 0)
    }

    private let labels = ["المعاجم", "التفسير", "كتب السنّة", "شروح الحديث", "الأدب", "كل المكتبة"]
    private let fields = [[30, 29], [3], [6], [7], [32, 34], []]
    private var range: NSRange {
        if level == 0 { return selection.range }
        return PassageTools.scope(selection.source, at: selection.range.location, level: level - 1)
    }
    private var text: String { thisPassage.text }
    private var whole: Bool {
        thisPassage.continuation.isEmpty && range.location == 0 && range.length == selection.source.utf16.count
    }
    private var source: String {
        [reader.book.title, reader.book.author, selection.leaf.place].filter { !$0.isEmpty }.joined(separator: "، ")
    }
    private var old: ReadingQuote? {
        store.quotes.first { q in
            q.book == reader.book.id && q.page == selection.spot.page &&
                q.paragraph == selection.paragraph && q.start == (whole ? -1 : range.location) &&
                q.end == (whole ? -1 : NSMaxRange(range))
        }
    }
    private var thisPassage: PassageSelection {
        level == 0 ? selection : PassageSelection(leaf: selection.leaf, paragraph: selection.paragraph, range: range)
    }

    var body: some View {
        if ask {
            StudyPanel(reader: reader, selection: thisPassage)
        } else {
            Panel("بين السطور") {
                Choices(["التحديد", "الكلمة", "الجملة", "الفقرة"], level) { value in
                    level = value
                    category = -1
                    copied = false
                }
                VStack(alignment: .leading, spacing: 9) {
                    Text(text).font(.manuscript(level == 1 ? 29 : 23)).lineSpacing(7).textSelection(.enabled)
                    Text(source).font(.waqti(13, bold: true)).foregroundColor(Ink.brass)
                }.tile(Ink.parchment)
                if text.utf16.count > 420 {
                    Hint("يحفظ الدفتر أول ٤٢٠ حرفًا. يمكنك نسخ التحديد كاملًا مع المصدر.")
                }
                highlights
                ActionButton("اسأل عن التحديد", "questionmark.bubble") { ask = true }.disabled(text.isEmpty)
                actions
                Heading(level == 1 ? "أين وردت هذه الكلمة؟" : "أين وردت هذه العبارة؟")
                Choices(labels, category) { category = $0 }
                if reader.book.local && category == -1 {
                    Hint("اختيار مجال للبحث يرسل كلمات من التحديد إلى المكتبة الشاملة.")
                }
                if category != -1 {
                    if let hits {
                        if hits.isEmpty { Hint("لم نجد العبارة هنا. جرّب مجالًا آخر أو كلمة أقصر.") }
                        ForEach(hits.indices, id: \.self) { i in
                            let hit = hits[i]
                            HitRow(hit: hit) {
                                if hit.book == reader.book.shamela {
                                    reader.seek(Spot(page: hit.page - 1), store: store, mark: hit.terms.first ?? text)
                                } else {
                                    reader.panel = nil
                                    store.open(hit.source(store.catalog), at: Spot(page: hit.page - 1), mark: hit.terms.first ?? text)
                                }
                            }
                        }
                    } else if error.isEmpty { Loading("نبحث في \(labels[category])…") }
                    InlineProblem(error)
                }
            }
            .task(id: category) { await search() }
            .sheet(item: $share) { ActivitySheet(item: $0) }
        }
    }

    private var highlights: some View {
        HStack {
            Text("ظلّل واحفظ").font(.waqti(15, bold: true))
            Spacer()
            ForEach(0..<3, id: \.self) { i in
                Button {
                    store.quote(reader.book, spot: selection.spot, place: selection.leaf.place,
                                text: text, color: i, start: whole ? -1 : range.location, end: whole ? -1 : NSMaxRange(range),
                                fragments: thisPassage.fragments)
                    Sensory.shared.tap()
                    reader.panel = nil
                    reader.chrome = false
                    store.show("حُفظ في مقتطفاتك")
                } label: {
                    Circle().fill(Ink.swatch(i)).frame(width: 34, height: 34)
                        .overlay { if old?.color == i { Image(systemName: "checkmark").foregroundColor(Ink.deep) } }
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel(["ذهبي", "فيروزي", "أخضر"][i])
                .disabled(text.isEmpty)
            }
        }
    }

    private var actions: some View {
        HStack {
            Spacer()
            RoundedTool(title: copied ? "نُسخ" : "انسخ", icon: copied ? "checkmark" : "doc.on.doc") {
                UIPasteboard.general.string = "\(text)\n[\(source)]"
                copied = true
            }
            Spacer()
            RoundedTool(title: "بطاقة", icon: "photo") {
                share = .quote(text: text, title: reader.book.shortTitle,
                               detail: [reader.book.author, selection.leaf.place].filter { !$0.isEmpty }.joined(separator: "، "))
            }
            Spacer()
            RoundedTool(title: "شارك", icon: "square.and.arrow.up") { share = .text("\(text)\n[\(source)]") }
            Spacer()
            if let old {
                RoundedTool(title: "أزل", icon: "trash", color: Ink.error) { store.dropQuote(old.id); reader.panel = nil }
                Spacer()
            }
        }
    }

    private func search() async {
        error = ""
        hits = nil
        guard fields.indices.contains(category) else { return }
        let term = Arabic.unvowel(text).split { !$0.isNumber && !$0.isLetter }.prefix(7).joined(separator: " ")
        do {
            let result = try await Shamela.shared.search(term, categories: fields[category])
            if !Task.isCancelled { hits = result.hits }
        } catch { if !Task.isCancelled { self.error = problem(error) } }
    }
}

struct RoundedTool: View {
    let title: String
    let icon: String
    var color = Ink.teal
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 18)).frame(width: 42, height: 42)
                    .background(color.opacity(0.10), in: Circle())
                Text(title).font(.waqti(13, bold: true))
            }.frame(minWidth: 44).foregroundColor(color)
        }.buttonStyle(Pressed())
    }
}
