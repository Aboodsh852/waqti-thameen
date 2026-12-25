import SwiftUI

func skyStar(_ center: CGPoint, _ radius: CGFloat) -> Path {
    Path { p in
        for i in 0..<16 {
            let a = CGFloat(i) * .pi / 8
            let r = radius * (i.isMultiple(of: 2) ? 1 : 0.51)
            let point = CGPoint(x: center.x + sin(a) * r, y: center.y - cos(a) * r)
            if i == 0 { p.move(to: point) } else { p.addLine(to: point) }
        }
        p.closeSubpath()
    }
}

private struct SkyTones {
    let top, mid, lit, mist, ink, light: Color
    init(_ a: UInt, _ b: UInt, _ c: UInt, _ d: UInt, _ e: UInt, _ f: UInt) {
        top = Color(rgb: a); mid = Color(rgb: b); lit = Color(rgb: c)
        mist = Color(rgb: d); ink = Color(rgb: e); light = Color(rgb: f)
    }
    static let all = [
        SkyTones(0x041124, 0x083951, 0x116C74, 0x59BEAE, 0x041628, 0xFFD584),
        SkyTones(0x111A3B, 0x35527A, 0xB76658, 0xFFA764, 0x121F3A, 0xFFDC94),
        SkyTones(0x180F2C, 0x572849, 0x983D57, 0xF88262, 0x200F28, 0xFFD084),
        SkyTones(0x060F25, 0x123754, 0x195962, 0x49E5AC, 0x07172B, 0x9FFFF3)
    ]
}

/// The sky is separate from the ticking glass. Keep the middle free of stars and moonlight.
struct OpeningSky: View {
    var style: Int

    var body: some View {
        Canvas { ctx, size in
            let w = size.width
            let h = size.height
            guard min(w, h) > 0 else { return }
            let s = SkyTones.all[style.bounded(0...3)]
            let gold = Color(rgb: 0xFFDB94)
            let rect = Path(CGRect(origin: .zero, size: size))
            let sky = Gradient(stops: [
                .init(color: s.top, location: 0), .init(color: s.mid, location: 0.42),
                .init(color: s.lit, location: 0.79), .init(color: s.ink, location: 1)
            ])
            ctx.fill(rect, with: .linearGradient(sky, startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
            let light = Gradient(colors: [s.mist.opacity(0.22), s.mist.opacity(0)])
            ctx.fill(rect, with: .radialGradient(light, center: CGPoint(x: w / 2, y: h * 0.38),
                                                startRadius: 0, endRadius: min(w, h) * 0.76))
            var seed: UInt64 = 613
            func random() -> CGFloat {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return CGFloat(seed >> 40) / 16_777_216
            }
            let hair = min(0.78, min(w, h) * 0.0025)
            var index = 0
            for _ in 0..<68 {
                let p = CGPoint(x: random() * w, y: random() * h * 0.82)
                guard p.y < h * 0.16 || abs(p.x - w * 0.5) > w * 0.35 else { continue }
                if index.isMultiple(of: 13) {
                    ctx.fill(skyStar(p, hair * 2.7), with: .color(gold.opacity(0.68)))
                } else {
                    let r = hair * (0.64 + CGFloat(index % 4) * 0.21)
                    let dot = CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)
                    ctx.fill(Path(ellipseIn: dot), with: .color(.white.opacity(0.19 + Double(index % 5) * 0.07)))
                }
                index += 1
            }
            for layer in 0..<4 {
                let k = CGFloat(layer)
                var ridge = Path()
                ridge.move(to: CGPoint(x: 0, y: h))
                for i in 0...144 {
                    let u = CGFloat(i) / 144
                    let major = 0.035 * sin(7 * u + 2.45 * k) + 0.012 * cos(16 * u - 1.4 * k)
                    let fine = 0.005 * sin(40 * u + k) + 0.002 * sin(81 * u)
                    let y = 0.777 + 0.046 * k - 0.081 * abs(u - 0.5) + major + fine
                    ridge.addLine(to: CGPoint(x: u * w, y: y * h))
                }
                ridge.addLine(to: CGPoint(x: w, y: h))
                ridge.closeSubpath()
                ctx.fill(ridge, with: .color(s.mist))
                ctx.fill(ridge, with: .color(s.ink.opacity(0.57 + 0.122 * Double(layer))))
                if layer < 3 {
                    ctx.stroke(ridge, with: .color(gold.opacity(0.21 - 0.05 * Double(layer))), lineWidth: hair)
                }
            }
            let shade = Gradient(colors: [s.ink.opacity(0), s.ink.opacity(0.4), s.ink])
            ctx.fill(rect, with: .linearGradient(shade, startPoint: CGPoint(x: 0, y: h * 0.54), endPoint: CGPoint(x: 0, y: h)))
        }
        .accessibilityHidden(true)
    }
}

/// Curves follow the two pages and the small rays of the initiative emblem.
struct OpeningBook: View {
    let reveal: Double

    var body: some View {
        Canvas { ctx, size in
            let d = min(size.width, size.height)
            guard d > 0 else { return }
            let line = d * 0.0048
            let gold = Color(rgb: 0xFFDA8C)
            let center = CGPoint(x: d * 0.5, y: d * 0.39)
            let glow = Gradient(colors: [Color(rgb: 0xF4D38C).opacity(0.14), gold.opacity(0)])
            let rect = Path(CGRect(origin: .zero, size: size))
            ctx.fill(rect, with: .radialGradient(glow, center: center, startRadius: 0, endRadius: d * 0.52))
            var leaf = Path()
            var edge = Path()
            var cover = Path()
            var rays = Path()
            var arc = Path()
            for sign in [CGFloat(-1), CGFloat(1)] {
                func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: d * (0.5 + sign * x), y: d * y) }
                leaf.move(to: p(0, 0.941))
                leaf.addCurve(to: p(0.359, 0.786), control1: p(0.074, 0.802), control2: p(0.228, 0.845))
                leaf.addLine(to: p(0.46, 0.852))
                leaf.addCurve(to: p(0, 0.941), control1: p(0.271, 0.846), control2: p(0.10, 0.896))
                leaf.closeSubpath()
                edge.move(to: p(0, 0.956))
                edge.addCurve(to: p(0.473, 0.872), control1: p(0.162, 0.890), control2: p(0.335, 0.866))
                cover.move(to: p(0, 0.985))
                cover.addCurve(to: p(0.492, 0.902), control1: p(0.142, 0.930), control2: p(0.357, 0.888))
                for i in -2...2 {
                    let angle = CGFloat(i) * 0.32
                    let r: CGFloat = i == 0 ? 0.437 : abs(i) == 2 ? 0.411 : 0.395
                    rays.move(to: p(0.356 * cos(angle), 0.39 + 0.356 * sin(angle)))
                    rays.addLine(to: p(r * cos(angle), 0.39 + r * sin(angle)))
                }
                for i in -24...24 {
                    let angle = CGFloat(i) * .pi / 90
                    let point = p(0.316 * cos(angle), 0.39 + 0.316 * sin(angle))
                    if i == -24 { arc.move(to: point) } else { arc.addLine(to: point) }
                }
            }
            ctx.stroke(arc, with: .color(gold.opacity(0.64 * reveal)), lineWidth: line)
            ctx.stroke(rays, with: .color(gold.opacity(0.94 * reveal)), lineWidth: line * 1.46)
            let paper = Gradient(colors: [Color(rgb: 0xFFE9B2), Color(rgb: 0xD9A752)])
            ctx.fill(leaf, with: .linearGradient(paper, startPoint: CGPoint(x: 0, y: d * 0.79),
                                                endPoint: CGPoint(x: 0, y: d * 0.965)))
            ctx.stroke(edge, with: .color(gold.opacity(0.80)), lineWidth: line)
            ctx.stroke(cover, with: .color(Color(rgb: 0x6ECBC1)), lineWidth: line * 2.45)
        }
        .accessibilityHidden(true)
    }
}

struct NightSky: View {
    /// the whole sky carries writing
    static let allWords = CGRect(x: 0, y: 0, width: 1, height: 1)
    static let usualMoon = CGPoint(x: -1, y: -1)
    var horizon: CGFloat = 0.72
    var glowX: CGFloat = 0.5
    var glowY: CGFloat = 0.38
    var style = 0
    /// The part of the sky that carries writing, in fractions. A star beside an Arabic letter reads as one of its dots,
    /// so no golden star falls there and the white ones fade.
    var words = CGRect.zero
    /// Where the moon stands, in fractions; nil leaves it out.
    var moon: CGPoint? = NightSky.usualMoon
    /// The sun of the dawn rises from the horizon; when false it stands where the moon would, clear of the numbers below.
    var lowSun = true

    private func drawLights(_ ctx: inout GraphicsContext, size: CGSize) {
        let g = Gradient(colors: [Color(rgb: 0x5DFEDA), Color(rgb: 0x71E6A6), Color(rgb: 0x37CDB3), Color(rgb: 0xA1A5FF)])
        let end = CGPoint(x: size.width, y: 0)
        for band in 0..<18 {
            var curve = Path()
            let a = CGFloat(band) / 17
            for i in 0...64 {
                let u = CGFloat(i) / 64
                let y = 0.09 + 0.16 * a + 0.11 * sin(u * 4.5 + a * 1.3)
                let point = CGPoint(x: u * size.width, y: (0.08 + y + 0.025 * cos(u * 9 - a * 3)) * size.height)
                if i == 0 { curve.move(to: point) } else { curve.addLine(to: point) }
            }
            ctx.opacity = 0.015 + 0.16 * Double(a * a * a)
            ctx.stroke(curve, with: .linearGradient(g, startPoint: .zero, endPoint: end), lineWidth: max(1.2, size.height * 0.014))
        }
        ctx.opacity = 1
    }

    /// The moon of this sky: its middle and its radius.
    private func moonPlace(_ size: CGSize) -> (at: CGPoint, radius: CGFloat)? {
        guard let moon else { return nil }
        let small = min(size.width, size.height)
        let morning = style == 1
        let placed = moon.x >= 0 && !(morning && lowSun)
        let x: CGFloat = placed ? size.width * moon.x : size.width * (glowX < 0.43 ? 0.475 : 0.135)
        let y: CGFloat = placed ? size.height * moon.y : size.height * (horizon - (morning ? 0.043 : 0.101))
        return (CGPoint(x: x, y: y), small * (morning ? 0.059 : 0.033))
    }

    private func drawMoon(_ ctx: inout GraphicsContext, size: CGSize, tones: SkyTones) {
        guard let orb = moonPlace(size) else { return }
        let p = orb.at, r = orb.radius
        let morning = style == 1
        func disc(_ center: CGPoint, _ radius: CGFloat) -> Path {
            Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
        }
        let aura = Gradient(colors: [tones.light.opacity(0.42), tones.mist.opacity(0.12), .clear])
        ctx.fill(disc(p, r * 6), with: .radialGradient(aura, center: p, startRadius: 0, endRadius: r * 6))
        if morning {
            ctx.fill(disc(p, r), with: .color(tones.light))
        } else {
            // a true crescent: the moon where the second disc does not cover it, with no patch over the sky
            var cut = ctx
            cut.clip(to: disc(CGPoint(x: p.x + r * 0.39, y: p.y - r * 0.32), r * 0.95), options: .inverse)
            cut.fill(disc(p, r), with: .color(tones.light))
        }
        for j in 0..<(morning ? 3 : 1) {
            let ring = 1.32 + CGFloat(j) * 0.28
            ctx.stroke(disc(p, r * ring), with: .color(tones.light.opacity(0.26 - 0.07 * Double(j))), lineWidth: 0.65)
        }
    }

    var body: some View {
        Canvas { ctx, size in
            guard size.width > 0, size.height > 0 else { return }
            let rect = Path(CGRect(origin: .zero, size: size))
            let tones = SkyTones.all[style.bounded(0...3)]
            let sky = Gradient(colors: [tones.top, tones.mid, tones.lit, tones.ink])
            ctx.fill(rect, with: .linearGradient(sky, startPoint: .zero,
                                                 endPoint: CGPoint(x: 0, y: size.height * 0.94)))
            let center = CGPoint(x: size.width * glowX, y: size.height * glowY)
            let radius = min(size.width * 0.72, size.height * 0.58)
            let halo = Gradient(colors: [tones.mist.opacity(0.38), tones.mist.opacity(0.14), .clear])
            ctx.fill(rect, with: .radialGradient(halo, center: center, startRadius: 0, endRadius: radius))
            if style == 3 { drawLights(&ctx, size: size) }
            var seed: UInt64 = 473
            func random() -> CGFloat {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return CGFloat(seed >> 40) / 16_777_216
            }
            let orb = moonPlace(size)
            for i in 0..<128 {
                let place = CGPoint(x: random(), y: random() * 0.79)
                let point = CGPoint(x: place.x * size.width, y: place.y * size.height)
                let r = 0.35 + CGFloat(i % 3) * 0.22
                if let orb, hypot(point.x - orb.at.x, point.y - orb.at.y) < orb.radius * 1.7 { continue } // no star inside the crescent
                if words.contains(place) {
                    let dot = CGRect(x: point.x - 0.45, y: point.y - 0.45, width: 0.9, height: 0.9)
                    ctx.fill(Path(ellipseIn: dot), with: .color(.white.opacity(0.07 + Double(i % 3) * 0.035)))
                } else if i.isMultiple(of: 19) {
                    ctx.fill(skyStar(point, 2.7), with: .color(Ink.honey.opacity(0.87)))
                } else {
                    let dot = CGRect(x: point.x - r, y: point.y - r, width: r * 2, height: r * 2)
                    ctx.fill(Path(ellipseIn: dot), with: .color(.white.opacity(0.19 + Double(i % 5) * 0.10)))
                }
            }
            drawMoon(&ctx, size: size, tones: tones)
            for layer in 0..<5 {
                let k = CGFloat(layer)
                let base = horizon + 0.048 * k
                let shift = CGFloat(style) * 0.98
                var path = Path()
                path.move(to: CGPoint(x: 0, y: size.height))
                for i in 0...180 {
                    let u = CGFloat(i) / 180
                    let major = 0.046 * sin(u * 6 + k * 3 + shift) - 0.16 * abs(u - 0.5)
                    let fine = 0.008 * sin(u * 19 + k * 4) + 0.003 * sin(u * 46 + k)
                    let y = size.height * (base + major + fine + 0.002 * random())
                    path.addLine(to: CGPoint(x: size.width * u, y: y))
                }
                path.addLine(to: CGPoint(x: size.width, y: size.height))
                path.closeSubpath()
                ctx.fill(path, with: .color(tones.mist.opacity(0.42)))
                ctx.fill(path, with: .color(tones.ink.opacity(0.37 + 0.15 * Double(layer))))
                ctx.stroke(path, with: .color(tones.light.opacity(0.27 - 0.06 * Double(layer))), lineWidth: 0.5)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true).allowsHitTesting(false)
    }
}

struct CompassRose: View {
    var progress: Double
    var reveal: Double = 1
    var compact = false
    var daily: Double? = nil
    var flare: Double = 1

    var body: some View {
        Canvas { ctx, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = min(center.x, center.y) * 0.91
            guard radius > 1 else { return }
            let hair: CGFloat = compact ? 0.5 : 0.7
            let gold = Color(rgb: 0xFFD683)
            func point(_ u: CGFloat, _ r: CGFloat) -> CGPoint {
                let a = u * 2 * .pi
                return CGPoint(x: center.x + sin(a) * r * radius, y: center.y - cos(a) * r * radius)
            }
            func circle(_ center: CGPoint, _ r: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
            }
            ctx.opacity = reveal.bounded(0...1)
            let rotation = (CGFloat(reveal) - 1) / 10
            ctx.stroke(circle(center, radius * 1.055), with: .color(gold.opacity(0.29)), lineWidth: hair)
            ctx.stroke(circle(center, radius), with: .color(gold.opacity(0.57)), lineWidth: hair)
            var ticks = Path()
            for i in 0..<60 {
                let u = CGFloat(i) / 60 + rotation
                let length: CGFloat = i.isMultiple(of: 5) ? 0.927 : 0.966
                ticks.move(to: point(u, length))
                ticks.addLine(to: point(u, 0.985))
            }
            ctx.stroke(ticks, with: .color(gold.opacity(0.48)), lineWidth: hair)
            if let daily {
                let mint = Color(rgb: 0x97FFE2)
                let day = daily.bounded(0...1)
                if day > 0 {
                    var edge = Path()
                    edge.addArc(center: center, radius: radius * 1.055, startAngle: .degrees(-90),
                                endAngle: .degrees(-90 + day * 360), clockwise: false)
                    ctx.stroke(edge, with: .color(mint.opacity(0.85)), lineWidth: compact ? 1.0 : 1.65)
                }
                for i in 1...4 {
                    let lit = day * 4 >= Double(i)
                    let p = point(CGFloat(i) / 4, 1.055)
                    let r = min(7, radius * 0.047)
                    let light = Gradient(colors: [mint.opacity(0.37), .clear])
                    if lit {
                        let glow = 2.9 * r
                        ctx.fill(circle(p, glow), with: .radialGradient(light, center: p, startRadius: 0, endRadius: glow))
                        if flare < 1 && i == Int(day * 4) {
                            let pulse = r * CGFloat(1 + 3 * flare)
                            ctx.stroke(circle(p, pulse), with: .color(mint.opacity(1 - flare)), lineWidth: 1.65)
                        }
                    }
                    ctx.fill(circle(p, r * 1.22), with: .color(Ink.deep))
                    ctx.fill(skyStar(p, r), with: .color(lit ? mint : gold.opacity(0.67)))
                    ctx.fill(circle(p, r * 0.30), with: .color(lit ? .white : Ink.deep))
                }
            }
            for i in 0..<12 where daily == nil && i.isMultiple(of: 3) {
                let p = point(CGFloat(i) / 12 + rotation, 1.055)
                let r = (i.isMultiple(of: 3) ? CGFloat(5) : CGFloat(2.3)) * min(1, radius / 95)
                ctx.fill(circle(p, r * 1.28), with: .color(Ink.deep))
                ctx.fill(skyStar(p, r), with: .color(gold))
                if i.isMultiple(of: 3) { ctx.fill(circle(p, r * 0.37), with: .color(Color(rgb: 0x754423))) }
            }
            guard progress > 0 else { return }
            let fraction = progress.bounded(0...1)
            var trail = Path()
            trail.addArc(center: center, radius: radius, startAngle: .degrees(-90),
                         endAngle: .degrees(-90 + 360 * fraction), clockwise: false)
            ctx.stroke(trail, with: .color(gold), style: StrokeStyle(lineWidth: compact ? 1.4 : 2.15, lineCap: .round))
            let p = point(CGFloat(fraction), 1)
            let light = Gradient(colors: [.white, gold.opacity(0.6), gold.opacity(0)])
            let r: CGFloat = compact ? 7 : 16
            ctx.fill(circle(p, r), with: .radialGradient(light, center: p, startRadius: 0, endRadius: r))
            ctx.fill(skyStar(p, r * 0.44), with: .color(.white))
        }
        .environment(\.layoutDirection, .leftToRight)
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct GlassDial: View {
    var kind: Int
    var material: Int = 0
    var progress: Double
    var sand: Double
    var flowing: Bool
    var angle: Double? = nil
    var lean: Double = 0
    var reveal: Double = 1
    var start: Date? = nil
    var compact = false
    var daily: Double? = nil
    var flare: Double = 1
    var motion: SandMotion? = nil
    var body: some View {
        GeometryReader { box in
            let d = min(box.size.width, box.size.height)
            ZStack {
                CompassRose(progress: progress, reveal: reveal, compact: compact, daily: daily, flare: flare)
                Ellipse().fill(Ink.deep.opacity(0.5))
                    .frame(width: d * 0.43, height: d * 0.078)
                    .blur(radius: d * 0.024).offset(y: d * 0.346)
                Hourglass(kind: kind, material: material, fraction: sand, running: flowing, angle: angle, lean: lean, start: start, motion: motion)
                    .frame(width: d * 0.91, height: d * (daily == nil ? 0.817 : 0.772))
            }
            .frame(width: d, height: d).position(x: box.size.width / 2, y: box.size.height / 2)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}
