import SwiftUI
import PDFKit

private struct ScanProgress: Sendable {
    let matches: [BookMatch]
    let scanned: Int
    let total: Int
    let more: Bool
}

private enum BookScanner {
    static func scan(book: Book, owner: String, texts: [String], key: String, vowels: Bool, limit: Int,
                     update: @escaping @MainActor (ScanProgress) -> Void) async throws {
        let ids: [Int]
        var pdf: PDFDocument?
        if book.shamela > 0 {
            ids = await Shamela.shared.available(book.shamela)
        } else if book.pdf {
            let url = try LibraryFiles.url(owner: owner, book: book)
            guard let document = PDFDocument(url: url), document.pageCount > 0 else { throw Fault("file") }
            pdf = document
            ids = Array(1...document.pageCount)
        } else { ids = texts.indices.map { $0 + 1 } }
        var found = [BookMatch]()
        for (i, id) in ids.enumerated() {
            try Task.checkCancellation()
            let leaf: Leaf?
            if book.shamela > 0 {
                leaf = try? await Shamela.shared.page(book.shamela, id, vowels: vowels, offlineOnly: true)
            } else if let pdf {
                leaf = autoreleasepool { Leaf.local(pdf.page(at: id - 1)?.string ?? "", page: id - 1) }
            } else {
                leaf = texts[safe: id - 1].map { Leaf.local($0, page: id - 1) }
            }
            if let leaf {
                found += TextSearch.matches(leaf, key: key, limit: limit + 1 - found.count)
            }
            if found.count > limit {
                await update(ScanProgress(matches: Array(found.prefix(limit)), scanned: i + 1, total: ids.count, more: true))
                return
            }
            if i.isMultiple(of: 16) {
                await update(ScanProgress(matches: found, scanned: i + 1, total: ids.count, more: false))
            }
        }
        try Task.checkCancellation()
        await update(ScanProgress(matches: found, scanned: ids.count, total: ids.count, more: false))
    }
}

struct SearchPanel: View {
    @EnvironmentObject private var store: Store
    @ObservedObject var reader: ReaderModel
    @State private var query = ""
    @State private var remote = false
    @State private var online = [PassageHit]()
    @State private var submitted = ""
    @State private var page = 1
    @State private var more = false
    @State private var turn = 0
    @State private var error = ""
    @State private var busy = false
    @State private var cap = 32
    @State private var local = ScanProgress(matches: [], scanned: 0, total: 0, more: false)

    var body: some View {
        Panel("بحث في الكتاب") {
            QueryBar("اكتب كلمة أو عبارة", query: $query) { if remote { submit() } }
            if reader.book.shamela > 0 {
                Choices(["الصفحات المحفوظة", "الكتاب كاملًا"], remote ? 1 : 0) { i in
                    remote = i == 1
                    if remote && !query.trimmed.isEmpty { submit() }
                }
            }
            if remote { serverResults }
            else { savedResults }
            InlineProblem(error)
        }
        .onChange(of: query) { _ in cap = 32 }
        .task(id: "\(remote)-\(query)-\(cap)-\(turn)") { await run() }
    }

    @ViewBuilder private var savedResults: some View {
        if query.trimmed.isEmpty {
            Hint("يُهمل البحث اختلاف التشكيل. المس أي نتيجة لتنتقل إليها، ثم استخدم السهم للعودة إلى موضعك.", icon: "magnifyingglass")
        } else {
            HStack {
                Text("المواضع \(ar(local.matches.count))").font(.waqti(14, bold: true))
                Spacer()
                Text("\(ar(local.scanned)) من \(ar(local.total)) صفحة").font(.waqti(13)).foregroundColor(Ink.muted)
            }
            if busy { Meter(fraction: Double(local.scanned) / Double(max(1, local.total))) }
            if !busy && local.matches.isEmpty {
                Hint(reader.book.pdf ? "لا توجد نتيجة في طبقة النص. قد يكون الملف صورًا فقط." : "لم نجد العبارة في الصفحات المحفوظة.")
            }
            ForEach(local.matches.indices, id: \.self) { i in
                let hit = local.matches[i]
                let excerpt = hit.excerpt
                Button { reader.startSearch(local.matches, index: i, store: store) } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("صفحة \(ar(hit.spot.page + 1))").font(.waqti(14, bold: true)).foregroundColor(Ink.teal)
                        (Text(excerpt.0) + Text(excerpt.1).bold().foregroundColor(Ink.brass) + Text(excerpt.2))
                            .font(.manuscript(20)).foregroundColor(Ink.text).lineSpacing(5)
                    }.multilineTextAlignment(.leading).tile()
                }.buttonStyle(Pressed())
            }
            if local.more { ActionButton("مواضع أخرى", "plus", tint: .secondary) { cap += 48 } }
        }
    }

    @ViewBuilder private var serverResults: some View {
        if busy { Loading("نبحث في الكتاب…") }
        if submitted != query.trimmed || submitted.isEmpty {
            ActionButton("ابحث في الكتاب عبر الإنترنت", "magnifyingglass") { submit() }.disabled(query.trimmed.isEmpty)
        } else {
            if !busy && online.isEmpty && error.isEmpty { Hint("لم نجد نتيجة في الكتاب.") }
            ForEach(online.indices, id: \.self) { i in
                HitRow(hit: online[i]) {
                    let results = online.map { item in
                        let text = item.terms.first ?? submitted
                        return BookMatch(spot: Spot(page: item.page - 1), length: text.utf16.count, text: text, remote: true)
                    }
                    reader.startSearch(results, index: i, store: store)
                }
            }
            if !busy && (more || !error.isEmpty) {
                ActionButton(error.isEmpty ? "مواضع أخرى" : "أعد المحاولة", tint: .secondary) { turn += 1 }
            }
        }
    }

    private func submit() {
        submitted = query.trimmed
        page = 1
        online = []
        more = false
        turn += 1
    }

    private func run() async {
        error = ""
        busy = false
        if remote {
            guard !submitted.isEmpty, submitted == query.trimmed else { return }
            busy = true
            do {
                let result = try await Shamela.shared.search(submitted, book: reader.book.shamela, page: page)
                try Task.checkCancellation()
                online += result.hits
                more = result.more && !result.hits.isEmpty
                page += 1
            } catch { if !Task.isCancelled { self.error = problem(error) } }
        } else {
            if cap == 32 { local = ScanProgress(matches: [], scanned: 0, total: 0, more: false) }
            let key = TextSearch.key(query)
            guard !key.isEmpty else { return }
            busy = true
            do {
                try await Task.sleep(for: .milliseconds(230))
                try await BookScanner.scan(book: reader.book, owner: store.owner, texts: reader.texts,
                                           key: key, vowels: store.paper.vowels, limit: cap) { info in
                    if !Task.isCancelled { local = info }
                }
            } catch { if !Task.isCancelled { self.error = problem(error) } }
        }
        if !Task.isCancelled { busy = false }
    }
}
