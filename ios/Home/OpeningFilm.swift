import MetalKit
import SwiftUI

// The opening is a live drawing, not a video: grains of sand gather into an hourglass, the glass turns over, the book opens,
// and the sand writes the name. The graphics card draws the sand and the app draws the mark, so it is sharp on every screen.
// The same numbers run on Android (OpeningFilm.kt). Times inside are the drawing's own seconds: `pace` of them pass in one real second.

/// one unit of the mark's own drawing (1263 wide) in the space where the sand flies
private let unit = 0.00285
private let glassX = (602.0 - 631) * unit, glassY = (782.0 - 403) * unit
private let nameX = (652.0 - 631) * unit, nameY = (782.0 - 1272) * unit
private let nameWide = 888.0, nameTall = 888.0 * 64.69 / 116.62

private func blend(_ a: Double, _ b: Double, _ u: Double) -> Double { a + (b - a) * u }
private func span(_ t: Double, _ a: Double, _ b: Double) -> Double { min(1, max(0, (t - a) / (b - a))) }
private func io3(_ u: Double) -> Double { u < 0.5 ? 4 * u * u * u : 1 - pow(2 - 2 * u, 3) / 2 }
private func io2(_ u: Double) -> Double { u < 0.5 ? 2 * u * u : 1 - pow(2 - 2 * u, 2) / 2 }
private func slow(_ t: Double, _ a: Double, _ b: Double) -> Double { io3(span(t, a, b)) }
private func soft(_ t: Double, _ a: Double, _ b: Double) -> Double { io2(span(t, a, b)) }
private func overshoot(_ u: Double) -> Double { 1 + 2.55 * pow(u - 1, 3) + 1.55 * pow(u - 1, 2) }
private func spring(_ u: Double) -> Double { u >= 1 ? 1 : 1 - exp(-6.2 * u) * cos(10.5 * u) }
private func mixed(_ a: UInt, _ b: UInt, _ u: Double) -> Color {
    func part(_ shift: UInt) -> Double { blend(Double((a >> shift) & 255), Double((b >> shift) & 255), u) / 255 }
    return Color(.sRGB, red: part(16), green: part(8), blue: part(0), opacity: 1)
}

/// Where the eye stands: near the hourglass at first, then drawing back until the whole mark is in sight, on every shape of screen.
struct OpeningEye {
    let x, y, far, lens, cx, cy, scale: Double
    init(width w: Double, height h: Double, at t: Double) {
        let wide = min(w, h * (w > h ? 0.95 : 0.62)), pull = slow(t, 1.5, 3.3)
        x = blend(glassX, 0, pull)
        y = blend(glassY, -1.05, pull)
        far = blend(6.4, 10.6, pull)
        lens = 1.8652 * wide
        cx = w / 2
        cy = h * 0.43 + 0.176 * wide
        scale = unit * lens / far
    }
    func px(_ at: Double) -> Double { cx + ((at - 631) * unit - x) * lens / far }
    func py(_ at: Double) -> Double { cy - ((782 - at) * unit - y) * lens / far }
}

/// The mark, drawn from the logo's own lines.
final class OpeningMark: @unchecked Sendable {
    static let shared = OpeningMark()
    private struct Dot { var x, y, w: Double }
    private let left, right, sand, spine, name: CGPath
    private let caps, pages, cover: [CGPath]
    private let halos: [[Dot]]
    private let flow: [Dot]
    private let rays: [[Double]] = [[828, 239, 882, 197], [884, 378, 952, 372], [868, 512, 935, 537], [378, 583, 322, 630], [322, 454, 258, 463], [338, 314, 274, 289]]

    private init() {
        left = Self.pen(Self.spline([401, 94, 3, 387, 130, 11, 383, 175, 17, 396, 232, 18, 440, 287, 16, 515, 330, 12, 563, 365, 13, 577, 403, 14,
                                     562, 452, 11, 512, 520, 10, 463, 586, 13, 444, 645, 14, 455, 700, 10, 495, 752, 3]), 1)
        right = Self.pen(Self.spline([716, 50, 3, 744, 95, 10, 757, 150, 17, 746, 220, 19, 702, 283, 17, 648, 335, 13, 626, 378, 12, 640, 428, 8,
                                      694, 476, 9, 762, 520, 12, 806, 572, 15, 821, 628, 14, 804, 702, 3]), 1)
        sand = Self.path("M415,182C438,158 470,155 512,174C565,198 628,203 672,162C690,145 700,134 711,121C718,165 714,206 690,242C660,287 606,312 601,362C605,420 614,490 621,560C634,640 700,690 772,702C690,703 592,720 510,742C572,690 609,632 609,560C607,490 596,425 588,364C577,318 520,290 480,262C444,238 416,212 415,182Z")
        caps = ["M401,95C455,64 620,44 713,46C700,64 500,92 401,95Z", "M495,760C525,738 700,714 803,711C770,732 600,762 495,760Z"].map(Self.path)
        pages = ["M222,806C300,838 400,813 470,821C562,834 612,892 626,946C540,892 350,866 130,873Z", "M1041,806C963,838 863,813 793,821C701,834 651,892 637,946C723,892 913,866 1133,873Z"].map(Self.path)
        cover = ["M80,911L113,889C300,891 490,925 628,966C480,933 290,909 80,911Z", "M1183,911L1150,889C963,891 773,925 635,966C783,933 973,909 1183,911Z"].map(Self.path)
        spine = Self.path("M230,926C400,933 545,960 631,987C717,960 862,933 1033,926C880,944 725,980 631,1012C537,980 382,944 230,926Z")
        let side: CGFloat = 652 - nameWide / 2, top: CGFloat = 1272 - nameTall / 2, grow: CGFloat = nameWide / 116.62
        var place = CGAffineTransform(translationX: side, y: top)
        place = place.scaledBy(x: grow, y: grow)
        place = place.translatedBy(x: -5.12, y: -4.5)
        let word = Self.path(Assets.text("opening_word", "path", folder: "Brand"))
        name = word.copy(using: &place) ?? word
        let arcs: [(Double, Double, Double)] = [(241, 130, 211), (197, 127, 207), (241, -46, 37), (197, -40, 33)]
        var rings: [[Dot]] = []
        for arc in arcs {
            var ring: [Dot] = []
            for i in 0...40 {
                let degrees: Double = arc.1 + (arc.2 - arc.1) * Double(i) / 40
                let a: Double = degrees * Double.pi / 180
                ring.append(Dot(x: 601 + arc.0 * cos(a), y: 396 + arc.0 * sin(a), w: 7))
            }
            rings.append(ring)
        }
        halos = rings
        flow = Self.spline([560, 180, 60, 628, 240, 34, 606, 310, 14, 596, 372, 7, 604, 450, 7, 612, 540, 9, 618, 610, 22, 640, 690, 70])
    }

    /// reads M, C, L and Z with whole coordinates, which is all the logo uses
    static func path(_ text: String) -> CGPath {
        let path = CGMutablePath()
        var kind: Character = " ", token = "", n: [CGFloat] = []
        func number() { if let v = Double(token) { n.append(CGFloat(v)) }; token = "" }
        func close() {
            number()
            if kind == "M", n.count >= 2 { path.move(to: CGPoint(x: n[0], y: n[1])) }
            if kind == "L" { for i in stride(from: 0, to: n.count - 1, by: 2) { path.addLine(to: CGPoint(x: n[i], y: n[i + 1])) } }
            if kind == "C" {
                for i in stride(from: 0, to: n.count - 5, by: 6) {
                    path.addCurve(to: CGPoint(x: n[i + 4], y: n[i + 5]), control1: CGPoint(x: n[i], y: n[i + 1]), control2: CGPoint(x: n[i + 2], y: n[i + 3]))
                }
            }
            n = []
        }
        for c in text {
            if "MCLZ".contains(c) { close(); kind = c; if c == "Z" { path.closeSubpath() } }
            else if c == "," || c.isWhitespace { number() }
            else { if c == "-" { number() }; token.append(c) }
        }
        close()
        return path
    }
    private static func spline(_ p: [Double]) -> [Dot] {
        let n = p.count / 3
        var out: [Dot] = []
        for i in 0..<(n - 1) {
            for k in 0..<14 {
                let u = Double(k) / 14
                func value(_ j: Int) -> Double {
                    func at(_ q: Int) -> Double { p[min(n - 1, max(0, q)) * 3 + j] }
                    let a = at(i - 1), b = at(i), c = at(i + 1), d = at(i + 2)
                    let one: Double = (c - a) * u
                    let square: Double = 2 * a - 5 * b + 4 * c - d
                    let cube: Double = 3 * b - a - 3 * c + d
                    let two: Double = square * u * u, three: Double = cube * u * u * u
                    return 0.5 * (2 * b + one + two + three)
                }
                out.append(Dot(x: value(0), y: value(1), w: value(2)))
            }
        }
        out.append(Dot(x: p[p.count - 3], y: p[p.count - 2], w: p[p.count - 1]))
        return out
    }
    /// a stroke of the reed pen: its width changes along the line
    private static func pen(_ c: [Dot], _ upTo: Double) -> CGPath {
        let path = CGMutablePath(), last = Int((upTo * Double(c.count - 1)).rounded(.up))
        guard last > 0 else { return path }
        func edge(_ i: Int, _ side: Double) -> CGPoint {
            let p = c[max(i - 1, 0)], q = c[min(i + 1, c.count - 1)]
            let dx: Double = q.x - p.x, dy: Double = q.y - p.y, m: Double = max(hypot(dx, dy), 0.0001), half: Double = c[i].w / 2 * side
            let x: Double = c[i].x - dy / m * half, y: Double = c[i].y + dx / m * half
            return CGPoint(x: x, y: y)
        }
        var line: [CGPoint] = []
        for i in 0...last { line.append(edge(i, 1)) }
        for i in (0...last).reversed() { line.append(edge(i, -1)) }
        path.addLines(between: line)
        path.closeSubpath()
        return path
    }

    private func turn(_ k: inout GraphicsContext, _ angle: Double, _ x: Double, _ y: Double) {
        k.translateBy(x: x, y: y); k.rotate(by: .radians(angle)); k.translateBy(x: -x, y: -y)
    }
    private func glass(_ base: GraphicsContext, _ t: Double, spin: Double, circle: Double, shine: Double, hot: Double) {
        for (i, halo) in halos.enumerated() {
            let late: Double = Double(i % 2) * 0.25 + (i > 1 ? 0.2 : 0)
            let e: Double = io3(min(1, max(0, circle * 1.5 - late)))
            if e <= 0 { continue }
            var k = base
            let sway: Double = sin(t * 0.9 + Double(i)) * 0.02
            turn(&k, (1 - e) * -2.2 + sway, 601, 396)
            k.fill(Path(Self.pen(halo, e)), with: .color(Color(rgb: 0xF8D48A).opacity(0.62)))
        }
        for (i, r) in rays.enumerated() {
            let p = min(1, max(0, shine * 1.9 - Double(i) * 0.15))
            if p <= 0 { continue }
            let e = max(0, overshoot(p)), a = atan2(r[3] - r[1], r[2] - r[0])
            let beat: Double = 1 + 0.07 * sin(t * 3 + Double(i) * 2)
            let long: Double = hypot(r[2] - r[0], r[3] - r[1]) * e * beat, back: Double = 60 * (1 - e)
            let x: Double = r[0] - cos(a) * back, y: Double = r[1] - sin(a) * back
            var ray = Path()
            ray.move(to: CGPoint(x: x + cos(a) * long, y: y + sin(a) * long))
            ray.addArc(center: CGPoint(x: x, y: y), radius: 9.5 * e, startAngle: .radians(a + 1.45), endAngle: .radians(a - 1.45 + 2 * .pi), clockwise: false)
            ray.closeSubpath()
            base.fill(ray, with: .color(Color(rgb: 0xFFC24A)))
        }
        var k = base
        turn(&k, spin, 602, 403)
        let gold = Gradient(stops: [.init(color: mixed(0xC9A63C, 0xFFEFAE, hot), location: 0), .init(color: mixed(0xE2C75E, 0xFFEFAE, hot), location: 0.3),
                                    .init(color: mixed(0xE6CE68, 0xFFEFAE, hot), location: 0.7), .init(color: mixed(0xCFAB3E, 0xFFEFAE, hot), location: 1)])
        k.fill(Path(sand), with: .linearGradient(gold, startPoint: CGPoint(x: 600, y: 120), endPoint: CGPoint(x: 620, y: 742)))
        var inside = k
        inside.clip(to: Path(sand))
        for i in 0..<60 {
            let n = Double(i), speed: Double = 0.16 + Double(i * 7 % 10) * 0.012
            let far: Double = t * speed + n * 0.6180339, u: Double = far.truncatingRemainder(dividingBy: 1)
            let q = flow[Int(u * Double(flow.count - 1))], r: Double = i % 5 == 0 ? 3.4 : 2.2
            let x: Double = q.x + sin(n * 12.9) * q.w * 0.8, y: Double = q.y + cos(n * 7.7) * 5
            let tone = Color(rgb: i % 4 == 0 ? 0xB98A22 : 0xFFF3C4), seen: Double = 0.75 * sin(u * Double.pi)
            inside.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)), with: .color(tone.opacity(seen)))
        }
        let ivory = GraphicsContext.Shading.color(mixed(0xF8E9C2, 0xFFFBEA, hot))
        for line in [left, right] + caps { k.fill(Path(line), with: ivory) }
    }
    private func book(_ base: GraphicsContext, _ b: Double) {
        if b <= 0.001 { return }
        let e = spring(b)
        for i in 0...1 {
            var k = base
            k.opacity *= min(1, b * 6)
            k.translateBy(x: 631, y: 915)
            let lean: Double = (1 - min(1, e)) * (i == 1 ? -0.5 : 0.5)
            k.rotate(by: .radians(lean))
            k.scaleBy(x: max(0.001, cos((1 - e) * 1.5)), y: 1)
            k.translateBy(x: -631, y: -915)
            k.clip(to: Path(CGRect(x: i == 1 ? 631 : 61, y: 780, width: 570, height: 260)))
            let paper = Gradient(colors: [Color(rgb: 0xFFEDBB), Color(rgb: 0xF6CF7C)])
            k.fill(Path(pages[i]), with: .linearGradient(paper, startPoint: CGPoint(x: 0, y: 806), endPoint: CGPoint(x: 0, y: 946)))
            k.fill(Path(cover[i]), with: .color(Color(rgb: 0x7CC9C9)))
            k.fill(Path(spine), with: .color(Color(rgb: 0xDDF2F0)))
        }
    }

    func draw(_ context: GraphicsContext, _ size: CGSize, at t: Double) {
        guard size.width > 0, size.height > 0 else { return }
        let eye = OpeningEye(width: size.width, height: size.height, at: t)
        var whole = context
        whole.translateBy(x: eye.px(0), y: eye.py(0))
        whole.scaleBy(x: eye.scale, y: eye.scale)
        let seen = slow(t, 1.42, 1.95)
        if seen > 0 {
            var k = whole
            k.opacity = seen
            let rest: Double = t < 2.95 ? 0 : exp(-(t - 2.95) * 2.89)
            let sway: Double = sin((t - 2.95) * 8) * 0.08 * rest, spin: Double = 2 * Double.pi * slow(t, 1.75, 2.95) + sway
            glass(k, t, spin: spin, circle: span(t, 1.9, 3), shine: span(t, 2.3, 3.3), hot: 1 - soft(t, 1.8, 2.25))
            k.opacity = 1
            book(k, span(t, 2.2, 3.35))
        }
        let written = soft(t, 2.95, 4.05)
        guard written > 0 else { return }
        let hot: Double = 1 - soft(t, 3.45, 4.2), top: Double = 1272 - nameTall / 2, start: Double = 652 - nameWide / 2
        let ink = Gradient(stops: [.init(color: mixed(0xFFF9E6, 0xFFFBEA, hot), location: 0), .init(color: mixed(0xF7E2A9, 0xFFF3D0, hot), location: 0.55), .init(color: mixed(0xE3B95A, 0xFFE9B4, hot), location: 1)])
        let shade = GraphicsContext.Shading.linearGradient(ink, startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: top + nameTall)), letters = Path(name)
        if written >= 1 { whole.fill(letters, with: shade); return }
        // it is written from the right, as a reader reads it
        let e: Double = 1 - written * 1.12, near: Double = start + nameWide * e, far: Double = near + nameWide * 0.14
        let edge = Gradient(colors: [Color.black.opacity(0), Color.black]), from = CGPoint(x: near, y: 0), to = CGPoint(x: far, y: 0)
        whole.drawLayer { layer in
            layer.clipToLayer { mask in
                mask.fill(Path(CGRect(x: start - 20, y: top - 20, width: nameWide + 40, height: nameTall + 40)), with: .linearGradient(edge, startPoint: from, endPoint: to))
            }
            layer.fill(letters, with: shade)
        }
    }

    static let wide: CGFloat = 1103, tall: CGFloat = 1474
    /// The whole logo at rest inside a frame, as the opening leaves it. Only the sand goes on.
    func still(_ context: GraphicsContext, _ size: CGSize, at t: Double) {
        let s: CGFloat = min(size.width / Self.wide, size.height / Self.tall)
        guard s > 0 else { return }
        var whole = context
        whole.translateBy(x: size.width / 2 - 631.5 * s, y: size.height / 2 - 781 * s)
        whole.scaleBy(x: s, y: s)
        glass(whole, 5 + t, spin: 0, circle: 1, shine: 1, hot: 0)
        book(whole, 1)
        let top: Double = 1272 - nameTall / 2
        let ink = Gradient(stops: [.init(color: Color(rgb: 0xFFF9E6), location: 0), .init(color: Color(rgb: 0xF7E2A9), location: 0.55), .init(color: Color(rgb: 0xE3B95A), location: 1)])
        whole.fill(Path(name), with: .linearGradient(ink, startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: top + nameTall)))
    }

    /// where the ink is, on a small grid; rows go down
    struct Grid { var w: Int, h: Int, a: [Float] }
    func grid(_ box: CGRect, step: Double, name onlyName: Bool) -> Grid {
        let w = Int((box.width / step).rounded(.up)), h = Int((box.height / step).rounded(.up))
        var bytes = [UInt8](repeating: 0, count: w * h)
        bytes.withUnsafeMutableBytes { raw in
            guard let c = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return }
            c.translateBy(x: 0, y: CGFloat(h)); c.scaleBy(x: 1 / step, y: -1 / step); c.translateBy(x: -box.minX, y: -box.minY)
            c.setFillColor(gray: 1, alpha: 1)
            for line in onlyName ? [name] : [sand, left, right] + caps { c.addPath(line); c.fillPath() }
        }
        return Grid(w: w, h: h, a: bytes.map { Float($0) / 255 })
    }
}

extension OpeningMark.Grid {
    func blurred(_ sigma: Float) -> [Float] {
        let r = Int((sigma * 2.6).rounded(.up)), g = (0...r).map { exp(-Float($0 * $0) / (2 * sigma * sigma)) }
        let sum = g.reduce(0, +) * 2 - g[0]
        var from = a
        for down in [false, true] {
            var to = [Float](repeating: 0, count: from.count)
            for y in 0..<h {
                for x in 0..<w {
                    var v: Float = 0
                    for o in -r...r {
                        let p = down ? x : x + o, q = down ? y + o : y
                        if p >= 0, q >= 0, p < w, q < h { v += from[q * w + p] * g[abs(o)] }
                    }
                    to[y * w + x] = v / sum
                }
            }
            from = to
        }
        return from
    }
}

/// The official logo as the opening leaves it: its own hourglass drawn with the reed pen, its book and its name. Only the sand goes on.
struct OfficialMark: View {
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var began = Date()
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still)) { line in
            Canvas { context, size in OpeningMark.shared.still(context, size, at: max(0, line.date.timeIntervalSince(began))) }
        }
        .aspectRatio(OpeningMark.wide / OpeningMark.tall, contentMode: .fit)
        .environment(\.layoutDirection, .leftToRight).accessibilityHidden(true)
    }
}

/// The moment the first picture reached the screen: both drawings count from it.
final class OpeningClock {
    static let pace = 1.4
    var began = 0.0
    var now: Double { began > 0 ? (CACurrentMediaTime() - began) * Self.pace : 0 }
}

/// The drawing itself, whole at every cold start. A device without a graphics card for it still sees the mark forming, without the sand.
struct OpeningFilm: View {
    static let length = 3.517
    /// The colour of the first moment and of the launch screen, so nothing jumps between them.
    static let dawn = Color(rgb: 0x04171D)
    var finish: () -> Void
    @State private var clock = OpeningClock()
    @State private var plain = MTLCreateSystemDefaultDevice() == nil

    var body: some View {
        ZStack {
            Self.dawn
            if plain { OpeningNight() } else { SandView(clock: clock) { plain = true } }
            TimelineView(.animation) { line in
                let t = line.date.timeIntervalSince1970 > 0 ? clock.now : 0
                Canvas(rendersAsynchronously: false) { context, size in OpeningMark.shared.draw(context, size, at: t) }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("وقتي ثمين")
        .task {
            let asked = CACurrentMediaTime()
            while !Task.isCancelled {
                let now = CACurrentMediaTime()
                if clock.began == 0 {
                    if plain { clock.began = now } else if now - asked > 1.7 { plain = true; clock.began = now - 0.9 }
                } else if now - clock.began > Self.length { finish(); return }
                try? await Task.sleep(for: .milliseconds(30))
            }
        }
    }
}

private struct OpeningNight: View {
    var body: some View {
        if let file = Assets.url("opening_night", "webp", folder: "Brand"), let picture = UIImage(contentsOfFile: file.path) {
            GeometryReader { geo in
                Image(uiImage: picture).resizable().scaledToFill().frame(width: geo.size.width, height: geo.size.height).clipped()
            }
        }
    }
}

/// The sand and the light behind the mark, on the graphics card.
private struct SandView: UIViewRepresentable {
    var clock: OpeningClock
    var failed: () -> Void

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: MTLCreateSystemDefaultDevice())
        view.colorPixelFormat = .bgra8Unorm
        view.clearColor = MTLClearColor(red: 4 / 255, green: 23 / 255, blue: 29 / 255, alpha: 1)
        view.preferredFramesPerSecond = 60
        view.isUserInteractionEnabled = false
        view.contentScaleFactor = min(2, UIScreen.main.scale)
        view.backgroundColor = UIColor(rgb: 0x04171D)
        guard let device = view.device else { DispatchQueue.main.async(execute: failed); return view }
        let keep = context.coordinator, clock = clock, failed = failed
        DispatchQueue.global(qos: .userInteractive).async {
            let made = SandEngine(device: device, clock: clock)
            DispatchQueue.main.async {
                guard let made else { failed(); return }
                keep.engine = made
                view.delegate = made
            }
        }
        return view
    }
    func updateUIView(_ view: MTKView, context: Context) {}
    static func dismantleUIView(_ view: MTKView, coordinator: Coordinator) { view.isPaused = true; view.delegate = nil; coordinator.engine = nil }
    func makeCoordinator() -> Coordinator { Coordinator() }
    final class Coordinator { var engine: SandEngine? }
}

final class SandEngine: NSObject, MTKViewDelegate, @unchecked Sendable {
    private struct Quad { var box, tint: SIMD4<Float> }
    private struct Sand { var from: simd_float4x4; var to, move, look, eye, screen: SIMD4<Float> }
    private let clock: OpeningClock
    private let queue: MTLCommandQueue
    private let sand, quad, mask: MTLRenderPipelineState
    private let grains: MTLBuffer
    private let night, glassLight, nameLight: MTLTexture
    private let total: Int
    private var count: Int
    private var before = 0.0, late = 0.0
    private static let glassBox = CGRect(x: 602 - 760, y: 403 - 760, width: 1520, height: 1520), nameBox = CGRect(x: 652 - 820, y: 1272 - 600, width: 1640, height: 1200)

    init?(device: MTLDevice, clock: OpeningClock) {
        self.clock = clock
        total = ProcessInfo.processInfo.physicalMemory < 2_500_000_000 ? 40000 : 70000
        count = total
        guard let queue = device.makeCommandQueue(), let library = try? device.makeLibrary(source: Self.source, options: nil),
              let picture = Assets.url("opening_night", "webp", folder: "Brand").flatMap({ UIImage(contentsOfFile: $0.path) })?.cgImage,
              let night = try? MTKTextureLoader(device: device).newTexture(cgImage: picture, options: [.SRGB: false]) else { return nil }
        self.queue = queue
        self.night = night
        func pipeline(_ v: String, _ f: String, over: Bool) -> MTLRenderPipelineState? {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = library.makeFunction(name: v); d.fragmentFunction = library.makeFunction(name: f)
            guard let c = d.colorAttachments[0] else { return nil }
            c.pixelFormat = .bgra8Unorm
            c.isBlendingEnabled = over
            c.sourceRGBBlendFactor = .one; c.sourceAlphaBlendFactor = .one
            c.destinationRGBBlendFactor = .oneMinusSourceAlpha; c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            return try? device.makeRenderPipelineState(descriptor: d)
        }
        func light(_ box: CGRect, name: Bool) -> MTLTexture? {
            let g = OpeningMark.shared.grid(box, step: box.width / 96, name: name), near = g.blurred(1.5), far = g.blurred(7)
            var bytes = [UInt8](repeating: 0, count: near.count)
            for i in near.indices { let v: Float = 0.9 * near[i] + 1.15 * far[i]; bytes[i] = UInt8(min(255, 255 * v)) }
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: g.w, height: g.h, mipmapped: false)
            let made = device.makeTexture(descriptor: d)
            made?.replace(region: MTLRegionMake2D(0, 0, g.w, g.h), mipmapLevel: 0, withBytes: bytes, bytesPerRow: g.w)
            return made
        }
        let places = Self.places(total)
        guard let sand = pipeline("sand_at", "sand_ink", over: true), let quad = pipeline("quad_at", "quad_ink", over: false), let mask = pipeline("quad_at", "mask_ink", over: true),
              let grains = device.makeBuffer(bytes: places, length: places.count * 4), let a = light(Self.glassBox, name: false), let b = light(Self.nameBox, name: true) else { return nil }
        self.sand = sand; self.quad = quad; self.mask = mask; self.grains = grains; glassLight = a; nameLight = b
        super.init()
    }

    /// every grain has three places: in the ring of dust, in the hourglass and in the name
    private static func places(_ total: Int) -> [Float] {
        var state: UInt64 = 77
        func roll() -> Double { state = state &* 6364136223846793005 &+ 1442695040888963407; return Double(state >> 33) / Double(1 << 31) }
        let x0 = 652 - nameWide / 2, y0 = 1272 - nameTall / 2
        let glass = OpeningMark.shared.grid(CGRect(x: 192, y: -7, width: 820, height: 820), step: 4, name: false)
        let word = OpeningMark.shared.grid(CGRect(x: x0, y: y0, width: nameWide, height: nameTall), step: 3, name: true)
        let inGlass = glass.a.indices.filter { glass.a[$0] > 0.43 }, inWord = word.a.indices.filter { word.a[$0] > 0.43 }
        var out: [Float] = []
        guard !inGlass.isEmpty, !inWord.isEmpty else { return [Float](repeating: 0, count: total * 13) }
        out.reserveCapacity(total * 13)
        func put(_ x: Double, _ y: Double, _ z: Double) { out.append(Float(x)); out.append(Float(y)); out.append(Float(z)) }
        for _ in 0..<total {
            let a: Double = roll() * 2 * Double.pi, far: Double = 0.95 + pow(roll(), 2) * 0.7
            put(cos(a) * far, (roll() - 0.5) * 0.16, sin(a) * far)
            let p = inGlass[Int(roll() * Double(inGlass.count))]
            let px: Double = 192 + (Double(p % glass.w) + roll()) * 4, py: Double = -7 + (Double(p / glass.w) + roll()) * 4
            put((px - 602) * unit, (403 - py) * unit, (roll() - 0.5) * 0.04)
            let q = inWord[Int(roll() * Double(inWord.count))]
            let qx: Double = x0 + (Double(q % word.w) + roll()) * 3, qy: Double = y0 + (Double(q / word.w) + roll()) * 3
            put((qx - 652) * unit, (1272 - qy) * unit, (roll() - 0.5) * 0.03)
            for _ in 0..<4 { out.append(Float(roll())) }
        }
        return out
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
    func draw(in view: MTKView) {
        let size = view.drawableSize
        guard size.width > 1, let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
              let buffer = queue.makeCommandBuffer(), let ink = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        let now = CACurrentMediaTime()
        if clock.began == 0 { clock.began = now }
        let t = clock.now
        // a device that falls behind is given fewer, larger grains; the drawing stays the same
        if before > 0 {
            late = late * 0.8 + (now - before) * 200
            if late > 25, count > 9000, t > 0.25 { count = Int(Double(count) * 0.72); late = 16 }
        }
        before = now
        frame(ink, Double(size.width), Double(size.height), t)
        ink.endEncoding()
        buffer.present(drawable)
        buffer.commit()
    }
    private func frame(_ ink: MTLRenderCommandEncoder, _ w: Double, _ h: Double, _ t: Double) {
        let eye = OpeningEye(width: w, height: h, at: t), early = 1 - pow(1 - span(t, 0, 1.6), 2)
        let dawn: Double = pow(blend(0.28, 0.82, early) / 0.82, 1.35), nw = Double(night.width), nh = Double(night.height), s: Double = max(w / nw, h / nh)
        func lay(_ state: MTLRenderPipelineState, _ picture: MTLTexture, _ l: Double, _ top: Double, _ r: Double, _ b: Double, _ tint: SIMD4<Float>) {
            let x0: Double = l / w * 2 - 1, y0: Double = 1 - top / h * 2, x1: Double = r / w * 2 - 1, y1: Double = 1 - b / h * 2
            var q = Quad(box: Self.four(x0, y0, x1, y1), tint: tint)
            ink.setRenderPipelineState(state)
            ink.setVertexBytes(&q, length: MemoryLayout<Quad>.stride, index: 0)
            ink.setFragmentBytes(&q, length: MemoryLayout<Quad>.stride, index: 0)
            ink.setFragmentTexture(picture, index: 0)
            ink.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        }
        func shine(_ picture: MTLTexture, _ box: CGRect, _ a: Double) {
            if a > 0.01 { lay(mask, picture, eye.px(box.minX), eye.py(box.minY), eye.px(box.maxX), eye.py(box.maxY), Self.four(a, a * 0.82, a * 0.52, 1)) }
        }
        let x = (w - nw * s) / 2, y = (h - nh * s) * 0.42
        lay(quad, night, x, y, x + nw * s, y + nh * s, Self.four(dawn, dawn, dawn, 0))
        shine(glassLight, Self.glassBox, soft(t, 0.95, 1.6) * (1 - soft(t, 1.8, 2.15)))
        shine(nameLight, Self.nameBox, 0.95 * soft(t, 2.75, 3.3) * (1 - soft(t, 3.35, 4.05)))
        func blow(_ from: simd_float4x4, to: SIMD4<Float>, move: SIMD4<Float>, alpha: Double, heat: Double) {
            if alpha <= 0.002 { return }
            let part: Double = Double(count) / 102400, root: Double = part.squareRoot()
            let size: Double = 0.6 * min(2, 1 / root), warm: Double = heat * min(1, root * 1.05)
            var u = Sand(from: from, to: to, move: move, look: Self.four(alpha, size, warm, 0.008),
                         eye: Self.four(eye.x, eye.y, eye.far, eye.lens), screen: Self.four(w, h, eye.cx, eye.cy))
            ink.setRenderPipelineState(sand)
            ink.setVertexBuffer(grains, offset: 0, index: 0)
            ink.setVertexBytes(&u, length: MemoryLayout<Sand>.stride, index: 1)
            ink.drawPrimitives(type: .point, vertexStart: 0, vertexCount: count)
        }
        if t < 2.05 {
            let alpha: Double = slow(t, 0.02, 0.4) * (1 - slow(t, 1.6, 2.05))
            blow(Self.turned(glassX, glassY, 0, 2.3, 0.4, t * 1.6), to: Self.four(glassX, glassY, 0, 0), move: Self.four(span(t, 0.05, 1.62), t, 0.85, 0.25), alpha: alpha, heat: 0.527)
        } else if t < 4.1 {
            let alpha: Double = slow(t, 2.05, 2.4) * (1 - slow(t, 3.2, 4))
            blow(Self.turned(glassX, glassY, 0.2, 1.2, 0.3, t * 2.2), to: Self.four(nameX, nameY, 0.05, 1), move: Self.four(span(t, 2.05, 3.35), t, 0.5, 0.4), alpha: alpha, heat: 0.558)
        }
    }
    private static func turned(_ x: Double, _ y: Double, _ z: Double, _ s: Double, _ rx: Double, _ ry: Double) -> simd_float4x4 {
        let a = cos(rx), b = sin(rx), c = cos(ry), d = sin(ry), e = cos(0.1), f = sin(0.1)
        let be: Double = b * e, bf: Double = b * f, ae: Double = a * e, af: Double = a * f
        let x1: Double = c * e * s, y1: Double = (af + be * d) * s, z1: Double = (bf - ae * d) * s
        let x2: Double = -c * f * s, y2: Double = (ae - bf * d) * s, z2: Double = (be + af * d) * s
        let x3: Double = d * s, y3: Double = -b * c * s, z3: Double = a * c * s
        return simd_float4x4(four(x1, y1, z1, 0), four(x2, y2, z2, 0), four(x3, y3, z3, 0), four(x, y, z, 1))
    }
    private static func four(_ a: Double, _ b: Double, _ c: Double, _ d: Double) -> SIMD4<Float> { SIMD4<Float>(Float(a), Float(b), Float(c), Float(d)) }

    /// the same arithmetic as android/app/src/main/assets/opening
    static let source = """
    #include <metal_stdlib>
    using namespace metal;
    struct Grain { packed_float3 from, glass, name; packed_float4 seed; };
    struct Sand { float4x4 from; float4 to, move, look, eye, screen; };
    struct Mote { float4 at [[position]]; float size [[point_size]]; float4 color; };
    vertex Mote sand_at(uint i [[vertex_id]], const device Grain *all [[buffer(0)]], constant Sand &u [[buffer(1)]]) {
        Grain g = all[i];
        float4 seed = float4(g.seed);
        float p = u.move.x, t = u.move.y, swirl = u.move.z;
        float3 a = (u.from * float4(float3(g.from), 1.0)).xyz, b = (u.to.w > 0.5 ? float3(g.name) : float3(g.glass)) + u.to.xyz;
        float late = mix(seed.x, clamp(0.5 - a.x * 0.11, 0.0, 1.0), u.move.w);
        float q = clamp(p * 1.65 - late * 0.65, 0.0, 1.0);
        float e = q * q * q * (q * (q * 6.0 - 15.0) + 10.0), k = sin(3.14159 * q);
        float3 v = mix(a, b, e);
        float3 w = float3(sin(v.y * 1.7 + t * 1.3 + seed.y * 6.28) + sin(v.z * 2.3 + seed.z * 5.0),
                          cos(v.x * 1.5 - t * 1.1 + seed.z * 6.28) + 0.6 * sin(t + seed.x * 9.0),
                          sin(v.x * 1.9 + v.y + t + seed.w * 6.28));
        v += w * k * swirl * (0.25 + seed.w * 0.75);
        float an = k * swirl * 2.2 * (0.4 + seed.y), c = cos(an), s = sin(an);
        v = float3(v.x * c - v.z * s, v.y, v.x * s + v.z * c);
        v += float3(sin(t * 2.1 + seed.x * 40.0), cos(t * 1.7 + seed.y * 40.0), sin(t * 1.9 + seed.z * 40.0)) * u.look.w;
        float depth = max(0.4, u.eye.z - v.z), px = u.eye.w / depth;
        float x = u.screen.z + (v.x - u.eye.x) * px, y = u.screen.w - (v.y - u.eye.y) * px;
        Mote m;
        m.at = float4(x / u.screen.x * 2.0 - 1.0, 1.0 - y / u.screen.y * 2.0, 0.0, 1.0);
        float twinkle = 0.55 + 0.45 * sin(t * (3.0 + seed.w * 7.0) + seed.x * 60.0), big = seed.w > 0.985 ? 2.6 : 1.0;
        m.size = clamp(u.look.y * big * (0.65 + seed.z * 0.9) * px * 0.0125, 1.0, 40.0);
        float light = (0.45 + 0.75 * twinkle) * (1.0 + k * 0.6) * u.look.z;
        float3 gold = mix(float3(0.93, 0.62, 0.32), float3(1.0, 0.87, 0.64), min(1.0, seed.y * 0.7 + light * 0.3));
        m.color = float4(mix(gold, float3(1.0, 0.87, 0.62), e * e * 0.75), min(1.0, light + e * 0.35) * u.look.x);
        return m;
    }
    fragment float4 sand_ink(Mote m [[stage_in]], float2 at [[point_coord]]) {
        float a = m.color.a * (1.0 - smoothstep(0.15, 1.0, length(at - 0.5) * 2.0));
        return float4(m.color.rgb * a, a * 0.8);
    }
    struct Quad { float4 box, tint; };
    struct Spot { float4 at [[position]]; float2 on; };
    vertex Spot quad_at(uint i [[vertex_id]], constant Quad &q [[buffer(0)]]) {
        Spot s; s.on = float2(i & 1, i >> 1);
        s.at = float4(mix(q.box.x, q.box.z, s.on.x), mix(q.box.y, q.box.w, s.on.y), 0.0, 1.0);
        return s;
    }
    constexpr sampler smooth(filter::linear, address::clamp_to_edge);
    fragment float4 quad_ink(Spot s [[stage_in]], constant Quad &q [[buffer(0)]], texture2d<float> picture [[texture(0)]]) {
        return float4(picture.sample(smooth, s.on).rgb * q.tint.rgb, 1.0);
    }
    fragment float4 mask_ink(Spot s [[stage_in]], constant Quad &q [[buffer(0)]], texture2d<float> picture [[texture(0)]]) {
        float a = picture.sample(smooth, s.on).r;
        return float4(a * q.tint.rgb, a * q.tint.r * 0.75);
    }
    """
}
