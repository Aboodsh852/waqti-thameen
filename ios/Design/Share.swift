import SwiftUI
import UIKit

struct ShareItem: Identifiable {
    let id = UUID()
    let items: [Any]
    /// a saying is first shown on its card, where the reader may choose another scene
    var card: CardAsk?

    static func text(_ text: String) -> ShareItem { ShareItem(items: [text]) }

    static func quote(text: String, title: String, detail: String, note: String = "") -> ShareItem {
        ShareItem(items: [], card: CardAsk(text: text, title: title, detail: [detail, note].filter { !$0.isEmpty }.joined(separator: "، ")))
    }

    @MainActor
    static func diploma(name: String, book: Book, days: Int, points: Int) -> ShareItem {
        let card = DiplomaArtwork(name: name, book: book, days: days, points: points)
        return render(card, fallback: "أتمّ \(name) قراءة «\(book.title)» في مجلس القراءة، ونال \(ar(points)) نقطة.")
    }

    @MainActor
    static func harvest(_ harvest: Harvest, streak: Int, kind: Int) -> ShareItem {
        let card = HarvestArtwork(harvest: harvest, streak: streak, kind: kind)
        return render(card, fallback: "قرأت \(minutesName(harvest.earned)) مع وقتي ثمين.")
    }

    @MainActor
    private static func render<V: View>(_ card: V, fallback: String) -> ShareItem {
        let art = card.rtl().environment(\.colorScheme, .light).environment(\.dynamicTypeSize, .large)
        let renderer = ImageRenderer(content: art)
        renderer.scale = 3
        renderer.isOpaque = true
        guard let image = renderer.uiImage else { return .text(fallback) }
        return ShareItem(items: [image])
    }
}

struct ActivitySheet: View {
    let item: ShareItem
    var body: some View {
        if let card = item.card { CardSheet(ask: card) } else { ActivityBoard(item: item) }
    }
}

private struct ActivityBoard: UIViewControllerRepresentable {
    typealias Coordinator = Void
    typealias UIViewControllerType = UIActivityViewController

    let item: ShareItem
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let sheet = UIActivityViewController(activityItems: item.items, applicationActivities: nil)
        if let popover = sheet.popoverPresentationController {
            popover.sourceView = sheet.view
            popover.sourceRect = CGRect(x: 0, y: 0, width: 1, height: 1)
            popover.permittedArrowDirections = []
        }
        return sheet
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

private struct ParchmentBorder: View {
    var body: some View {
        ZStack {
            Color(rgb: 0xFCF5E4)
            Rectangle().stroke(Ink.gold.opacity(0.9), lineWidth: 1.4).padding(13)
            Rectangle().stroke(Ink.gold.opacity(0.65), lineWidth: 0.5).padding(18)
            VStack {
                HStack { stamp; Spacer(); stamp }
                Spacer()
                HStack { stamp; Spacer(); stamp }
            }.padding(8)
        }
    }

    private var stamp: some View {
        Rosette().fill(Ink.sea).frame(width: 18, height: 18)
            .overlay(Rosette().fill(Ink.honey).frame(width: 10, height: 10))
    }
}

struct CardAsk {
    let text: String
    let title: String
    let detail: String
}

/// Five hundred drawn scenes in one file that Android and iPhone read alike: a line for each, the colours of its sky and ink, then its shapes. Made by tools/cards.
struct CardScene {
    static let count = 500
    /// 181 shares no divisor with 500: every scene passes before one returns, and two of a kind never follow one another
    private static let step = 181
    private static let rows: [Substring] = {
        guard let file = Assets.url("scenes", "txt"), let all = try? String(contentsOf: file, encoding: .utf8) else { return [] }
        return all.split(whereSeparator: \.isNewline)
    }()

    let sky: UIColor
    let low: UIColor
    let ink: UIColor
    let dark: Bool
    let shapes: [Substring]

    init?(_ number: Int) {
        guard !Self.rows.isEmpty else { return nil }
        let parts = Self.rows[((number % Self.rows.count) + Self.rows.count) % Self.rows.count].split(separator: "\t")
        let head = parts[0].split(separator: " ")
        guard head.count == 4 else { return nil }
        sky = Self.colour(head[0]); low = Self.colour(head[1]); ink = Self.colour(head[2]); dark = head[3] == "1"; shapes = Array(parts.dropFirst())
    }

    static func deal(_ store: UserDefaults = .standard) -> Int {
        let start = (store.object(forKey: "cards-start") as? Int) ?? Int.random(in: 0..<count), turn = store.integer(forKey: "cards-turn")
        store.set(start, forKey: "cards-start")
        store.set((turn + 1) % count, forKey: "cards-turn")
        return (start + step * turn) % count
    }

    private static func colour(_ hex: Substring, _ alpha: CGFloat = 1) -> UIColor {
        let v = UInt32(hex, radix: 16) ?? 0
        return UIColor(red: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: alpha)
    }

    private static func number(_ text: Substring) -> CGFloat { CGFloat(Double(text) ?? 0) }

    /// the strip is 1080 wide and 260 tall, its top at zero
    func draw(in c: CGContext) {
        c.setLineCap(.round)
        c.setLineJoin(.round)
        for shape in shapes {
            switch shape.first {
            case "f":
                let p = shape.split(separator: " ", maxSplits: 3)
                c.addPath(Self.trace(p[3])); c.setFillColor(Self.colour(p[1], Self.number(p[2])).cgColor); c.fillPath()
            case "l":
                let p = shape.split(separator: " ", maxSplits: 4)
                c.addPath(Self.trace(p[4])); c.setStrokeColor(Self.colour(p[1], Self.number(p[2])).cgColor); c.setLineWidth(Self.number(p[3])); c.strokePath()
            default:
                let p = shape.split(separator: " "), r = Self.number(p[5])
                c.setFillColor(Self.colour(p[1], Self.number(p[2])).cgColor)
                c.fillEllipse(in: CGRect(x: Self.number(p[3]) - r, y: Self.number(p[4]) - r, width: r * 2, height: r * 2))
            }
        }
    }

    /// a path of the orders M, L, C, Q and Z alone
    static func trace(_ d: Substring) -> CGPath {
        let path = CGMutablePath()
        var order: Character = "M", v: [CGFloat] = [], word = ""
        func point(_ i: Int) -> CGPoint { CGPoint(x: v[i], y: v[i + 1]) }
        func take() {
            guard !word.isEmpty else { return }
            v.append(CGFloat(Double(word) ?? 0)); word = ""
            guard v.count == (order == "C" ? 6 : order == "Q" ? 4 : 2) else { return }
            switch order {
            case "M": path.move(to: point(0))
            case "L": path.addLine(to: point(0))
            case "Q": path.addQuadCurve(to: point(2), control: point(0))
            default: path.addCurve(to: point(4), control1: point(0), control2: point(2))
            }
            v = []
        }
        for ch in d {
            if ch == "Z" { take(); path.closeSubpath() } else if ch.isLetter { take(); order = ch; v = [] } else if ch == " " { take() } else { if ch == "-" { take() }; word.append(ch) }
        }
        take()
        return path
    }
}

/// The card of a saying: a square of 1080 with the words in its very middle, taller only for a very long text. The association and its link stand in the
/// right corner, the initiative in the left.
enum QuoteCard {
    private static let width: CGFloat = 1080, strip: CGFloat = 260, room: CGFloat = 364

    private static func face(_ name: String, _ size: CGFloat) -> UIFont { UIFont(name: name, size: size) ?? .systemFont(ofSize: size) }

    private static func written(_ text: String, _ font: UIFont, _ ink: UIColor) -> NSAttributedString {
        let style = NSMutableParagraphStyle()
        style.baseWritingDirection = .rightToLeft
        let s = NSMutableAttributedString(string: text, attributes: [.font: font, .foregroundColor: ink, .paragraphStyle: style])
        // the signs of prayer are missing in the face of the books
        for (i, u) in text.utf16.enumerated() where (0xFD40...0xFD4F).contains(u) || u == 0xFDCF || (0xFDFB...0xFDFF).contains(u) && u != 0xFDFC {
            s.addAttribute(.font, value: face("NotoNaskhArabic-Regular", font.pointSize), range: NSRange(location: i, length: 1))
        }
        return s
    }

    /// the lines of a text no wider than the measure; a line break of its own is kept
    private static func lines(_ s: NSAttributedString, _ setter: CTTypesetter, _ measure: CGFloat) -> [NSRange] {
        let text = s.string as NSString
        var out: [NSRange] = [], at = 0
        while at < text.length {
            var n = max(1, CTTypesetterSuggestLineBreak(setter, at, Double(measure)))
            let stop = text.range(of: "\n", range: NSRange(location: at, length: min(n, text.length - at)))
            if stop.location != NSNotFound { n = stop.location - at + 1 }
            out.append(NSRange(location: at, length: n)); at += n
        }
        return out
    }

    private static func put(_ s: NSAttributedString, _ y: CGFloat, _ c: CGContext, middle: CGFloat = width / 2) {
        let line = CTLineCreateWithAttributedString(s), w = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        c.saveGState()
        c.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        c.textPosition = CGPoint(x: middle - w / 2, y: y)
        CTLineDraw(line, c)
        c.restoreGState()
    }

    private static func trimmed(_ s: NSAttributedString, _ r: NSRange) -> NSAttributedString {
        let t = s.string as NSString, empty = CharacterSet.whitespacesAndNewlines
        var a = r.location, b = r.location + r.length
        func blank(_ i: Int) -> Bool { UnicodeScalar(t.character(at: i)).map(empty.contains) ?? false }
        while b > a, blank(b - 1) { b -= 1 }
        while a < b, blank(a) { a += 1 }
        return s.attributedSubstring(from: NSRange(location: a, length: b - a))
    }

    private static func mark(_ image: UIImage?, _ box: CGRect, _ tint: UIColor?) {
        guard let image else { return }
        if let tint { image.withTintColor(tint, renderingMode: .alwaysOriginal).draw(in: box) } else { image.draw(in: box) }
    }

    static func image(_ ask: CardAsk, scene number: Int) -> UIImage? {
        guard let scene = CardScene(number) else { return nil }
        let text = ask.text.clipped(700).trimmingCharacters(in: .whitespacesAndNewlines)
        var size: CGFloat = 80
        func set() -> (NSAttributedString, CTTypesetter) { let s = written(text, face("KFGQPCUthmanTahaNaskh", size), scene.ink); return (s, CTTypesetterCreateWithAttributedString(s)) }
        var (body, setter) = set(), rows = lines(body, setter, width - 180)
        while CGFloat(rows.count) * size * 1.6 > room, size > 42 { size -= 2; (body, setter) = set(); rows = lines(body, setter, width - 180) }
        // the narrowest measure that keeps the number of lines, so that they come near in length
        var low = (width - 180) / 2, high = width - 180
        while high - low > 8 { let m = (low + high) / 2; if lines(body, setter, m).count > rows.count { low = m } else { high = m } }
        rows = lines(body, setter, high)

        let tall = CGFloat(rows.count) * size * 1.6, height = (width + max(0, tall - room)).rounded(), ground = height - strip
        let foot: CGFloat = ask.title.isEmpty && ask.detail.isEmpty ? 0 : 128
        let first = height / 2 - (tall + foot) / 2 + size * 1.06, end = first + CGFloat(rows.count - 1) * size * 1.6 + size * 0.5
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { page in
            let c = page.cgContext
            if let air = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [scene.sky.cgColor, scene.low.cgColor] as CFArray, locations: [0.45, 1]) {
                c.drawLinearGradient(air, start: .zero, end: CGPoint(x: 0, y: height), options: [])
            }
            c.saveGState(); c.translateBy(x: 0, y: ground); scene.draw(in: c); c.restoreGState()
            let pale = scene.dark ? UIColor(red: 0.97, green: 0.945, blue: 0.875, alpha: 1) : nil
            mark(Brand.charity, CGRect(x: width - 70 - 162, y: 60, width: 162, height: 88), pale)
            put(NSAttributedString(string: "alerteqaa.org", attributes: [.font: face("IBMPlexSansArabic-Regular", 23), .foregroundColor: pale ?? UIColor(red: 74 / 255, green: 62 / 255, blue: 151 / 255, alpha: 1)]), 190, c, middle: width - 70 - 81)
            mark(Brand.emblem, CGRect(x: 73, y: 58, width: 98, height: 81), pale)
            mark(Brand.word, CGRect(x: 70, y: 145, width: 104, height: 58), pale ?? UIColor(red: 23 / 255, green: 128 / 255, blue: 140 / 255, alpha: 1))
            for (i, row) in rows.enumerated() { put(trimmed(body, row), first + CGFloat(i) * size * 1.6, c) }
            if foot > 0 {
                c.setFillColor(UIColor(red: 201 / 255, green: 164 / 255, blue: 92 / 255, alpha: 1).cgColor)
                c.addPath(CGPath(roundedRect: CGRect(x: width / 2 - 32, y: end + 16, width: 64, height: 3), cornerWidth: 1.5, cornerHeight: 1.5, transform: nil)); c.fillPath()
            }
            if !ask.title.isEmpty { put(written(ask.title.clipped(60), face("KFGQPCKSARegular-Bold", 37), scene.ink), end + 70, c) }
            if !ask.detail.isEmpty { put(written(ask.detail.clipped(90), face("IBMPlexSansArabic-Regular", 27), scene.ink.withAlphaComponent(0.76)), end + 112, c) }
        }
    }
}

/// the reader sees his card, asks for another scene, then shares it
struct CardSheet: View {
    let ask: CardAsk
    @State private var number = CardScene.deal()
    @State private var made: UIImage?
    @State private var share: ShareItem?

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Group {
                    if let made {
                        Image(uiImage: made).resizable().scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .accessibilityLabel("بطاقة المقتطف: \(ask.text)")
                    } else {
                        RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Ink.mist).aspectRatio(1, contentMode: .fit)
                    }
                }.frame(maxWidth: 520)
                HStack(spacing: 12) {
                    Button { number = CardScene.deal() } label: { Label("منظر آخر", systemImage: "arrow.clockwise").frame(maxWidth: .infinity, minHeight: 50) }
                        .foregroundColor(Ink.teal).background(Ink.mist, in: Capsule())
                    Button { if let made { share = ShareItem(items: [made]) } } label: { Label("شارك", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity, minHeight: 50) }
                        .foregroundColor(.white).background(Ink.sea, in: Capsule()).disabled(made == nil)
                }.font(.waqti(16, bold: true)).buttonStyle(Pressed()).frame(maxWidth: 520)
            }.padding(22).frame(maxWidth: .infinity)
        }
        .rtl()
        .task(id: number) { made = QuoteCard.image(ask, scene: number) }
        .sheet(item: $share) { ActivityBoard(item: $0) }
        .presentationDetents([.height(min(UIScreen.main.bounds.width, 564) + 124), .large])
        .presentationDragIndicator(.visible)
    }
}

private struct DiplomaArtwork: View {
    let name: String
    let book: Book
    let days: Int
    let points: Int
    var body: some View {
        VStack(spacing: 18) {
            HStack(spacing: 20) {
                Wordmark(color: Ink.sea).frame(width: 90)
                if let logo = Brand.charity { Image(uiImage: logo).resizable().scaledToFit().frame(width: 105) }
            }
            Text("شهادة إتمام القراءة").font(.titleInk(36)).foregroundColor(Ink.sea)
            Text("يشهد مجلس القراءة في مبادرة وقتي ثمين بأنّ").font(.waqti(15))
            Text(name).font(.titleInk(29)).foregroundColor(Ink.brass)
            Text("أتمّ قراءة كتاب").font(.waqti())
            Text(quoted(book.title)).font(.manuscript(26, bold: true)).foregroundColor(Ink.sea)
            if !book.author.isEmpty { Text(book.author).font(.waqti(15)) }
            Facts([(ar(days), unit(days, "أوراد", "وِردًا", "وِرد")), (ar(points), unit(points, "نقاط", "نقطة"))])
            Rosette().fill(Ink.leaf).frame(width: 46, height: 46)
                .overlay(Image(systemName: "checkmark").foregroundColor(Ink.sea).font(.title2))
            Text("مبادرة وقتي ثمين من مشاريع جمعية الارتقاء الخيرية")
                .font(.waqti(13, bold: true)).foregroundColor(Ink.sea)
        }.multilineTextAlignment(.center).foregroundColor(Ink.text)
            .padding(.horizontal, 42).padding(.vertical, 44).frame(width: 440)
            .background(ParchmentBorder())
    }
}

private struct HarvestArtwork: View {
    let harvest: Harvest
    let streak: Int
    let kind: Int
    var body: some View {
        VStack(spacing: 18) {
            Wordmark().frame(width: 86)
            GlassDial(kind: kind, progress: 1, sand: 1, flowing: false).frame(width: 220, height: 220)
            Text("قرأت \(minutesName(harvest.earned))").font(.titleInk(28)).foregroundColor(Ink.honey)
            if let book = harvest.book {
                Text(book.shortTitle).font(.manuscript(23)).foregroundColor(.white).multilineTextAlignment(.center)
            }
            Facts([(ar(harvest.pages), unit(harvest.pages, "صفحات", "صفحة")), (ar(streak), unit(streak, "أيام متتابعة", "يومًا متتابعًا", "يوم متتابع"))], tint: .white)
        }.padding(34).frame(width: 400).background(NightSky(words: CGRect(x: 0, y: 0.5, width: 1, height: 0.5), moon: CGPoint(x: 0.13, y: 0.10), lowSun: false))
    }
}
