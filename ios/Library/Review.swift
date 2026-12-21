import SwiftUI

struct ReviewView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var batch: [ReadingQuote]?
    @State private var index = 0
    @State private var reveal = false

    var body: some View {
        PageScreen("مراجعة المقتطفات") {
            if let batch, let quote = batch[safe: index] {
                Heading("البطاقة \(ar(index + 1)) من \(ar(batch.count))")
                Meter(fraction: Double(index) / Double(max(1, batch.count)))
                Button {
                    withAnimation(reduce ? nil : .easeOut(duration: 0.22)) { reveal = true }
                } label: {
                    VStack(alignment: .leading, spacing: 17) {
                        Label(quote.title, systemImage: "quote.opening").font(.waqti(15, bold: true))
                            .foregroundColor(Ink.teal)
                        Text(reveal ? quote.text : clue(quote.text))
                            .font(.manuscript(25)).foregroundColor(Ink.text).lineSpacing(9)
                            .fixedSize(horizontal: false, vertical: true)
                        if reveal {
                            if !quote.thought.trimmed.isEmpty {
                                Text(quote.thought).font(.waqti(16)).foregroundColor(Ink.teal)
                            }
                            Text(quote.source).font(.waqti(14)).foregroundColor(Ink.brass)
                        } else {
                            Label("تذكّر بقيته، ثم المس البطاقة", systemImage: "hand.tap")
                                .font(.waqti(15)).foregroundColor(Ink.muted)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .tile(Ink.parchment, radius: 26, padding: 24)
                }
                .buttonStyle(.plain).id(quote.id)
                if reveal {
                    HStack {
                        ActionButton("أعده غدًا", "arrow.clockwise", tint: .secondary) { advance(quote, kept: false) }
                        ActionButton("رسخ", "checkmark") { advance(quote, kept: true) }
                    }
                }
            } else if let batch {
                VStack(spacing: 16) {
                    GlassDial(kind: store.glass, material: store.readingSand, progress: 1, sand: 1, flowing: false)
                        .frame(width: 184, height: 184)
                    Text(batch.isEmpty ? "لا شيء للمراجعة اليوم" : "راجعت \(ar(index)) من مقتطفاتك")
                        .font(.titleInk(24)).foregroundColor(Ink.text)
                    Text("يعود كل مقتطف بعد يوم، ثم ثلاثة أيام، ثم أسبوع. وكلما رسخ، تباعدت المراجعات.")
                        .font(.waqti(16)).foregroundColor(Ink.muted)
                    if !store.due.isEmpty {
                        ActionButton("راجع دفعة أخرى", "rectangle.stack") { self.batch = store.due; index = 0 }
                    }
                    ActionButton("رجوع", "chevron.backward", tint: .secondary) { store.pop() }
                }.multilineTextAlignment(.center).padding(.vertical, 20).frame(maxWidth: .infinity)
            }
        }.onAppear { if batch == nil { batch = store.due } }
    }

    private func clue(_ text: String) -> String {
        let words = text.split(whereSeparator: \.isWhitespace)
        let count = min(max(0, words.count - 1), (words.count / 3).bounded(3...12))
        return words.prefix(count).joined(separator: " ") + " …"
    }

    private func advance(_ quote: ReadingQuote, kept: Bool) {
        guard reveal, batch?[safe: index]?.id == quote.id else { return }
        store.reviewed(quote.id, kept: kept)
        Sensory.shared.tap()
        withAnimation(reduce ? nil : .easeInOut(duration: 0.24)) { reveal = false; index += 1 }
    }
}
