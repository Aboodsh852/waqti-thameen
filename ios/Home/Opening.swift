import SwiftUI

private struct LetterGrain {
    let x: CGFloat
    let y: CGFloat
    let bearing: CGFloat
    let distance: CGFloat
    let delay: Double

    static let all: [LetterGrain] = Assets.text("points", "tsv", folder: "Brand")
        .split(whereSeparator: \.isNewline).compactMap { row -> LetterGrain? in
            let values = row.split(separator: "\t").compactMap { Int($0) }
            guard values.count == 5 else { return nil }
            let x = CGFloat(values[0]) / 1050
            let y = CGFloat(values[1]) / 582
            let bearing = CGFloat(values[2]) * 2 * .pi / 1000
            let distance = 0.4 + CGFloat(values[3]) * 0.00030
            let delay = 0.55 + Double(1 - x) * 0.62 + Double(values[4]) * 0.00016
            return LetterGrain(x: x, y: y, bearing: bearing, distance: distance, delay: delay)
        }
}

private func ramp(_ time: Double, _ from: Double, _ to: Double) -> Double {
    ((time - from) / (to - from)).bounded(0...1)
}

private func ease(_ p: Double) -> Double { p * p * (3 - 2 * p) }

struct Opening: View {
    @EnvironmentObject private var store: Store
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.displayScale) private var scale
    @State private var start = Date()
    @State private var full = UserDefaults.standard.string(forKey: "opening.day") != Day.key()
    @State private var finished = false
    var done: () -> Void

    private var length: Double { reduce ? 0.2 : full ? 2.75 : 0.62 }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let diameter = min(360, size.width * 0.96, size.height * 0.46)
            let mid = size.height * 0.375
            let width = min(220, size.width * 0.55, size.height * 0.29)
            let top = mid + diameter * 0.55 + min(24, size.height * 0.023)
            ZStack {
                NightSky(style: store.sky)
                TimelineView(.animation(minimumInterval: 1.0 / 60, paused: reduce)) { tick in
                    let t = tick.date.timeIntervalSince(start).bounded(0...length)
                    let long = full && !reduce
                    let turn = long ? ease(ramp(t, 0.05, 1.15)) : 1
                    let progress = long ? ease(ramp(t, 0.1, 2.36)) : 1
                    let opacity = long ? ease(ramp(t, 1.83, 2.33)) : 1
                    let reveal = long ? 0.12 + 0.88 * ease(ramp(t, 0, 1.24)) : 1
                    GlassDial(kind: store.glass, material: store.readingSand, progress: progress, sand: 0,
                              flowing: turn >= 1, angle: turn < 1 ? turn * 180 : nil,
                              reveal: reveal, start: long ? start.addingTimeInterval(1.15) : nil)
                        .frame(width: diameter, height: diameter)
                        .position(x: size.width / 2, y: mid)
                    if long && t >= 0.55 && t < 2.36 {
                        Letters(time: t, center: CGPoint(x: size.width / 2, y: mid),
                                height: diameter * 0.83, top: top, width: width)
                    }
                    Wordmark()
                        .frame(width: width)
                        .overlay {
                            if long {
                                Rectangle().fill(.linearGradient(colors: [.clear, Ink.honey, .clear],
                                                                  startPoint: .leading, endPoint: .trailing))
                                    .frame(width: width * 0.45).rotationEffect(.degrees(-20))
                                    .offset(x: width * (1 - CGFloat(ramp(t, 2.1, 2.7)) * 2))
                                    .mask(Wordmark().frame(width: width))
                            }
                        }
                        .opacity(opacity)
                        .position(x: size.width / 2, y: top + width * 291 / 1050)
                }
            }
            .onAppear {
                GlassImages.shared.warm(kind: store.glass, pixels: diameter * 0.817 * scale, turn: full && !reduce)
                start = Date()
                UserDefaults.standard.set(Day.key(), forKey: "opening.day")
            }
        }
        .ignoresSafeArea()
        .environment(\.layoutDirection, .leftToRight)
        .contentShape(Rectangle())
        .onTapGesture { finish() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("وقتي ثمين، تخطَّ الافتتاحية")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { finish() }
        .task {
            do { try await Task.sleep(for: .seconds(length)) } catch { return }
            finish()
        }
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        withAnimation(.easeOut(duration: reduce ? 0 : 0.32)) { done() }
    }
}

private struct Letters: View {
    let time: Double
    let center: CGPoint
    let height: CGFloat
    let top: CGFloat
    let width: CGFloat

    var body: some View {
        Canvas { ctx, _ in
            let colors = [Color(rgb: 0xF7E2A6), Color(rgb: 0xDDB152), Color(rgb: 0xF0CC78)]
            ctx.opacity = 1 - ease(ramp(time, 1.95, 2.35))
            var layers = [Path(), Path(), Path()]
            for (i, dot) in LetterGrain.all.enumerated() where time > dot.delay {
                let p = ramp(time, dot.delay, dot.delay + 0.72)
                let e = CGFloat(1 - pow(1 - p, 3))
                let angle = dot.bearing + e * 2.4
                let distance = height * dot.distance
                let x0 = center.x + cos(angle) * distance
                let y0 = center.y + sin(angle) * distance * 0.92
                let x = x0 + (center.x + width * (dot.x - 0.5) - x0) * e
                let y = y0 + (top + dot.y * width * 582 / 1050 - y0) * pow(e, 1.35)
                let side = min(1, width / 190) * (1.5 + 0.3 * CGFloat(i % 3))
                layers[i % 3].addEllipse(in: CGRect(x: x, y: y, width: side, height: side))
            }
            for i in layers.indices { ctx.fill(layers[i], with: .color(colors[i])) }
        }
        .allowsHitTesting(false)
    }
}

struct Welcome: View {
    @EnvironmentObject private var store: Store
    @State private var goal: Double = 20
    let finish: () -> Void

    var body: some View {
        GeometryReader { geo in
            let diameter = max(132, min(320, geo.size.width * 0.85, geo.size.height * 0.39))
            ZStack {
                NightSky(glowY: 0.37, style: store.sky).ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 20) {
                        Wordmark().frame(height: min(88, geo.size.height * 0.096))
                        GlassDial(kind: store.glass, material: store.readingSand, progress: goal / 120, sand: goal / 120, flowing: true)
                            .frame(width: diameter, height: diameter)
                        VStack(spacing: 8) {
                            Text("كم من الوقت تريد أن تقرأ كل يوم؟")
                                .font(.waqti(17, bold: true)).foregroundColor(.white)
                            Text("\(ar(Int(goal))) دقيقة").font(.titleInk(32)).foregroundColor(Ink.honey)
                                .accessibilityAddTraits(.updatesFrequently)
                            Slider(value: $goal, in: 5...120, step: 5)
                                .tint(Ink.gold).accessibilityLabel("هدف القراءة اليومي بالدقائق")
                            HStack {
                                Text("٥ دقائق")
                                Spacer()
                                Text("ساعتان")
                            }.font(.waqti(13)).foregroundColor(.white.opacity(0.8))
                        }
                        ActionButton("ابدأ", tint: .gilded) {
                            store.edit { $0["goal"] = Int(goal); $0["hello"] = true }
                            store.flush()
                            finish()
                        }
                        Text("يمكنك تغيير هدفك في أي وقت").font(.waqti(13)).foregroundColor(.white.opacity(0.77))
                    }
                    .padding(.horizontal, 24).padding(.vertical, 16)
                    .frame(minHeight: geo.size.height).readingWidth(520)
                }
            }
        }
    }
}
