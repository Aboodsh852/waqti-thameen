import SwiftUI

private struct Cloth {
    let top: Color
    let bottom: Color
    let stamp: Color

    init(_ top: UInt, _ bottom: UInt, _ stamp: UInt) {
        self.top = Color(rgb: top)
        self.bottom = Color(rgb: bottom)
        self.stamp = Color(rgb: stamp)
    }

    static let all = [
        Cloth(0x0E6871, 0x0A4E56, 0xEBCB80), Cloth(0x0B4149, 0x062B31, 0xE6C678),
        Cloth(0xFBF5E4, 0xEFE3C6, 0x8A6314), Cloth(0xC2933A, 0x97691A, 0xFFF4D6),
        Cloth(0xD6E8E8, 0xBCD6D7, 0x0A4E56)
    ]

    static func book(_ book: Book) -> Cloth {
        if book.local || book.paper { return all[4] }
        if book.id.hasPrefix("club-") { return all[0] }
        // Match the 32-bit Kotlin hash used for bindings on Android.
        let hash = book.id.utf16.reduce(Int32(0)) { ($0 &* 31) &+ Int32($1) }
        return all[[0, 1, 2, 0, 4, 1, 3, 2][Int(hash.magnitude % 8)]]
    }
}

struct Rosette: Shape {
    var ratio: CGFloat = 0.765
    func path(in rect: CGRect) -> Path {
        Path { path in
            let radius = min(rect.width, rect.height) / 2
            for i in 0..<16 {
                let a = CGFloat(i) * .pi / 8
                let d = radius * (i.isMultiple(of: 2) ? 1 : ratio)
                let p = CGPoint(x: rect.midX + sin(a) * d, y: rect.midY - cos(a) * d)
                if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
            }
            path.closeSubpath()
        }
    }
}

struct Cover: View {
    let book: Book
    var width: CGFloat = 90
    var council = false

    private var cloth: Cloth { council ? Cloth.all[0] : Cloth.book(book) }
    private var height: CGFloat { width / 0.685 }
    private var fontSize: CGFloat {
        let n = book.shortTitle.utf16.count
        let scale: CGFloat = n > 40 ? 0.086 : n > 24 ? 0.100 : n > 14 ? 0.118 : 0.138
        return width * scale
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: [cloth.top, cloth.bottom], startPoint: .topTrailing, endPoint: .bottomLeading)
            Canvas { ctx, size in
                let w = size.width
                let h = size.height
                let rect = CGRect(x: 0.085 * w, y: 0.085 * w, width: w * 0.77, height: h - 0.17 * w)
                var weave = Path()
                for yy in stride(from: CGFloat(0), to: h, by: CGFloat(1.75)) {
                    weave.move(to: CGPoint(x: 0, y: yy))
                    weave.addLine(to: CGPoint(x: w, y: yy + 4))
                }
                ctx.stroke(weave, with: .color(.white.opacity(0.06)), lineWidth: 0.43)
                let stops: [Gradient.Stop] = [
                    .init(color: .white.opacity(0.11), location: 0), .init(color: .clear, location: 0.45),
                    .init(color: .clear, location: 0.9), .init(color: .black.opacity(0.24), location: 0.924),
                    .init(color: .white.opacity(0.16), location: 0.944), .init(color: .black.opacity(0.18), location: 1)
                ]
                ctx.fill(Path(CGRect(origin: .zero, size: size)),
                         with: .linearGradient(Gradient(stops: stops), startPoint: .zero, endPoint: CGPoint(x: w, y: 0)))
                ctx.stroke(Path(rect), with: .color(cloth.stamp), lineWidth: max(0.65, w * 0.0095))
                if w >= 54 {
                    let inset = rect.insetBy(dx: w * 0.03, dy: w * 0.03)
                    ctx.stroke(Path(inset), with: .color(cloth.stamp), lineWidth: max(0.45, w * 0.0045))
                    for x in [inset.minX, inset.maxX] {
                        for y in [inset.minY, inset.maxY] {
                            let dx = (x == inset.minX ? 1 : -1) * w * 0.145
                            let dy = (y == inset.minY ? 1 : -1) * w * 0.145
                            var corner = Path()
                            corner.move(to: CGPoint(x: x, y: y))
                            corner.addLine(to: CGPoint(x: x + dx, y: y))
                            corner.addQuadCurve(to: CGPoint(x: x, y: y + dy), control: CGPoint(x: x + dx * 0.33, y: y + dy * 0.33))
                            corner.closeSubpath()
                            ctx.fill(corner, with: .color(cloth.stamp.opacity(0.85)))
                        }
                    }
                }
            }.environment(\.layoutDirection, .leftToRight)
            ZStack {
                Rosette().stroke(cloth.stamp, lineWidth: max(0.6, width * 0.009))
                Rosette().fill(cloth.stamp).scaleEffect(0.61)
            }
            .frame(width: width * 0.198, height: width * 0.198)
            .position(x: width * 0.47, y: height * 0.257)
            Text(book.shortTitle)
                .font(.custom("KFGQPCKSAExtra-Extra", fixedSize: fontSize))
                .foregroundColor(cloth.stamp).multilineTextAlignment(.center)
                .lineLimit(width >= 58 ? 4 : 3).minimumScaleFactor(0.62)
                .frame(width: width * 0.58, height: height * 0.44)
                .position(x: width * 0.47, y: height * 0.576)
            if width >= 76 {
                Text(book.author).font(.custom("IBMPlexSansArabic-Regular", fixedSize: width * 0.068))
                    .foregroundColor(cloth.stamp).lineLimit(1).minimumScaleFactor(0.62)
                    .frame(width: width * 0.54).position(x: width * 0.47, y: height * 0.834)
            }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: width * 0.027))
        .shadow(color: Color(rgb: 0x06282E).opacity(0.2), radius: min(12, width * 0.066), x: -1, y: 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([book.title, book.author].joined(separator: "، "))
    }
}

struct BookRow: View {
    @EnvironmentObject private var store: Store
    let book: Book
    var note = ""
    /// Inside a hall its name would repeat on every line; the book's length says more.
    var inHall = false
    var action: (() -> Void)? = nil

    var body: some View {
        Button {
            if let action { action() } else { store.push(.book(book)) }
        } label: {
            HStack(spacing: 14) {
                Cover(book: book, width: 51)
                VStack(alignment: .leading, spacing: 5) {
                    Text(book.title).font(.titleInk(18)).foregroundColor(Ink.text).lineLimit(3)
                    if !book.byline.isEmpty { Text(book.byline).font(.waqti(14)).foregroundColor(Ink.muted).lineLimit(2) }
                    if !note.isEmpty {
                        Text(note).font(.waqti(13)).foregroundColor(Ink.brass)
                    } else if store.done(book) {
                        Label("ختمته", systemImage: "checkmark.seal.fill").font(.waqti(13)).foregroundColor(Ink.brass)
                    } else if store.progress(book) > 0 {
                        Meter(fraction: store.progress(book), height: 3)
                    } else {
                        Text(inHall ? book.extent : book.topic).font(.waqti(12)).foregroundColor(Ink.teal)
                    }
                }.multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward").foregroundColor(Ink.muted).font(.caption)
            }
            .padding(.vertical, 5).contentShape(Rectangle())
        }.buttonStyle(Pressed())
    }
}

struct BookRail: View {
    @EnvironmentObject private var store: Store
    var books: [Book]
    var width: CGFloat = 90
    var resume = false

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: 16) {
                ForEach(books) { book in
                    Button {
                        if resume && !store.done(book) { store.open(book) }
                        else { store.push(.book(book)) }
                    } label: {
                        VStack(spacing: 10) {
                            Cover(book: book, width: width)
                            if store.done(book) {
                                Text("ختمته").font(.waqti(12, bold: true)).foregroundColor(Ink.brass)
                            } else if store.progress(book) > 0 {
                                Meter(fraction: store.progress(book), height: 3)
                            }
                        }.frame(width: width)
                    }.buttonStyle(Pressed())
                }
            }.padding(6)
        }
    }
}

struct Facts: View {
    let values: [(String, String)]
    var tint: Color = Ink.text
    init(_ values: [(String, String)], tint: Color = Ink.text) {
        self.values = values
        self.tint = tint
    }

    var body: some View {
        HStack(spacing: 5) {
            ForEach(values.indices, id: \.self) { i in
                if i > 0 { Rectangle().fill(tint.opacity(0.17)).frame(width: 1, height: 26) }
                VStack(spacing: 3) {
                    Text(values[i].0).font(.titleInk(21)).lineLimit(2).minimumScaleFactor(0.7).foregroundColor(tint)
                    Text(values[i].1).font(.waqti(13)).foregroundColor(tint.opacity(0.76))
                }.multilineTextAlignment(.center).frame(maxWidth: .infinity)
            }
        }
    }
}
