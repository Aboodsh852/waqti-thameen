import SwiftUI

extension ReadingOrbit {
    var dayLabel: String {
        if dailyHit { return "بلغت وِردك، احفظ الجلسة" }
        if remaining == 0 { return "اكتمل وِرد اليوم" }
        if current == 0 { return "وِردك " + minutesName(target) }
        return "بقي لوِردك " + minutesName(max(0, target - current))
    }
}

struct OrbitStrip: View {
    let orbit: ReadingOrbit
    let before: Bool
    let selected: Bool
    let choose: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    private let mint = Color(rgb: 0xA5F2DF)

    var body: some View {
        if before {
            Button(action: choose) { label }
                .buttonStyle(Pressed())
                .accessibilityLabel("وِرد اليوم، \(ar(orbit.credited)) من \(minutesName(orbit.target))")
                .accessibilityValue(selected ? "ضُبطت المدة" : orbit.shortLabel)
                .accessibilityHint("ضبط الجلسة على " + minutesName(orbit.session))
                .accessibilityIdentifier("focus.remaining")
        } else {
            label.accessibilityElement(children: .ignore)
                .accessibilityLabel(orbit.dayLabel)
                .accessibilityValue("\(ar(orbit.stars)) من أربع نجمات")
        }
    }

    private var label: some View {
        let stack = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 9))
        return stack {
            HStack(spacing: 8) {
                Image(systemName: orbit.stars == 4 ? "checkmark.circle.fill" : "target").foregroundColor(mint)
                VStack(alignment: .leading, spacing: 4) {
                    Text(before ? "وِرد اليوم  \(ar(orbit.credited)) / \(ar(orbit.target)) د" : orbit.dayLabel)
                        .font(.waqti(13, bold: true)).foregroundColor(.white)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 3) {
                        ForEach(0..<4, id: \.self) { i in
                            Meter(fraction: orbit.fraction * 4 - Double(i), color: mint, height: 4)
                        }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            if before {
                HStack(spacing: 3) {
                    if selected { Image(systemName: "checkmark").font(.caption) }
                    Text(selected ? "ضُبطت المدة" : orbit.shortLabel).font(.waqti(13, bold: true))
                }
                .foregroundColor(selected ? mint : Ink.honey)
                .padding(.horizontal, 11).padding(.vertical, 7)
                .background((selected ? mint : Color.white).opacity(0.14), in: Capsule())
            } else {
                Text(ar(Int(orbit.fraction * 100)) + "٪").font(.waqti(15, bold: true)).foregroundColor(mint)
            }
        }
        .padding(.leading, 13).padding(.trailing, before ? 6 : 14).padding(.vertical, 5)
        .frame(minHeight: 46)
        .background(Ink.deep.opacity(0.63), in: RoundedRectangle(cornerRadius: 24))
    }
}

struct SkyCollection: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var inspection: Int?
    var compact = false
    private var top: Int { ReadingSky.unlocked(store.totals.minutes) }
    private var inspected: Int { inspection ?? store.sky }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !compact { Heading("سماء القراءة") }
            if compact {
                GlassDial(kind: store.glass, material: store.readingSand, progress: 0.37, sand: 0.37, flowing: false, compact: true, daily: 0.75)
                    .frame(height: 138)
                    .frame(maxWidth: .infinity).padding(.vertical, 6)
                    .background(NightSky(style: inspected))
                    .clipShape(RoundedRectangle(cornerRadius: 21)).accessibilityHidden(true)
            }
            let count = typeSize.isAccessibilitySize ? 1 : 2
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: count), spacing: 10) {
                ForEach(ReadingSky.all) { sky in tile(sky) }
            }
            if inspected > top {
                let sky = ReadingSky.all[inspected]
                Hint("تُفتح «\(sky.name)» بعد \(minutesName(sky.minutes)) من القراءة. يمكنك معاينتها هنا.")
            } else {
                Hint("تُفتح المناظر بدقائق قراءتك، وتبقى الساعات التي اكتسبتها في خزانتك.")
            }
        }
    }

    private func tile(_ sky: ReadingSky) -> some View {
        let open = sky.id <= top
        let chosen = sky.id == store.sky
        let left = minutesName(max(0, sky.minutes - store.totals.minutes))
        let text = chosen ? "مفعّلة" : open ? "اخترها" : "بقي " + left
        let shape = RoundedRectangle(cornerRadius: 17)
        return Button {
            inspection = sky.id
            if open { store.set("readingSky", sky.id) }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Spacer()
                    Image(systemName: chosen ? "checkmark.circle.fill" : open ? "circle" : "lock.fill")
                        .foregroundColor(chosen ? Ink.honey : .white).frame(width: 24, height: 24)
                }.padding(.bottom, compact ? 6 : 16)
                Text(sky.name).font(.titleInk(18)).foregroundColor(.white)
                Text(text).font(.waqti(13, bold: true)).foregroundColor(Ink.honey)
            }
            .multilineTextAlignment(.leading).padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(NightSky(horizon: 0.59, glowY: 0.33, style: sky.id))
            .clipShape(shape)
            .overlay(shape.stroke(chosen ? Ink.honey : sky.id == inspected ? Ink.teal : .clear, lineWidth: 2))
        }
        .buttonStyle(Pressed()).accessibilityLabel(sky.name + "، " + text)
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .accessibilityIdentifier("sky.\(sky.id)")
    }
}
