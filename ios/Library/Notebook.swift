import SwiftUI
import UIKit

struct NotebookView: View {
    @EnvironmentObject private var store: Store
    let book: Book?
    @State private var search = ""
    @State private var color = 0
    @State private var share: ShareItem?

    private var quotes: [ReadingQuote] {
        guard let book else { return store.quotes }
        return store.quotes.filter { $0.book == book.id }.sorted {
            ($0.page, $0.paragraph, $0.start) < ($1.page, $1.paragraph, $1.start)
        }
    }

    private func visible(_ all: [ReadingQuote]) -> [ReadingQuote] {
        let term = search.folded
        return all.filter { quote in
            (color == 0 || quote.color + 1 == color) &&
                (term.isEmpty || "\(quote.text) \(quote.thought) \(quote.source)".folded.contains(term))
        }
    }

    var body: some View {
        let all = quotes
        let filtered = visible(all)
        PageScreen(book == nil ? "دفتر القراءة" : "دفتر الكتاب",
                   subtitle: book?.shortTitle ?? "مقتطفاتك وخواطرك في مكان واحد") {
            if let book {
                BookNote(book: book)
                MarkList(book: book) { page in store.open(book, at: Spot(page: page)) }
            } else {
                if !store.due.isEmpty {
                    RowAction(icon: "rectangle.stack.fill", title: "راجع ما اقتبست",
                              detail: "لديك \(ar(store.due.count)) للمراجعة اليوم", color: Ink.brass) { store.push(.review) }
                        .tile(Ink.parchment)
                }
                notebooks
            }
            if all.isEmpty {
                Hint("أثناء القراءة اضغط مطوّلًا ثم اسحب لتحدّد ما شئت، واختر لونًا فيبقى هنا مع مصدره.", icon: "highlighter")
            } else {
                Heading("المقتطفات  ·  \(ar(filtered.count))")
                QueryBar("ابحث في النص أو المصدر أو الخاطرة", query: $search)
                Choices(["الكل", "ذهبي", "فيروزي", "أخضر", "خوخي"], color) { color = $0 }
                if filtered.isEmpty {
                    Hint("لا توجد مقتطفات بهذه المواصفات.")
                    ActionButton("أظهر كل المقتطفات", "arrow.counterclockwise", tint: .secondary) { search = ""; color = 0 }
                }
                Rows(items: filtered) { item in QuoteRow(quote: item) }
            }
            if let book {
                if !all.isEmpty || !store.data.str("note-" + book.id).trimmed.isEmpty || !store.markers(book).isEmpty {
                    ActionButton("شارك دفتر هذا الكتاب", "square.and.arrow.up", tint: .secondary) {
                        share = .text(export(book, all))
                    }
                }
            } else if !filtered.isEmpty {
                ActionButton("شارك المقتطفات المعروضة", "square.and.arrow.up", tint: .secondary) {
                    share = .text(filtered.map(\.shareText).joined(separator: "\n\n────────\n\n"))
                }
            }
        }.sheet(item: $share) { ActivitySheet(item: $0) }
    }

    @ViewBuilder private var notebooks: some View {
        let ids = Set(store.quotes.map(\.book))
        let books = store.books.filter { ids.contains($0.id) || !store.markers($0).isEmpty || !store.data.str("note-" + $0.id).isEmpty }
        if !books.isEmpty {
            Heading("دفاتر الكتب")
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 16) {
                    ForEach(books) { b in
                        Button { store.push(.notebook(b)) } label: {
                            VStack(spacing: 7) {
                                Cover(book: b, width: 82)
                                Text(b.shortTitle).font(.waqti(14, bold: true)).lineLimit(2).foregroundColor(Ink.text)
                            }.frame(width: 105)
                        }.buttonStyle(Pressed())
                    }
                }.padding(6)
            }
        }
    }

    private func export(_ book: Book, _ quotes: [ReadingQuote]) -> String {
        var sections = [[book.title, book.author].filter { !$0.isEmpty }.joined(separator: "\n")]
        let note = store.data.str("note-" + book.id).trimmed
        if !note.isEmpty { sections.append(note) }
        for q in quotes {
            sections.append(["«\(q.text)»", q.source, q.thought].filter { !$0.isEmpty }.joined(separator: "\n"))
        }
        let marks = store.markers(book)
        if !marks.isEmpty { sections.append("الفواصل  ·  " + marks.map { ar($0 + 1) }.joined(separator: "، ")) }
        return sections.joined(separator: "\n\n")
    }
}

private struct BookNote: View {
    @EnvironmentObject private var store: Store
    let book: Book
    var place = ""
    @FocusState private var typing: Bool

    private var note: String { store.data.str("note-" + book.id) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Heading("ملاحظاتي")
            TextField("اكتب ما استوقفك في هذا الكتاب…", text: Binding(
                get: { note },
                set: { store.note(book, $0) }
            ), axis: .vertical)
            .lineLimit(3...12).field().focused($typing)
            HStack {
                if !place.isEmpty {
                    Chip("أدرج \(place)", icon: "bookmark") {
                        store.note(book, note + (note.isEmpty ? "" : "\n\n") + place + "  ·  ")
                        typing = true
                    }
                }
                Spacer()
                Text("\(ar(note.utf16.count)) / ٦٠٠٠").font(.waqti(13)).foregroundColor(Ink.muted)
                if typing { Button("تمّ") { typing = false }.font(.waqti(16, bold: true)) }
            }
        }
    }
}

private struct MarkList: View {
    @EnvironmentObject private var store: Store
    let book: Book
    let onOpen: (Int) -> Void
    var body: some View {
        let marks = store.markers(book)
        if !marks.isEmpty {
            Heading("فواصلي")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(marks, id: \.self) { page in
                        Chip(ar(page + 1), icon: "bookmark.fill") { onOpen(page) }
                            .contextMenu {
                                Button("احذف الفاصل", role: .destructive) { store.toggleMark(book, page: page) }
                            }
                    }
                }
            }
        }
    }
}

struct QuoteRow: View {
    @EnvironmentObject private var store: Store
    let quote: ReadingQuote
    var visit: (() -> Void)?
    @State private var share: ShareItem?
    @State private var edit = false
    @State private var remove = false
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .top, spacing: 11) {
                Capsule().fill(Ink.swatch(quote.color)).frame(width: 4)
                VStack(alignment: .leading, spacing: 6) {
                    Text(quote.text).font(.manuscript(21)).lineSpacing(6).foregroundColor(Ink.text)
                        .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    Text(quote.source).font(.waqti(14, bold: true)).foregroundColor(Ink.brass)
                }
            }.fixedSize(horizontal: false, vertical: true)
            if !quote.thought.isEmpty {
                Text(quote.thought).font(.waqti(15)).foregroundColor(Ink.muted).textSelection(.enabled)
            }
            Divider()
            HStack(spacing: 6) {
                Button("افتح موضعه") {
                    if let visit { visit() }
                    else if let book = store.find(quote.book) { store.open(book, at: quote.spot, mark: quote.text) }
                    else { store.show("لم يعد الكتاب متاحًا في المكتبة.") }
                }.font(.waqti(15, bold: true)).foregroundColor(Ink.teal)
                Spacer(minLength: 0)
                RoundButton("square.and.pencil", "خاطرتك") { edit = true }
                RoundButton("photo", "شارك بطاقة") {
                    share = .quote(text: quote.text, title: quote.title,
                                   detail: [quote.author, quote.place].filter { !$0.isEmpty }.joined(separator: "، "))
                }
                Menu {
                    Button { UIPasteboard.general.string = quote.shareText; copied = true } label: {
                        Label("انسخ مع المصدر", systemImage: "doc.on.doc")
                    }
                    Button { share = .text(quote.shareText) } label: {
                        Label("شارك مع خاطرتك", systemImage: "square.and.arrow.up")
                    }
                    Button(role: .destructive) { remove = true } label: {
                        Label("احذف المقتطف", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: copied ? "checkmark" : "ellipsis").frame(width: 44, height: 44)
                }.accessibilityLabel("خيارات المقتطف")
            }
        }
        .tile()
        .sheet(item: $share) { ActivitySheet(item: $0) }
        .sheet(isPresented: $edit) {
            Panel("خاطرتك") {
                Text(quote.text).font(.manuscript(20)).lineSpacing(6)
                Text(quote.source).font(.waqti(14, bold: true)).foregroundColor(Ink.brass)
                TextField("ماذا أضاف لك هذا المقتطف؟", text: Binding(
                    get: { store.quotes.first { $0.id == quote.id }?.thought ?? "" },
                    set: { store.thought(quote.id, text: $0) }
                ), axis: .vertical).lineLimit(4...10).field()
                Text("تُحفظ تلقائيًا حتى ٤٠٠ حرف.").font(.waqti(13)).foregroundColor(Ink.muted)
                ActionButton("تمّ", "checkmark") { edit = false }
            }.rtl()
        }
        .confirmationDialog("حذف المقتطف وخاطرتك وإزالة التظليل؟", isPresented: $remove, titleVisibility: .visible) {
            Button("احذف المقتطف", role: .destructive) { store.dropQuote(quote.id) }
            Button("إلغاء", role: .cancel) {}
        }
    }
}

struct ReaderNotebook: View {
    @EnvironmentObject private var store: Store
    @ObservedObject var reader: ReaderModel

    var body: some View {
        let book = reader.book
        let here = store.quotes.filter { $0.book == book.id && $0.page == reader.page }
        Panel("دفتر الكتاب") {
            BookNote(book: book, place: reader.place)
            MarkList(book: book) { page in reader.seek(Spot(page: page), store: store) }
            if !here.isEmpty {
                Heading("من هذه الصفحة")
                ForEach(here) { item in
                    QuoteRow(quote: item) { reader.seek(item.spot, store: store, mark: item.text) }
                }
            }
            ActionButton("افتح الدفتر كاملًا", "books.vertical", tint: .secondary) {
                reader.panel = nil
                store.push(.notebook(book))
            }
        }
    }
}
