import SwiftUI

// Tablet pages keep the text column comfortable while the painted header spans the window.
struct SkyHeader<Actions: View>: View {
    @EnvironmentObject private var store: Store
    let title: String
    let subtitle: String
    let back: Bool
    let short: Bool
    let actions: Actions

    init(_ title: String, subtitle: String = "", back: Bool = true, short: Bool, @ViewBuilder actions: () -> Actions) {
        self.title = title
        self.subtitle = subtitle
        self.back = back
        self.short = short
        self.actions = actions()
    }

    var body: some View {
        HStack(spacing: 12) {
            if back {
                RoundButton("arrow.backward", "رجوع", tint: .white, fill: .white.opacity(0.13)) { store.pop() }
                    .keyboardShortcut(.escape, modifiers: [])
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.titleInk(short ? 20 : back ? 23 : 29)).foregroundColor(.white)
                    .lineLimit(short ? 1 : 2).minimumScaleFactor(short ? 0.7 : 0.81).accessibilityAddTraits(.isHeader)
                if !short && !subtitle.isEmpty {
                    Text(subtitle).font(.waqti(14)).foregroundColor(.white.opacity(0.84)).lineLimit(3)
                }
            }
            Spacer(minLength: 0)
            actions
        }
        .frame(minHeight: 44)
        .padding(.horizontal, short ? 14 : 19).padding(.top, short ? 2 : back ? 8 : 18).padding(.bottom, short ? 25 : 32)
        .readingWidth()
        .background {
            ZStack {
                NightSky(horizon: 0.84, glowX: 0.26, style: store.sky, words: NightSky.allWords, moon: nil).clipped()
                Ink.deep.opacity(0.23)
                GeometryReader { geo in
                    CompassRose(progress: 0.36, reveal: 1, compact: true)
                        .frame(width: 300, height: 300)
                        .position(x: geo.size.width + 24, y: -40).opacity(0.25)
                }.clipped()
            }.ignoresSafeArea(edges: .top)
        }
    }
}

struct PageScreen<Content: View>: View {
    @Environment(\.verticalSizeClass) private var verticalClass
    @Environment(\.dynamicTypeSize) private var type
    @EnvironmentObject private var store: Store
    private var short: Bool { verticalClass == .compact || type.isAccessibilitySize }
    let title: String
    let subtitle: String
    let back: Bool
    let content: Content
    private let actions: AnyView

    init(_ title: String, subtitle: String = "", back: Bool = true, @ViewBuilder content: () -> Content) {
        self.title = title
        self.subtitle = subtitle
        self.back = back
        self.actions = AnyView(EmptyView())
        self.content = content()
    }

    init<A: View>(_ title: String, subtitle: String = "", back: Bool = true,
                  @ViewBuilder actions: () -> A, @ViewBuilder content: () -> Content) {
        self.title = title
        self.subtitle = subtitle
        self.back = back
        self.actions = AnyView(actions())
        self.content = content()
    }

    var body: some View {
        VStack(spacing: -22) {
            SkyHeader(title, subtitle: subtitle, back: back, short: short) { actions }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    if short && !subtitle.isEmpty {
                        Text(subtitle).font(.waqti(14)).foregroundColor(Ink.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    content
                }
                .padding(.horizontal, 19).padding(.top, short ? 13 : 22).padding(.bottom, 32)
                .readingWidth()
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Ink.canvas)
            .clipShape(TopCorners(radius: 23, below: 120))
        }
        .background(Ink.canvas.ignoresSafeArea())
        .navigationBarBackButtonHidden()
        .toolbar(.hidden, for: .navigationBar)
        .accessibilityAction(.escape) {
            if back { store.pop() } else { store.select(.today) }
        }
    }
}

/// A page that begins with a wide sky, as the home does. What is written on the sky starts below the clock and the camera,
/// the sheet rises under it, and the first thing on the sheet stands half on the sky.
struct HeroScreen<Hero: View, Content: View>: View {
    @EnvironmentObject private var store: Store
    @State private var away = false
    private let hero: Hero
    private let content: Content

    init(@ViewBuilder hero: () -> Hero, @ViewBuilder content: () -> Content) {
        self.hero = hero()
        self.content = content()
    }

    var body: some View {
        GeometryReader { screen in
            let top = screen.safeAreaInsets.top
            ScrollView(showsIndicators: false) {
                VStack(spacing: -56) {
                    hero
                        .padding(.top, top + 8).padding(.bottom, 74)
                        .background {
                            NightSky(horizon: 0.80, glowX: 0.5, glowY: 0.34, style: store.sky,
                                     words: CGRect(x: 0, y: 0.44, width: 1, height: 0.56), moon: CGPoint(x: 0.86, y: 0.30))
                        }
                        .overlay(alignment: .bottom) { TopCorners(radius: 26).fill(Ink.canvas).frame(height: 28) }
                        .background {
                            GeometryReader { sky in
                                Color.clear.onChange(of: sky.frame(in: .global).maxY < top + 4) { gone in away = gone }
                            }
                        }
                    LazyVStack(alignment: .leading, spacing: 16) { content }
                        .padding(.horizontal, 19).padding(.bottom, 32).readingWidth()
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .ignoresSafeArea(edges: .top)
            // The clock is written in white: a strip of night stays under it when the page has moved up.
            .overlay(alignment: .top) {
                LinearGradient(colors: [Ink.deep, Ink.lagoon], startPoint: .top, endPoint: .bottom)
                    .frame(height: top).opacity(away ? 1 : 0).animation(.easeOut(duration: 0.18), value: away)
                    .ignoresSafeArea(edges: .top).allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .background(Ink.canvas.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }
}

/// Every page of the app begins with a dark sky, so the hour and the battery above it are written in white.
/// SwiftUI gives this only to pages with a visible navigation bar. A clear window above the app speaks for the bar instead.
@MainActor final class SkyStatusBar: UIViewController {
    static let shared = SkyStatusBar()
    private static var window: UIWindow?
    var concealed = false {
        didSet { if oldValue != concealed { UIView.animate(withDuration: 0.22) { self.setNeedsStatusBarAppearanceUpdate() } } }
    }
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
    override var prefersStatusBarHidden: Bool { concealed }
    override var preferredStatusBarUpdateAnimation: UIStatusBarAnimation { .fade }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .all }

    override func loadView() {
        view = UIView()
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        view.accessibilityElementsHidden = true
    }

    static func attach() {
        guard window == nil, let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        let clear = UIWindow(windowScene: scene)
        clear.windowLevel = UIWindow.Level(rawValue: 1)
        clear.backgroundColor = .clear
        clear.isUserInteractionEnabled = false
        clear.accessibilityElementsHidden = true
        clear.rootViewController = shared
        clear.isHidden = false
        window = clear
    }
}

struct TopCorners: Shape {
    var radius: CGFloat
    /// Room under the frame, so that a page goes on beneath the home indicator.
    var below: CGFloat = 0
    func path(in rect: CGRect) -> Path {
        let rect = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height + below)
        return Path(UIBezierPath(roundedRect: rect, byRoundingCorners: [.topLeft, .topRight],
                          cornerRadii: CGSize(width: radius, height: radius)).cgPath)
    }
}

struct Panel<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.verticalSizeClass) private var verticalClass
    let title: String
    let content: Content
    var close: (() -> Void)?

    init(_ title: String, close: (() -> Void)? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.close = close
        self.content = content()
    }

    private func dismissPanel() {
        if let close { close() } else { dismiss() }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(title).font(.titleInk(22)).foregroundColor(Ink.text)
                    .lineLimit(verticalClass == .compact ? 1 : 2).minimumScaleFactor(0.75)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                RoundButton("xmark", "إغلاق", size: 40, action: dismissPanel)
                    .keyboardShortcut(.escape, modifiers: [])
            }.padding(.horizontal, 18).padding(.top, verticalClass == .compact ? 6 : 18).padding(.bottom, 7)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 15) { content }
                    .padding(.horizontal, 18).padding(.vertical, 12).padding(.bottom, 18)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .foregroundColor(Ink.text).background(Ink.canvas.ignoresSafeArea())
        .presentationDragIndicator(.visible)
        .accessibilityAction(.escape) { dismissPanel() }
        .rtl()
    }
}

struct QueryBar: View {
    let title: String
    @Binding var query: String
    @FocusState private var editing: Bool
    var submit: () -> Void

    init(_ title: String, query: Binding<String>, submit: @escaping () -> Void = {}) {
        self.title = title
        self._query = query
        self.submit = submit
    }

    private func search() {
        guard !query.trimmed.isEmpty else { editing = true; return }
        editing = false
        submit()
    }

    var body: some View {
        HStack(spacing: 5) {
            TextField(title, text: $query)
                .font(.waqti(16)).foregroundColor(Ink.text)
                .focused($editing).submitLabel(.search).onSubmit(search)
                .autocorrectionDisabled().textInputAutocapitalization(.never)
            if !query.isEmpty {
                RoundButton("xmark", "مسح", fill: .clear, size: 32) { query = ""; editing = true }
            }
            RoundButton("magnifyingglass", "بحث", tint: .white, fill: Ink.sea, size: 39, action: search)
        }
        .padding(.leading, 16).padding(.trailing, 4).padding(.vertical, 3)
        .background(Ink.canvas, in: Capsule())
        .overlay(Capsule().stroke(Ink.teal.opacity(0.25)))
    }
}

struct NumberSetting: View {
    let title: String
    let value: Int
    let bounds: ClosedRange<Int>
    var step = 1
    let change: (Int) -> Void

    var body: some View {
        HStack(spacing: 6) {
            Text(title).font(.waqti(15, bold: true)).foregroundColor(Ink.text)
            Spacer(minLength: 0)
            RoundButton("minus", "تقليل " + title, size: 36) {
                change((value - step).bounded(bounds))
            }.disabled(value <= bounds.lowerBound)
            Text(ar(value)).font(.titleInk(19)).frame(minWidth: 34).foregroundColor(Ink.text)
            RoundButton("plus", "زيادة " + title, size: 36) {
                change((value + step).bounded(bounds))
            }.disabled(value >= bounds.upperBound)
        }
    }
}

struct InlineProblem: View {
    let message: String
    init(_ message: String) { self.message = message }
    var body: some View {
        if !message.isEmpty {
            Label(message, systemImage: "exclamationmark.circle").font(.waqti(14, bold: true))
                .foregroundColor(Ink.error).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct Loading: View {
    let title: String
    @State private var long = false
    init(_ title: String = "لحظة من فضلك…") { self.title = title }
    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 12) {
                ProgressView()
                Text(title).font(.waqti(14)).foregroundColor(Ink.muted)
            }
            if long { Text("الاتصال بطيء، ما زلنا نحاول").font(.waqti(13)).foregroundColor(Ink.muted) }
        }.padding(16).frame(maxWidth: .infinity, alignment: .center)
            .task {
                try? await Task.sleep(for: .seconds(8))
                if !Task.isCancelled { withAnimation { long = true } }
            }
    }
}

/// No silent waiting: after a moment it says what is happening, and after a while, why it takes so long.
struct SlowNote: View {
    let what: String
    var color: Color = Ink.muted
    @State private var step = 0
    var body: some View {
        Text(step < 2 ? what : "الاتصال بطيء، ما زلنا نحاول").font(.waqti(14)).foregroundColor(color)
            .opacity(step == 0 ? 0 : 1).animation(.easeInOut(duration: 0.3), value: step)
            .task {
                for next in 1...2 {
                    try? await Task.sleep(for: .milliseconds(next == 1 ? 900 : 7000))
                    if Task.isCancelled { return }
                    step = next
                }
            }
    }
}
