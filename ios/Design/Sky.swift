import SwiftUI

private func star(_ center: CGPoint, _ radius: CGFloat) -> Path {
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

struct NightSky: View {
    var horizon: CGFloat = 0.72
    var glowX: CGFloat = 0.5
    var glowY: CGFloat = 0.38

    var body: some View {
        Canvas { ctx, size in
            guard size.width > 0, size.height > 0 else { return }
            let rect = Path(CGRect(origin: .zero, size: size))
            let sky = Gradient(colors: [Color(rgb: 0x060F24), Color(rgb: 0x103753), Color(rgb: 0x086069), Color(rgb: 0x081C30)])
            ctx.fill(rect, with: .linearGradient(sky, startPoint: .zero,
                                                 endPoint: CGPoint(x: 0, y: size.height * 0.94)))
            let center = CGPoint(x: size.width * glowX, y: size.height * glowY)
            let radius = min(size.width * 0.72, size.height * 0.58)
            let halo = Gradient(colors: [Color(rgb: 0x30898B), Color(rgb: 0x179B9E).opacity(0.31), .clear])
            ctx.fill(rect, with: .radialGradient(halo, center: center, startRadius: 0, endRadius: radius))
            var seed: UInt64 = 473
            func random() -> CGFloat {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return CGFloat(seed >> 40) / 16_777_216
            }
            for i in 0..<128 {
                let point = CGPoint(x: random() * size.width, y: random() * size.height * 0.79)
                let r = 0.35 + CGFloat(i % 3) * 0.22
                if i.isMultiple(of: 19) {
                    ctx.fill(star(point, 2.7), with: .color(Ink.honey.opacity(0.87)))
                } else {
                    let dot = CGRect(x: point.x - r, y: point.y - r, width: r * 2, height: r * 2)
                    ctx.fill(Path(ellipseIn: dot), with: .color(.white.opacity(0.19 + Double(i % 5) * 0.10)))
                }
            }
            for layer in 0..<5 {
                let k = CGFloat(layer)
                let base = horizon + 0.056 * k
                var path = Path()
                path.move(to: CGPoint(x: 0, y: size.height))
                for i in 0...180 {
                    let u = CGFloat(i) / 180
                    let major = 0.046 * sin(u * 6 + k * 3) - 0.16 * abs(u - 0.5)
                    let fine = 0.008 * sin(u * 19 + k * 4) + 0.003 * sin(u * 46 + k)
                    let y = size.height * (base + major + fine + 0.002 * random())
                    path.addLine(to: CGPoint(x: size.width * u, y: y))
                }
                path.addLine(to: CGPoint(x: size.width, y: size.height))
                path.closeSubpath()
                ctx.fill(path, with: .color(Ink.deep.opacity(0.30 + 0.14 * Double(layer))))
                ctx.stroke(path, with: .color(Color(rgb: 0x91CFBA).opacity(0.16 - 0.04 * Double(layer))), lineWidth: 0.5)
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
            ctx.stroke(circle(center, radius * 0.896), with: .color(gold.opacity(0.24)), lineWidth: hair)
            var ticks = Path()
            for i in 0..<120 {
                let u = CGFloat(i) / 120 + rotation
                let length: CGFloat = i.isMultiple(of: 10) ? 0.905 : i.isMultiple(of: 2) ? 0.952 : 0.971
                ticks.move(to: point(u, length))
                ticks.addLine(to: point(u, 0.985))
            }
            ctx.stroke(ticks, with: .color(gold.opacity(0.76)), lineWidth: hair)
            for ring in 0...1 {
                var lace = Path()
                for i in 0...360 {
                    let u = CGFloat(i) / 360
                    let r = 0.82 + 0.055 * cos(u * 24 * .pi)
                    let p = point(u + rotation + CGFloat(ring) / 24, r)
                    if i == 0 { lace.move(to: p) } else { lace.addLine(to: p) }
                }
                lace.closeSubpath()
                ctx.stroke(lace, with: .color(gold.opacity(0.2)), lineWidth: hair)
            }
            for i in 0..<12 {
                let p = point(CGFloat(i) / 12 + rotation, 1.055)
                let r = (i.isMultiple(of: 3) ? CGFloat(5) : CGFloat(2.3)) * min(1, radius / 95)
                ctx.fill(circle(p, r * 1.28), with: .color(Ink.deep))
                ctx.fill(star(p, r), with: .color(gold))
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
            ctx.fill(star(p, r * 0.44), with: .color(.white))
        }
        .environment(\.layoutDirection, .leftToRight)
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct GlassDial: View {
    var kind: Int
    var progress: Double
    var sand: Double
    var flowing: Bool
    var angle: Double? = nil
    var lean: Double = 0
    var reveal: Double = 1
    var start: Date? = nil
    var compact = false
    var body: some View {
        GeometryReader { box in
            let d = min(box.size.width, box.size.height)
            ZStack {
                CompassRose(progress: progress, reveal: reveal, compact: compact)
                Ellipse().fill(Ink.deep.opacity(0.5))
                    .frame(width: d * 0.43, height: d * 0.078)
                    .blur(radius: d * 0.024).offset(y: d * 0.346)
                Hourglass(kind: kind, fraction: sand, running: flowing, angle: angle, lean: lean, start: start)
                    .frame(width: d * 0.91, height: d * 0.817)
            }
            .frame(width: d, height: d).position(x: box.size.width / 2, y: box.size.height / 2)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}
