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
        _ask = State(initialValue: selection.asks)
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
        store.matchingQuote(reader.book, spot: selection.spot, start: whole ? -1 : range.location,
                            end: whole ? -1 : NSMaxRange(range), text: text)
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
                if text.utf16.count > ReadingQuote.limit {
                    Hint("يحفظ الدفتر أول ٢٠٠٠ حرف. يمكنك نسخ التحديد كاملًا مع المصدر.")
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
            ForEach(0..<4, id: \.self) { i in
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
                .accessibilityLabel(["ذهبي", "فيروزي", "أخضر", "مشمشي"][i])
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

/// What is done with the words that the finger has chosen: a colour highlights and keeps them, and the tools are under it.
struct PickBar: View {
    @EnvironmentObject private var store: Store
    @ObservedObject var reader: ReaderModel
    let selection: PassageSelection
    let share: (ShareItem) -> Void

    private var old: [ReadingQuote] { store.quotes(under: selection, in: reader.book) }
    private var place: String { [reader.book.author, selection.leaf.place].filter { !$0.isEmpty }.joined(separator: "، ") }

    var body: some View {
        let marked = old
        VStack(spacing: 9) {
            HStack(spacing: 5) {
                Text("ظلّل").font(.waqti(14, bold: true)).foregroundColor(.white).padding(.leading, 4)
                ForEach(0..<4, id: \.self) { i in
                    Button { highlight(i) } label: {
                        Circle().fill(Ink.swatch(i)).frame(width: 30, height: 30)
                            .overlay { if marked.contains(where: { $0.color == i }) { Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundColor(Ink.deep) } }
                            .frame(width: 42, height: 42).contentShape(Rectangle())
                    }.buttonStyle(Pressed()).accessibilityLabel("ظلّل ب" + ["الذهبي", "الفيروزي", "الأخضر", "المشمشي"][i])
                        .accessibilityIdentifier("pick.color.\(i)")
                }
                Spacer(minLength: 0)
                RoundButton("xmark", "ألغِ التحديد", tint: .white.opacity(0.8), fill: .clear, size: 36) { reader.dropPick() }
            }
            HStack(spacing: 0) {
                tool("انسخ", "doc.on.doc") {
                    UIPasteboard.general.string = "\(selection.text)\n[\([reader.book.title, place].filter { !$0.isEmpty }.joined(separator: "، "))]"
                    store.show("نُسخ النص ومصدره")
                    reader.dropPick()
                }
                tool("بطاقة", "photo") {
                    share(.quote(text: selection.text, title: reader.book.shortTitle, detail: place))
                    reader.dropPick()
                }
                tool("اسأل", "questionmark.bubble", tint: Ink.honey) {
                    var asked = selection
                    asked.asks = true
                    reader.dropPick()
                    reader.panel = .selected(asked)
                }
                tool("معنى وبحث", "magnifyingglass") {
                    var word = selection
                    word.startWithWord = !selection.text.contains(" ")
                    reader.dropPick()
                    reader.panel = .selected(word)
                }
                if !marked.isEmpty {
                    tool("أزل", "trash", tint: Color(rgb: 0xFFB4A6)) {
                        // A highlight with a thought written about it goes only when it is chosen alone.
                        for quote in marked where marked.count == 1 || quote.thought.trimmed.isEmpty { store.dropQuote(quote.id) }
                        reader.dropPick()
                    }
                }
            }
            if reader.pickFar, let more = reader.goOn {
                Button(action: more) {
                    Label("أكمل التحديد في الصفحة التالية", systemImage: "chevron.forward").font(.waqti(13, bold: true)).foregroundColor(Ink.honey)
                        .frame(maxWidth: .infinity, minHeight: 40).background(.white.opacity(0.10), in: Capsule())
                }.buttonStyle(Pressed()).accessibilityIdentifier("pick.more")
            }
        }
        .padding(.horizontal, 13).padding(.vertical, 11)
        .background(Ink.deep, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: .black.opacity(0.28), radius: 18, y: 6)
        .frame(maxWidth: 460).padding(.horizontal, 14)
        .accessibilityElement(children: .contain).accessibilityIdentifier("pick.bar")
    }

    private func highlight(_ color: Int) {
        let whole = selection.continuation.isEmpty && selection.range.location == 0 && selection.range.length == selection.source.utf16.count
        let id = store.quote(reader.book, spot: selection.spot, place: selection.leaf.place, text: selection.text, color: color,
                             start: whole ? -1 : selection.range.location, end: whole ? -1 : NSMaxRange(selection.range),
                             fragments: selection.fragments)
        guard !id.isEmpty else { return }
        Sensory.shared.tap()
        reader.dropPick()
        store.show(selection.text.utf16.count > ReadingQuote.limit ? "حُفظ أول ٢٠٠٠ حرف في مقتطفاتك" : "حُفظ في مقتطفاتك")
    }

    private func tool(_ title: String, _ icon: String, tint: Color = .white, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon).font(.system(size: 17)).frame(height: 22)
                Text(title).font(.waqti(12)).lineLimit(1).minimumScaleFactor(0.7)
            }.foregroundColor(tint).frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(Pressed())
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
