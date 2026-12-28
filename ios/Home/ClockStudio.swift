import SwiftUI

/// A draft can preview any combination without spending time or disturbing the running clock.
struct ClockStudio: View {
    @EnvironmentObject private var store: Store
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var phase
    @State private var sampleCase: Int?
    @State private var sampleSand: Int?
    @State private var isSand = false
    @State private var playing = true
    @State private var reference = ContinuousClock.now
    @State private var offset = 5.4
    var first: Int?
    let close: () -> Void

    private var model: GlassFinish { GlassFinish.all[sampleCase ?? first ?? store.glass] }
    private var grain: SandMaterial { SandMaterial.all[sampleSand ?? store.readingSand] }
    private var moving: Bool { playing && !reduce && phase == .active }
    private var time: Double {
        guard moving else { return offset }
        let d = reference.duration(to: .now).components
        return (offset + Double(d.seconds) + Double(d.attoseconds) / 1e18).truncatingRemainder(dividingBy: 15.5)
    }

    var body: some View {
        Panel("الساعات والرمل", close: close) {
            preview
            HStack(spacing: 4) {
                tab("الساعات", sand: false)
                tab("الرمل", sand: true)
            }.padding(4).background(Ink.mist, in: Capsule())
            let count = typeSize.isAccessibilitySize ? 2 : 3
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 9), count: count), spacing: 9) {
                if isSand {
                    ForEach(SandMaterial.all) { item in
                        tile(item.name, selected: item.id == grain.id, locked: !store.owns("s\(item.id)"),
                             choose: { sampleSand = item.id }) {
                            swatch(item).frame(width: 47, height: 47)
                        }.accessibilityIdentifier("studio.sand.\(item.id)")
                    }
                } else {
                    ForEach(GlassFinish.displayed) { item in
                        tile(item.name, selected: item.id == model.id, locked: !store.owns("g\(item.id)"),
                             choose: { sampleCase = item.id }) {
                            Hourglass(kind: item.id, material: grain.id, fraction: 0.39)
                                .frame(width: 45, height: 68).accessibilityHidden(true)
                        }.accessibilityIdentifier("studio.case.\(item.id)")
                    }
                }
            }
            // The cases and the sands share the same numbers, so a lazy grid would keep the old tiles: make it anew.
            .id(isSand)
            controls
        }
    }

    private var preview: some View {
        HStack(spacing: 9) {
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !moving)) { _ in
                let t = time
                let p = ((t - 14.25) / 1.12).bounded(0...1)
                let angle = t < 14 ? nil : 180 * p * p * (3 - 2 * p)
                let fraction = t < 14 ? t / 14 : (p < 0.5 ? 1.0 : 0.0)
                Hourglass(kind: model.id, material: grain.id, fraction: fraction, running: moving && t < 14,
                          angle: angle)
            }
            .frame(maxWidth: 150).frame(height: 190)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text("معاينة").font(.waqti(13, bold: true)).foregroundColor(Ink.honey)
                Text(model.name).font(.titleInk(21)).foregroundColor(.white)
                Text(grain.name).font(.waqti(14)).foregroundColor(.white)
                if !reduce {
                    RoundButton(playing ? "pause.fill" : "play.fill", playing ? "إيقاف المعاينة" : "تشغيل المعاينة",
                                tint: .white, fill: .white.opacity(0.14)) {
                        offset = time
                        reference = ContinuousClock.now
                        playing.toggle()
                    }
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(10)
        .background(NightSky(horizon: 0.81, glowX: 0.73, style: store.sky, words: CGRect(x: 0.08, y: 0, width: 0.52, height: 1), moon: CGPoint(x: 0.10, y: 0.24)))
        .clipShape(RoundedRectangle(cornerRadius: 22))
    }

    private func tab(_ label: String, sand: Bool) -> some View {
        Button { isSand = sand } label: {
            Text(label).font(.waqti(15, bold: isSand == sand))
                .foregroundColor(isSand == sand ? Ink.teal : Ink.muted)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(isSand == sand ? Ink.card : .clear, in: Capsule())
        }
        .buttonStyle(Pressed())
        .accessibilityIdentifier(sand ? "studio.sands" : "studio.cases")
        .accessibilityAddTraits(isSand == sand ? .isSelected : [])
    }

    private func tile<Content: View>(_ name: String, selected: Bool, locked: Bool,
                                    choose: @escaping () -> Void, @ViewBuilder content: () -> Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 17)
        return Button(action: choose) {
            VStack(spacing: 4) {
                content()
                Text(name).font(.waqti(13, bold: true)).lineLimit(2).minimumScaleFactor(0.8)
                    .foregroundColor(selected ? Ink.teal : Ink.text)
            }
            .frame(maxWidth: .infinity, minHeight: 92)
            .padding(6)
            .background(selected ? Ink.teal.opacity(0.08) : Ink.card, in: shape)
            .overlay(shape.stroke(selected ? Ink.teal : Ink.faint, lineWidth: selected ? 1.7 : 1))
            .overlay(alignment: .topTrailing) {
                if locked || selected {
                    Image(systemName: locked ? "lock.fill" : "checkmark")
                        .foregroundColor(locked ? Ink.muted : Ink.teal).padding(7)
                }
            }
        }
        .buttonStyle(Pressed()).accessibilityLabel(name)
        .accessibilityValue(locked ? "للمعاينة، لم تفتح بعد" : "متاحة")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func swatch(_ item: SandMaterial) -> some View {
        let light = Color(rgb: item.light)
        return Circle().fill(RadialGradient(colors: [light, Color(rgb: item.hue), Ink.deep],
                                             center: .topLeading, startRadius: 0, endRadius: 62))
            .overlay {
                Canvas { ctx, size in
                    let r = size.width / 2
                    for j in 0..<77 {
                        let a = CGFloat(j) * 2.39996
                        let d = sqrt((CGFloat(j) + 0.5) / 77) * r * 0.86
                        let point = CGPoint(x: r + cos(a)*d, y: r + sin(a)*d)
                        let dot = r * (0.014 + CGFloat(j % 4)*0.009)
                        let rect = CGRect(x: point.x-dot, y: point.y-dot, width: dot*2, height: dot*2)
                        ctx.fill(Path(ellipseIn: rect), with: .color(light.opacity(0.5)))
                    }
                }
            }
    }

    @ViewBuilder private var controls: some View {
        let shut = [Prize.of("g\(model.id)"), Prize.of("s\(grain.id)")].filter { !store.owns($0.key) }
        if !shut.isEmpty {
            let feats = store.feats
            ForEach(shut) { prize in Road(prize: prize, feats: feats) }
            ActionButton("العودة إلى اختياري", "arrow.uturn.backward") { sampleCase = store.glass; sampleSand = nil }
        } else {
            let changed = model.id != store.glass || grain.id != store.readingSand
            ActionButton(changed ? "اعتمد المظهر" : "تمّ", "checkmark") {
                if changed { store.dressClock(model.id, sand: grain.id) }
                close()
            }.accessibilityIdentifier("studio.apply")
        }
    }
}

/// The way to a glass or a sand: how much was read, and the deed that is left.
struct Road: View {
    let prize: Prize
    let feats: Feats

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Label("الطريق إلى «\(prize.name)»", systemImage: "lock.fill").font(.titleInk(19)).foregroundColor(Ink.brass)
            if prize.sand {
                step("وقت القراءة", feats.minutes, prize.amount, "\(durationText(min(feats.minutes, prize.amount))) من \(durationText(prize.amount))")
            } else {
                step("حبّات القراءة", feats.grains, prize.amount, "\(grouped(min(feats.grains, prize.amount))) من \(grouped(prize.amount))")
            }
            if prize.times > 0 {
                let done = min(prize.done(feats), prize.times)
                step(prize.deed.said(prize.times), done, prize.times, "\(ar(done)) من \(ar(prize.times))")
            }
        }.tile()
    }

    private func step(_ title: String, _ have: Int, _ need: Int, _ value: String) -> some View {
        let done = have >= need
        return VStack(spacing: 7) {
            HStack(spacing: 8) {
                Image(systemName: done ? "checkmark.circle.fill" : "circle").foregroundColor(done ? Ink.gold : Ink.muted)
                Text(title).font(.waqti(15)).foregroundColor(Ink.text)
                Spacer()
                Text(value).font(.waqti(14)).foregroundColor(Ink.muted)
            }
            Meter(fraction: Double(have) / Double(max(1, need)), color: done ? Ink.gold : Ink.teal)
        }.accessibilityElement(children: .combine)
    }
}
