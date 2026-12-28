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
}

/// The mark gathers itself from sand: the whole drawing (OpeningFilm.swift) at every cold start, and it is never cut short.
/// On the first start the daily goal follows it.
struct Opening: View {
    var opening: Bool
    var done: () -> Void
    var begin: () -> Void
    @State private var asked = false
    @State private var over = false

    var body: some View {
        ZStack {
            if asked { Welcome(begin: begin).transition(.opacity) }
            else {
                OpeningFilm {
                    guard opening, !over else { return }
                    over = true
                    withAnimation(.easeInOut(duration: 0.42)) { done() }
                }
                .ignoresSafeArea().transition(.opacity)
            }
        }
        .onAppear { asked = !opening }
        .onChange(of: opening) { now in
            if !now { withAnimation(.easeInOut(duration: 0.42)) { asked = true } }
        }
    }
}

/// First start only: how long would you like to read every day?
private struct Welcome: View {
    @EnvironmentObject private var store: Store
    @Environment(\.displayScale) private var scale
    @ScaledMetric(relativeTo: .body) private var fontScale: CGFloat = 1
    @State private var goal: Double = 20
    var begin: () -> Void

    var body: some View {
        GeometryReader { geo in
            let frame = OpeningLayout(size: geo.size, fontScale: fontScale, setup: true)
            ZStack {
                OpeningSky(style: store.sky).ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    ZStack(alignment: .top) {
                        mark(frame).padding(.top, frame.top).offset(x: frame.shift)
                        controls
                            .frame(width: frame.controlsWidth)
                            .padding(.top, frame.controlsTop).padding(.bottom, 12)
                            .offset(x: -frame.shift)
                            .environment(\.layoutDirection, .rightToLeft)
                    }
                    .frame(maxWidth: .infinity, minHeight: geo.size.height, alignment: .top)
                }
            }
            .onAppear { GlassImages.shared.warm(kind: store.glass, pixels: frame.side * 0.78 * scale, turn: false) }
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private func mark(_ frame: OpeningLayout) -> some View {
        VStack(spacing: frame.gap) {
            ZStack(alignment: .top) {
                OpeningBook(reveal: 1)
                Hourglass(kind: store.glass, material: store.readingSand, fraction: goal / 120, running: true, angle: nil, start: nil)
                    .frame(width: frame.side, height: frame.side * 0.78)
            }
            .frame(width: frame.side, height: frame.side)
            Wordmark().frame(width: frame.word, height: frame.word * 582 / 1050)
        }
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
                store.edit { $0["goal"] = Int(goal); $0["hello"] = true; $0["ladder"] = true }
                store.flush()
                begin()
            }.padding(.top, 14)
            Text("يمكنك تغيير هدفك في أي وقت").font(.waqti(13)).foregroundColor(.white.opacity(0.8))
        }
    }
}
