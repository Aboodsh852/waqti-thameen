import SwiftUI

struct InputArea: View {
    let label: String
    @Binding var value: String
    let maxLength: Int
    var lines: ClosedRange<Int> = 3...9
    @FocusState private var active: Bool

    var body: some View {
        VStack(alignment: .trailing, spacing: 5) {
            TextField(label, text: $value, axis: .vertical)
                .lineLimit(lines).focused($active).field()
                .onChange(of: value) { if $0.utf16.count > maxLength { value = $0.clipped(maxLength) } }
            if active || value.utf16.count >= maxLength {
                HStack(spacing: 10) {
                    Text("\(ar(value.utf16.count)) / \(ar(maxLength))")
                        .foregroundColor(value.utf16.count >= maxLength ? Ink.brass : Ink.muted)
                    if active { Button("تمّ") { active = false }.foregroundColor(Ink.teal) }
                }.font(.waqti(14, bold: true))
            }
        }
    }
}
