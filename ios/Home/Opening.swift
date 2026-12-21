import SwiftUI

/// Values are measured in the safe area, in points. Only the controls may scroll.
struct OpeningLayout {
    let wide: Bool
    let side, word, gap, shift, top, controlsTop, controlsWidth, creditMargin: CGFloat
    let showCredit: Bool

    init(size: CGSize, fontScale: CGFloat, setup: Bool) {
        let w = size.width
        let h = size.height
        wide = w >= 540 && w > h * 1.12
        let first = min(266, w * 0.56, h * 0.355)
        let extra = (fontScale - 1).bounded(0...1.2) * 166
        let controls = 257 + extra
        let room = max(104, (h - controls - 56) / 1.52)
        let last = wide ? min(244, w * 0.33, h * 0.51) : min(234, w * 0.51, room, h * 0.37)
        side = setup ? last : first
        word = side * 0.77
        gap = side * 0.075
        shift = wide && setup ? min(236, w * 0.234) : 0
        let spacing = min(34, h * 0.036)
        let lastTop = wide ? (h - last * 1.502) * 0.5 : max(10, (h - last * 1.502 - spacing - controls) * 0.5)
        top = setup ? lastTop : h * 0.458 - first * 0.751
        controlsTop = wide ? max(8, (h - controls) / 2) : top + side + gap + word * 582 / 1050 + spacing
        controlsWidth = min(402, wide ? w * 0.414 : max(0, w - 48))
        creditMargin = min(54, h * 0.054)
        showCredit = h >= 226 && w >= 215
    }

    static func turn(_ elapsed: Double) -> Double {
        let x = ((elapsed - 0.10) / 0.96).bounded(0...1)
        return x * x * (3 - 2 * x)
    }
}

struct Opening: View {
    @EnvironmentObject private var store: Store
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.displayScale) private var scale
    @ScaledMetric(relativeTo: .body) private var fontScale: CGFloat = 1
    @State private var start = Date()
    @State private var full = UserDefaults.standard.string(forKey: "opening.day") != Day.key()
    @State private var finished = false
    @State private var goal: Double = 20
    var opening: Bool
    var done: () -> Void
    var begin: () -> Void

    var body: some View {
        GeometryReader { geo in
            let frame = OpeningLayout(size: geo.size, fontScale: fontScale, setup: !opening)
            ZStack(alignment: .bottom) {
                OpeningSky(style: store.sky).ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    ZStack(alignment: .top) {
                        mark(frame).padding(.top, frame.top).offset(x: frame.shift)
                        if !opening {
                            controls
                                .frame(width: frame.controlsWidth)
                                .padding(.top, frame.controlsTop).padding(.bottom, 12)
                                .offset(x: -frame.shift)
                                .environment(\.layoutDirection, .rightToLeft)
                                .transition(.opacity)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: geo.size.height, alignment: .top)
                }
                .scrollDisabled(opening)
                if opening && frame.showCredit {
                    credit.padding(.bottom, frame.creditMargin).transition(.opacity)
                }
                if opening {
                    Color.clear.contentShape(Rectangle())
                        .onTapGesture { finish() }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("وقتي ثمين، من مشاريع جمعية الارتقاء الخيرية")
                        .accessibilityHint("تخطَّ الافتتاحية")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { finish() }
                }
            }
            .onAppear {
                start = Date()
                GlassImages.shared.warm(kind: store.glass, pixels: frame.side * 0.78 * scale, turn: opening && full && !reduce)
                if opening && full { UserDefaults.standard.set(Day.key(), forKey: "opening.day") }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .task(id: opening) {
            guard opening else { return }
            if !reduce {
                do { try await Task.sleep(for: .milliseconds(full ? 1840 : 380)) } catch { return }
            }
            finish()
        }
    }

    private func mark(_ frame: OpeningLayout) -> some View {
        VStack(spacing: frame.gap) {
            let turn = opening && full && !reduce && !finished
            TimelineView(.animation(minimumInterval: 1.0 / 60, paused: !turn)) { tick in
                let t = tick.date.timeIntervalSince(start)
                let p = turn ? OpeningLayout.turn(t) : 1
                let light = turn ? ((t - 0.87) / 0.48).bounded(0...1) : 1
                ZStack(alignment: .top) {
                    OpeningBook(reveal: light)
                    Hourglass(kind: store.glass, material: store.readingSand, fraction: opening ? 0 : goal / 120,
                              running: p >= 1, angle: p < 1 ? p * 180 : nil,
                              start: turn ? start.addingTimeInterval(1.06) : nil)
                        .frame(width: frame.side, height: frame.side * 0.78)
                }
            }
            .frame(width: frame.side, height: frame.side)
            Wordmark().frame(width: frame.word, height: frame.word * 582 / 1050)
        }
        .accessibilityHidden(true)
    }

    private var credit: some View {
        HStack(spacing: 12) {
            if let logo = Brand.charity {
                Image(uiImage: logo).renderingMode(.template).resizable().scaledToFit().frame(width: 52, height: 29)
                Rectangle().fill(Ink.honey.opacity(0.43)).frame(width: 1, height: 19)
            }
            Text("من مشاريع جمعية الارتقاء الخيرية").font(.waqti(13)).multilineTextAlignment(.center).lineLimit(2)
        }
        .padding(.horizontal, 10)
        .foregroundColor(Color(rgb: 0xE1EDEB))
        .environment(\.layoutDirection, .rightToLeft)
        .accessibilityHidden(true)
    }

    private var controls: some View {
        VStack(spacing: 6) {
            Text("كم من الوقت تريد أن تقرأ كل يوم؟")
                .font(.waqti(17)).multilineTextAlignment(.center).foregroundColor(.white)
            Text(minutesName(Int(goal))).font(.titleInk(32)).foregroundColor(Ink.honey)
                .accessibilityAddTraits(.updatesFrequently)
            Slider(value: $goal, in: 5...120, step: 5)
                .tint(Ink.gold).accessibilityLabel("هدف القراءة اليومي بالدقائق")
                .accessibilityValue(minutesName(Int(goal)))
            HStack {
                Text("٥ دقائق")
                Spacer()
                Text("ساعتان")
            }.font(.waqti(13)).foregroundColor(.white.opacity(0.83))
            ActionButton("ابدأ", tint: .gilded) {
                store.edit { $0["goal"] = Int(goal); $0["hello"] = true }
                store.flush()
                begin()
            }.padding(.top, 14)
            Text("يمكنك تغيير هدفك في أي وقت").font(.waqti(13)).foregroundColor(.white.opacity(0.8))
        }
    }

    private func finish() {
        guard opening && !finished else { return }
        finished = true
        withAnimation(.easeInOut(duration: reduce ? 0 : 0.46)) { done() }
    }
}
