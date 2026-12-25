import SwiftUI

struct Dock: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var clock: FocusClock
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            item(.today, "house", "house.fill")
            item(.library, "books.vertical", "books.vertical.fill")
            timer
            item(.ask, "questionmark.bubble", "questionmark.bubble.fill")
            item(.account, "person", "person.fill")
        }
        .padding(.horizontal, 8).padding(.bottom, 5).padding(.top, 4)
        .readingWidth(680)
        .background(Ink.canvas.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(Ink.faint).frame(height: 0.6).allowsHitTesting(false) }
    }

    private func item(_ tab: AppTab, _ symbol: String, _ selectedSymbol: String) -> some View {
        let selected = tab == store.tab
        return Button {
            if !selected { Sensory.shared.tap(); store.select(tab) }
        } label: {
            VStack(spacing: 4) {
                Image(systemName: selected ? selectedSymbol : symbol)
                    .font(.system(size: 20, weight: .medium)).frame(height: 23)
                Text(tab.rawValue).font(.waqti(12, bold: selected)).lineLimit(1).minimumScaleFactor(0.72)
            }
            .foregroundColor(selected ? Ink.teal : Ink.muted)
            .frame(maxWidth: .infinity, minHeight: 54).contentShape(Rectangle())
        }
        .buttonStyle(Pressed()).accessibilityLabel(tab.rawValue)
        .accessibilityIdentifier("dock." + String(describing: tab))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var timer: some View {
        Button { store.focusVisible = true } label: {
            VStack(spacing: 1) {
                ZStack {
                    Circle().fill(Ink.heading)
                    CompassRose(progress: store.dailyFraction, compact: true)
                    Hourglass(kind: store.glass, material: store.readingSand, fraction: store.dailyFraction, running: clock.isRunning)
                        .frame(width: 34, height: 49)
                }
                .frame(width: 61, height: 61).overlay(Circle().stroke(Ink.gold, lineWidth: 1))
                .background(Circle().fill(Ink.canvas).padding(-4))
                .offset(y: -16).padding(.bottom, -16)
                // one button, not a button with a second thing inside it: VoiceOver and the tests reached the glass instead
                .accessibilityHidden(true)
                if clock.hasSession {
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        Text(clock.face().display).lineLimit(1).minimumScaleFactor(0.7)
                            .environment(\.layoutDirection, .leftToRight)
                    }
                } else { Text("الساعة").lineLimit(1).minimumScaleFactor(0.72) }
            }
            .font(.waqti(12, bold: true)).foregroundColor(Ink.teal)
            .frame(maxWidth: .infinity, minHeight: 54)
        }
        .buttonStyle(Pressed()).accessibilityLabel("ساعة القراءة").accessibilityIdentifier("dock.focus")
        .accessibilityValue(clock.hasSession ? clock.face().display : "جاهزة للبدء")
    }
}

struct GainView: View {
    let amount: Int
    @State private var start = Date()
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduce)) { tick in
            let t = max(0, tick.date.timeIntervalSince(start))
            ZStack {
                if !reduce {
                    Canvas { ctx, size in
                        let r = size.width * CGFloat((1 - exp(-t * 2.4)) / 2.4)
                        for i in 0..<84 {
                            let a = CGFloat(i) * 2.39996
                            let v = 0.25 + 0.73 * CGFloat((i * 23) % 79) / 79
                            let x = size.width / 2 + r * v * cos(a)
                            let y = size.height * 0.4 + r * v * sin(a) + CGFloat(220 * t * t)
                            let dot = CGRect(x: x, y: y, width: 3.8, height: 3.8)
                            ctx.fill(Path(ellipseIn: dot), with: .color(i.isMultiple(of: 3) ? Ink.honey : Ink.gold))
                        }
                    }
                }
                Text("+\(ar(amount)) نقطة").font(.titleInk(25)).foregroundColor(Ink.darkGold)
                    .padding(.horizontal, 24).padding(.vertical, 12).background(Ink.leaf, in: Capsule())
                    .shadow(color: .black.opacity(0.2), radius: 18, y: 7).offset(y: -50)
            }.opacity(reduce ? 1 : ((1.75 - t) * 3).bounded(0...1))
        }
        .onAppear { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    }
}
