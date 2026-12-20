import SwiftUI

struct QuestionEditor: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    let id: String
    let day: CouncilDay
    let old: WardQuestion?
    let locked: Bool
    let composer: (() -> Void)?
    let saved: (JSON) -> Void
    @State private var question = ""
    @State private var options = Array(repeating: "", count: 4)
    @State private var selected = -1
    @State private var quote = ""
    @State private var error = ""
    @State private var saving = false
    @State private var started = false

    private var choices: [Int] { options.indices.filter { !options[$0].trimmed.isEmpty } }
    private var valid: Bool {
        let list = choices.map { options[$0].trimmed }
        return !locked && !saving && question.trimmed.utf16.count >= 5 && choices.contains(selected)
            && list.count >= 2 && Set(list).count == list.count
    }

    var body: some View {
        Panel(day.name, close: { if !saving { dismiss() } }) {
            Text(day.rangeText).font(.waqti(15, bold: true)).foregroundColor(Ink.teal)
            if locked {
                Hint("أجاب قرّاء عن هذا السؤال، لذلك أُغلق التعديل.", icon: "lock.fill")
                if let old {
                    AnswerChoices(question: old.text, options: old.options, choice: old.correct, correct: old.correct,
                                  busy: true) { _ in }
                    if !old.quote.isEmpty { Text(old.quote).font(.manuscript(20)).tile(Ink.parchment) }
                }
            } else {
                InputArea(label: "السؤال", value: $question, maxLength: 300)
                Hint("اكتب خيارين مختلفين على الأقل، ثم حدّد الإجابة الصحيحة.")
                ForEach(options.indices, id: \.self) { index in
                    HStack(spacing: 8) {
                        RoundButton(index == selected ? "checkmark.circle.fill" : "circle", "الإجابة الصحيحة \(ar(index + 1))",
                                    tint: Ink.teal, fill: .clear) { selected = index }
                        InputArea(label: "الخيار \(ar(index + 1))", value: $options[index], maxLength: 160, lines: 1...4)
                    }
                }
                InputArea(label: "الشاهد من الكتاب، اختياري", value: $quote, maxLength: 500)
                InlineProblem(error)
                ActionButton(saving ? "نحفظ السؤال…" : "احفظ السؤال", "checkmark") { save() }.disabled(!valid)
                if let composer {
                    ActionButton(old == nil ? "صُغ سؤالًا من الصفحات" : "صُغ سؤالًا آخر", "sparkles", tint: .secondary) {
                        composer()
                    }.disabled(saving)
                }
            }
        }
        .interactiveDismissDisabled(saving)
        .onAppear {
            guard !started, let old else { return }
            started = true
            question = old.text
            quote = old.quote
            for (i, value) in old.options.prefix(4).enumerated() { options[i] = value }
            selected = old.correct ?? -1
        }
    }

    private func save() {
        guard valid, let right = choices.firstIndex(of: selected) else { return }
        let payload: JSON = ["id": id, "part": day.id, "question": question.trimmed,
                             "options": choices.map { options[$0].trimmed }, "correct": right, "quote": quote.trimmed]
        saving = true
        error = ""
        Task {
            defer { saving = false }
            do {
                let result = try await store.management("/majlis/question", payload)
                saved(result)
            } catch { self.error = problem(error) }
        }
    }
}
