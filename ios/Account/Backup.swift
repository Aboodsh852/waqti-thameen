import SwiftUI
import UniformTypeIdentifiers

private struct BackupDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    var bytes: Data
    init(_ bytes: Data) { self.bytes = bytes }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents, data.count <= ShelfSnapshot.maxBackupSize else { throw Fault("backup") }
        bytes = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: bytes) }
}

private struct RestorePreview: Identifiable {
    let id = UUID()
    let owner: String
    let data: JSON
    let totals: ReadingTotals
}

struct BackupOptions: View {
    @EnvironmentObject private var store: Store
    @State private var exporting = false
    @State private var importing = false
    @State private var checking = false
    @State private var error = ""
    @State private var document: BackupDocument?
    @State private var pending: RestorePreview?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            RowAction(icon: "square.and.arrow.down", title: "احفظ نسخة احتياطية") {
                do {
                    error = ""
                    document = BackupDocument(try store.export())
                    exporting = true
                } catch { self.error = problem(error) }
            }
            RowAction(icon: "square.and.arrow.up", title: "استعد من نسخة", detail: "ملف JSON من آيفون أو أندرويد") {
                error = ""
                importing = true
            }.disabled(checking || store.syncing || store.authBusy)
            Hint("تضم النسخة وقتك وإعداداتك ورفوفك وملاحظاتك ومقتطفاتك. احتفظ بها في مكان خاص. تحتاج إلى الاحتفاظ بملفات الكتب الأصلية منفصلة، ويبقى سجل الأسئلة على الجهاز.")
            if checking { Loading("نفحص ملف النسخة…") }
            InlineProblem(error)
        }
        .fileExporter(isPresented: $exporting, document: document, contentType: .json,
                      defaultFilename: "waqti-\(store.day).json") { result in
            document = nil
            switch result {
            case .success: store.show("حُفظت النسخة الاحتياطية")
            case .failure(let err): if (err as? CocoaError)?.code != .userCancelled { error = "تعذّر حفظ الملف." }
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .plainText, .data]) { result in
            switch result {
            case .success(let url): examine(url)
            case .failure(let err): if (err as? CocoaError)?.code != .userCancelled { error = "تعذّر فتح الملف." }
            }
        }
        .sheet(item: $pending) { preview in
            Panel("استعادة النسخة") {
                Facts([(durationText(preview.totals.minutes), "وقت القراءة"),
                       (ar(preview.data.rows("quotes").count), "مقتطفات"),
                       (ar(preview.data.rows("racks").count), "رفوف")])
                Hint("ستحل هذه البيانات محل المكتبة الحالية على هذا الجهاز، بما فيها المواضع والملاحظات. احفظ نسخة من مكتبتك أولًا إذا أردت الرجوع إليها.", icon: "exclamationmark.triangle")
                if store.logged {
                    Hint("تُزامن المكتبة المستعادة مع حساب «\(store.name)» عند الاتصال.")
                }
                if store.conflict {
                    InlineProblem("عالج تعارض المزامنة من حسابي قبل استعادة المكتبة.")
                }
                ActionButton("استبدل مكتبتي بهذه النسخة", "arrow.clockwise", tint: .danger) {
                    guard store.owner == preview.owner else { pending = nil; return }
                    store.restore(preview.data)
                    pending = nil
                    store.show("استُعيدت مكتبتك")
                }.disabled(store.syncing || store.conflict || store.authBusy || store.owner != preview.owner)
                ActionButton("تراجع", tint: .secondary) { pending = nil }
            }
        }
    }

    private func examine(_ url: URL) {
        let owner = store.owner
        checking = true
        Task {
            defer { checking = false }
            do {
                let data = try await Task.detached(priority: .userInitiated) {
                    try ShelfSnapshot.read(LibraryFiles.readPicked(url, limit: ShelfSnapshot.maxBackupSize))
                }.value
                guard store.owner == owner else { return }
                pending = RestorePreview(owner: owner, data: data, totals: ReadingTotals(data, today: store.day))
            } catch { self.error = (error as? Fault)?.localizedDescription ?? Fault("backup").localizedDescription }
        }
    }
}

struct ResolveConflict: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var decision: Store.Resolution = .normal
    @State private var confirm = false

    var body: some View {
        Panel("نسختان مختلفتان") {
            Text("توجد على الخادم نسخة أحدث من مكتبتك، ولديك هنا تغييرات لم تُرفع بعد.")
                .font(.waqti(17)).lineSpacing(5)
            Hint("يمكنك الرجوع وحفظ نسخة احتياطية من هذا الجهاز قبل اختيار المكتبة التي تريدها.")
            ActionButton("استخدم نسخة الخادم", "icloud.and.arrow.down") {
                decision = .cloud
                confirm = true
            }.disabled(store.syncing)
            ActionButton("استخدم نسخة الجهاز", "icloud.and.arrow.up", tint: .secondary) {
                decision = .device
                confirm = true
            }.disabled(store.syncing)
            Text(store.status).font(.waqti(15)).foregroundColor(Ink.muted)
        }
        .interactiveDismissDisabled(store.syncing)
        .confirmationDialog(decision == .cloud ? "ستُستبدل تغييرات الجهاز بنسخة الخادم." : "ستُستبدل مكتبة حسابك على الخادم بنسخة هذا الجهاز.",
                            isPresented: $confirm, titleVisibility: .visible) {
            Button("تأكيد الاستبدال", role: .destructive) {
                Task {
                    await store.sync(decision)
                    if !store.conflict { dismiss() }
                }
            }
            Button("إلغاء", role: .cancel) {}
        }
    }
}

struct DeleteAccount: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var password = ""
    @State private var confirm = false
    @State private var error = ""

    var body: some View {
        Panel("حذف الحساب نهائيًّا") {
            Hint("تُحذف مكتبة حسابك ومشاركاتك ونقاطك من الخادم ومن هذا الجهاز. لا يمكن استرجاعها.", icon: "exclamationmark.triangle")
            SecureField("كلمة المرور", text: $password).textContentType(.password).field()
            InlineProblem(error)
            ActionButton("احذف حسابي", "trash", tint: .danger) {
                confirm = true
            }.disabled(store.authBusy || store.admin || password.trimmed.utf16.count < 12 || password.utf16.count > 128)
            ActionButton("تراجع", tint: .secondary) { dismiss() }.disabled(store.authBusy)
        }
        .interactiveDismissDisabled(store.authBusy)
        .confirmationDialog("سيُحذف حساب «\(store.name)» نهائيًا.", isPresented: $confirm, titleVisibility: .visible) {
            Button("تأكيد الحذف النهائي", role: .destructive) {
                Task {
                    do {
                        try await store.leave(password: password)
                        password = ""
                        dismiss()
                        store.select(.today)
                    } catch { self.error = problem(error); password = "" }
                }
            }
            Button("إلغاء", role: .cancel) {}
        }
    }
}
