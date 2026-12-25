import SwiftUI
import PDFKit

struct StudyPanel: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var desk: StudyDesk
    @ObservedObject var reader: ReaderModel
    var selection: PassageSelection? = nil
    @State private var text = ""
    @State private var stack: [StudyPrompt] = []
    @State private var pending: StudyPrompt?
    @State private var localText: String?
    @State private var approvedPage: Int?

    private var page: Int { selection?.spot.page ?? reader.page }
    private var place: String { selection?.leaf.place ?? reader.place }
    private var selected: String { selection?.text ?? "" }
    private var modes: [StudyMode] { [.explain, .compare, .words, .people, .hadith, .summary, .quiz] }

    var body: some View {
        Panel(stack.isEmpty ? "اسأل عن النص" : "جواب من الكتب") {
            if let prompt = stack.last {
                Button {
                    if !stack.isEmpty { stack.removeLast() }
                } label: {
                    Label(stack.count == 1 ? "عُد إلى الأدوات" : "السؤال السابق", systemImage: "chevron.backward")
                        .font(.waqti(15, bold: true))
                }.foregroundColor(Ink.teal)
                StudyResponse(prompt: prompt, localApproved: approvedPage == prompt.page, open: visit, follow: show).id(prompt)
            } else {
                Text([reader.book.shortTitle, place].filter { !$0.isEmpty }.joined(separator: "، "))
                    .font(.waqti(15, bold: true)).foregroundColor(Ink.muted)
                if !selected.isEmpty {
                    Text(selected.upTo(150)).font(.manuscript(21)).lineSpacing(7).lineLimit(8).tile(Ink.parchment)
                }
                if reader.book.local && localText == nil {
                    Loading("نقرأ نص الصفحة على الجهاز…")
                } else if reader.book.local && (localText ?? "").trimmed.isEmpty {
                    Hint("لم نعثر على نص قابل للقراءة في هذه الصفحة. يمكنك أن تبحث في الكتب بسؤال تكتبه بنفسك.")
                    ActionButton("اسأل الكتب", "books.vertical") {
                        reader.panel = nil
                        store.push(.askBook(nil))
                    }
                } else {
                    QueryAllowance()
                    QuestionField(text: $text, hint: selected.isEmpty ? "اسأل عن هذه الصفحة…" : "اسأل عن التحديد…") {
                        show(make(.page, question: text.trimmed))
                    }
                    tools
                    if reader.book.local {
                        Hint("قبل إرسال أي نص من ملفك سنعرض عليك ما سيُشارك مع خدمة الأسئلة.")
                    }
                }
            }
        }
        .id(stack.count)
        .task { await desk.count() }
        .task(id: page) { readText() }
        .sheet(isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } })) {
            if let prompt = pending {
                StudyConsent(prompt: prompt, continuing: true) {
                    approvedPage = prompt.page
                    pending = nil
                    stack.append(prompt)
                } cancel: { pending = nil }
            }
        }
    }

    private var tools: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 133), spacing: 10)], spacing: 10) {
            ForEach(modes) { mode in
                Button { show(make(mode)) } label: {
                    HStack(spacing: 10) {
                        Image(systemName: mode.icon).foregroundColor(mode == .explain ? Ink.honey : Ink.teal)
                        Text(mode.label).font(.waqti(15, bold: true)).multilineTextAlignment(.leading)
                            .foregroundColor(mode == .explain ? .white : Ink.text)
                    }.padding(.horizontal, 11).frame(maxWidth: .infinity, minHeight: 70, alignment: .leading)
                        .background(mode == .explain ? Ink.sea : Ink.card, in: RoundedRectangle(cornerRadius: 17))
                }.buttonStyle(Pressed())
            }
        }
    }

    private func readText() {
        guard reader.book.local else { return }
        if reader.book.pdf {
            localText = (reader.document?.page(at: page)?.string ?? "").or(selected).trimmed
        } else {
            localText = selection?.leaf.text ?? reader.leaf?.text ?? ""
        }
    }

    private func make(_ mode: StudyMode, question: String = "") -> StudyPrompt {
        StudyPrompt(text: question, mode: mode, book: reader.book, page: page, pick: selected, pageText: localText ?? "").bounded
    }

    private func show(_ prompt: StudyPrompt) {
        if prompt.local && approvedPage != prompt.page && desk.cached(prompt) == nil { pending = prompt }
        else { stack.append(prompt) }
    }

    private func visit(_ request: ReadingRequest) {
        if request.book.id == reader.book.id {
            reader.seek(request.spot ?? reader.spot, store: store, mark: request.mark)
        } else {
            reader.panel = nil
            store.open(request.book, at: request.spot, mark: request.mark)
        }
    }
}

struct StudyConsent: View {
    let prompt: StudyPrompt
    let continuing: Bool
    let approve: () -> Void
    let cancel: () -> Void

    var body: some View {
        Panel("مراجعة ما سيُرسل") {
            Text("ستشارك مع خدمة الأسئلة عنوان الكتاب ومؤلفه ونصّ السؤال والمقتطفات المعروضة هنا.")
                .font(.waqti(16)).foregroundColor(Ink.text)
            Text([prompt.book?.title ?? "", prompt.book?.author ?? ""].filter { !$0.isEmpty }.joined(separator: "، "))
                .font(.waqti(14, bold: true)).foregroundColor(Ink.muted)
            Text(prompt.title).font(.waqti(16, bold: true)).foregroundColor(Ink.teal)
            DisclosureGroup("النص المرسل") {
                Text(prompt.body.str("text")).font(.manuscript(19)).lineSpacing(6)
                if !prompt.pick.isEmpty { Text(prompt.body.str("pick")).font(.manuscript(19)).tile(Ink.parchment) }
                if !prompt.before.isEmpty { Text(prompt.body.str("before")).font(.waqti(15)) }
            }
            Hint(continuing ? "تبقى الموافقة لهذه الصفحة حتى إغلاق نافذة الأسئلة. تجنّب مشاركة أي معلومات حسّاسة." :
                    "تسري الموافقة على هذا السؤال فقط. تجنّب مشاركة أي معلومات حسّاسة.")
            ActionButton("أرسل السؤال مع النص", "arrow.up.circle", action: approve)
            ActionButton("إلغاء", tint: .secondary, action: cancel)
        }.rtl()
    }
}
