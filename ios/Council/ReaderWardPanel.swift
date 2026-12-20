import SwiftUI

struct ReaderWardPanel: View {
    @EnvironmentObject private var store: Store
    @ObservedObject var reader: ReaderModel
    @State private var busy = false
    @State private var error = ""

    var body: some View {
        Panel("وِرد المجلس", close: { if !busy { reader.panel = nil } }) {
            if let ward = reader.request.ward {
                let count = max(1, ward.to - ward.from + 1)
                let seen = (reader.page + 2 - ward.from).bounded(0...count)
                Text(reader.book.shortTitle).font(.titleInk(22)).foregroundColor(Ink.text)
                Text("من ص \(ar(ward.from)) إلى ص \(ar(ward.to))")
                    .font(.waqti(16, bold: true)).foregroundColor(Ink.teal)
                Meter(fraction: Double(seen) / Double(count))
                Text("موضعك الآن  ·  ص \(ar(reader.page + 1))").font(.waqti(14)).foregroundColor(Ink.muted)
                if let current = store.circle, current.id == ward.circle, current.joined {
                    if current.done.contains(ward.part) {
                        ActionButton("افتح سؤال الورد وفوائده", "bubble.left.and.bubble.right") { enter(ward) }
                    } else if reader.atWardEnd {
                        Hint("هل فرغت من قراءة الورد؟ سجّل إتمامه لتفتح سؤاله وفوائد القرّاء.", icon: "checkmark.seal")
                        ActionButton(busy ? "نسجّل إتمام الورد…" : "أتممت الورد", "checkmark", tint: .gilded) {
                            guard !busy else { return }
                            busy = true
                            error = ""
                            Task {
                                defer { busy = false }
                                do {
                                    try await store.completeWard(ward.circle, ward.part)
                                    if reader.visible { enter(ward) }
                                } catch { self.error = problem(error) }
                            }
                        }.disabled(busy)
                    } else {
                        Hint("عندما تبلغ الصفحة الأخيرة ستتمكن من تسجيل إتمام الورد.")
                    }
                } else {
                    Hint("راجع عضويتك والخطة الحالية من صفحة المجلس.")
                }
                InlineProblem(error)
                ActionButton("ابدأ من أول الورد", "bookmark", tint: .secondary) {
                    reader.seek(Spot(page: ward.from - 1), store: store)
                }.disabled(busy)
            }
            ActionButton("تابع القراءة", "book", tint: .secondary) { reader.panel = nil }.disabled(busy)
        }
        .interactiveDismissDisabled(busy)
    }

    private func enter(_ ward: Ward) {
        reader.panel = nil
        reader.save(store)
        if store.path.last == .read(reader.request) { store.pop() }
        store.push(.ward(ward.circle, ward.part))
    }
}
