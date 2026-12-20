import SwiftUI

// Tablet pages keep the text column comfortable while the painted header spans the window.
struct SkyHeader<Actions: View>: View {
    @EnvironmentObject private var store: Store
    let title: String
    let subtitle: String
    let back: Bool
    let actions: Actions

    init(_ title: String, subtitle: String = "", back: Bool = true, @ViewBuilder actions: () -> Actions) {
        self.title = title
        self.subtitle = subtitle
        self.back = back
        self.actions = actions()
    }

    var body: some View {
        HStack(spacing: 12) {
            if back {
                RoundButton("arrow.backward", "رجوع", tint: .white, fill: .white.opacity(0.13)) { store.pop() }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.titleInk(back ? 23 : 29)).foregroundColor(.white)
                    .lineLimit(2).minimumScaleFactor(0.81).accessibilityAddTraits(.isHeader)
                if !subtitle.isEmpty {
                    Text(subtitle).font(.waqti(14)).foregroundColor(.white.opacity(0.84)).lineLimit(3)
                }
            }
            Spacer(minLength: 0)
            actions
        }
        .padding(.horizontal, 19).padding(.top, back ? 8 : 18).padding(.bottom, 32)
        .readingWidth()
        .background {
            ZStack {
                Ink.heading
                GeometryReader { geo in
                    CompassRose(progress: 0.36, reveal: 1, compact: true)
                        .frame(width: 300, height: 300)
                        .position(x: geo.size.width - 12, y: -40).opacity(0.25)
                }.clipped()
            }.ignoresSafeArea(edges: .top)
        }
    }
}

struct PageScreen<Content: View>: View {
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
            SkyHeader(title, subtitle: subtitle, back: back) { actions }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) { content }
                    .padding(.horizontal, 19).padding(.top, 22).padding(.bottom, 32)
                    .readingWidth()
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Ink.canvas)
            .clipShape(TopCorners(radius: 23))
        }
        .background(Ink.canvas.ignoresSafeArea())
        .navigationBarBackButtonHidden()
        .toolbar(.hidden, for: .navigationBar)
    }
}

struct TopCorners: Shape {
    var radius: CGFloat
    func path(in rect: CGRect) -> Path {
        Path(UIBezierPath(roundedRect: rect, byRoundingCorners: [.topLeft, .topRight],
                          cornerRadii: CGSize(width: radius, height: radius)).cgPath)
    }
}

struct Panel<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let content: Content
    var close: (() -> Void)?

    init(_ title: String, close: (() -> Void)? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.close = close
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(title).font(.titleInk(22)).foregroundColor(Ink.text)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                RoundButton("xmark", "إغلاق", size: 34) {
                    if let close { close() } else { dismiss() }
                }
            }.padding(.horizontal, 18).padding(.top, 18).padding(.bottom, 7)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 15) { content }
                    .padding(.horizontal, 18).padding(.vertical, 12).padding(.bottom, 18)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .foregroundColor(Ink.text).background(Ink.canvas.ignoresSafeArea())
        .presentationDragIndicator(.visible)
        .rtl()
    }
}

struct QueryBar: View {
    let title: String
    @Binding var query: String
    var submit: () -> Void

    init(_ title: String, query: Binding<String>, submit: @escaping () -> Void = {}) {
        self.title = title
        self._query = query
        self.submit = submit
    }

    var body: some View {
        HStack(spacing: 5) {
            TextField(title, text: $query)
                .font(.waqti(16)).foregroundColor(Ink.text)
                .submitLabel(.search).onSubmit(submit)
                .autocorrectionDisabled().textInputAutocapitalization(.never)
            if !query.isEmpty {
                RoundButton("xmark", "مسح", fill: .clear, size: 32) { query = "" }
            }
            RoundButton("magnifyingglass", "بحث", tint: .white, fill: Ink.sea, size: 39, action: submit)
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
    init(_ title: String = "لحظة من فضلك…") { self.title = title }
    var body: some View {
        HStack(spacing: 12) {
            ProgressView()
            Text(title).font(.waqti(14)).foregroundColor(Ink.muted)
        }.padding(16).frame(maxWidth: .infinity, alignment: .center)
    }
}
