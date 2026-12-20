import SwiftUI
import UniformTypeIdentifiers

/// The original file is not in a JSON backup. Validate a temporary copy before attaching it.
struct ReconnectFile: ViewModifier {
    @EnvironmentObject private var store: Store
    let book: Book
    @Binding var choosing: Bool
    let connected: () -> Void
    @State private var checking: Task<Void, Never>?
    @State private var pending: BookDraft?
    @State private var owner = ""
    @State private var confirm = false
    @State private var details = ""

    func body(content: Content) -> some View {
        content
            .fileImporter(isPresented: $choosing, allowedContentTypes: book.pdf ? [.pdf] : [.plainText, .utf8PlainText]) { result in
                switch result {
                case .success(let url): inspect(url)
                case .failure(let error):
                    if (error as? CocoaError)?.code != .userCancelled { store.report(error) }
                }
            }
            .overlay {
                if checking != nil {
                    Color.black.opacity(0.20).ignoresSafeArea()
                    Loading("نراجع الملف…").frame(maxWidth: 245).background(Ink.canvas, in: Capsule())
                }
            }
            .alert("هل هذا ملف الكتاب نفسه؟", isPresented: $confirm) {
                Button("اربط هذه النسخة") { install() }
                Button("تراجع", role: .cancel) { clear() }
            } message: { Text(details) }
            .onChange(of: store.owner) { _ in clear() }
            .onDisappear { clear() }
    }

    private func clear() {
        checking?.cancel()
        checking = nil
        pending?.discard()
        pending = nil
        confirm = false
    }

    private func inspect(_ url: URL) {
        clear()
        owner = store.owner
        checking = Task {
            defer { if !Task.isCancelled { checking = nil } }
            do {
                let draft = try await LibraryFiles.draft(url)
                guard !Task.isCancelled, store.owner == owner else { draft.discard(); return }
                pending = draft
                if let evidence = draft.review(for: book, knownPages: store.total(book)) {
                    details = evidence
                    confirm = true
                } else { install() }
            } catch {
                if !Task.isCancelled { store.report(error) }
            }
        }
    }

    private func install() {
        guard let draft = pending else { return }
        pending = nil
        defer { draft.discard() }
        do {
            try store.installBook(draft, as: book, owner: owner)
            connected()
        } catch { store.report(error) }
    }
}
