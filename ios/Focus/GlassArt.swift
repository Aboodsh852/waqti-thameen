import SwiftUI
import ImageIO
#if canImport(CoreImage)
import CoreImage
#endif

struct GlassFinish: Identifiable, Hashable {
    let id: Int
    let name: String
    let threshold: Int
    static let all = [
        GlassFinish(id: 0, name: "ساعة الفيروز", threshold: 0),
        GlassFinish(id: 1, name: "ساعة العاج", threshold: 300),
        GlassFinish(id: 2, name: "ساعة الفضّة", threshold: 1500),
        GlassFinish(id: 3, name: "ساعة الذهب", threshold: 5000),
        GlassFinish(id: 4, name: "مدار القمر", threshold: 0),
        GlassFinish(id: 5, name: "سكينة", threshold: 0)
    ]
    static let displayed = [5, 0, 4, 1, 2, 3].map { all[$0] }
    static func selected(_ id: Int, grains: Int) -> Int {
        guard let item = all[safe: id], item.threshold <= grains else { return 0 }
        return id
    }
}

extension Store {
    var glass: Int { GlassFinish.selected(data.int("glass", 5), grains: grains) }
    var dailyFraction: Double { min(1, Double(minutes) / Double(goal)) }
}

final class GlassImages: @unchecked Sendable {
    static let shared = GlassImages()
    private let cache = NSCache<NSString, CGImage>()
    private let queue = DispatchQueue(label: "app.waqti.art", qos: .userInitiated)
    private let lock = NSLock()
    private var pending = Set<String>()

    private init() { cache.totalCostLimit = 42 * 1024 * 1024 }

    func purge() { cache.removeAllObjects() }

    static func scale(_ target: CGFloat) -> Int {
        switch target {
        case ..<180: return 8
        case ..<356: return 4
        case ..<705: return 2
        default: return 1
        }
    }

    static func sand(_ n: Int) -> String { String(format: "b%02d", n) }
    static func turn(_ kind: Int, _ n: Int) -> String { String(format: "t%d_%02d", kind, n) }

    #if canImport(CoreImage)
    // Service one GPU colour transform per cached sample. Preserve the original alpha and neutral highlights.
    private let colourContext = CIContext(options: [.workingColorSpace: NSNull(), .cacheIntermediates: false])
    private func tint(_ image: CGImage, _ id: Int) -> CGImage {
        guard id > 0, let p = SandMaterial.all[safe: id] else { return image }
        let r = CGFloat(p.red), g = CGFloat(p.green), b = CGFloat(p.blue)
        let source = CIImage(cgImage: image)
        let coloured = source.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: 1 + r, y: 0, z: -r, w: 0),
            "inputGVector": CIVector(x: g, y: 1, z: -g, w: 0),
            "inputBVector": CIVector(x: b, y: 0, z: 1 - b, w: 0)
        ])
        return colourContext.createCGImage(coloured, from: source.extent) ?? image
    }
    #endif

    func get(_ name: String, _ scale: Int, sand: Int = 0) -> CGImage? {
        let key = "\(name)#\(scale)#\(sand)" as NSString
        if let image = cache.object(forKey: key) { return image }
        guard let url = Assets.url(name, "webp", folder: "glass"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any]
        let width = properties?[kCGImagePropertyPixelWidth as String] as? Int ?? 1240
        let height = properties?[kCGImagePropertyPixelHeight as String] as? Int ?? 1240
        let options: [String: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways as String: true,
            kCGImageSourceShouldCacheImmediately as String: true,
            kCGImageSourceThumbnailMaxPixelSize as String: max(width, height) / max(1, scale)
        ]
        let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        guard let raw = thumbnail ?? CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        #if canImport(CoreImage)
        let image = tint(raw, sand)
        #else
        let image = raw
        #endif
        cache.setObject(image, forKey: key, cost: image.bytesPerRow * image.height)
        return image
    }

    func prepare(_ names: [String], scale: Int, sand: Int = 0) {
        for name in names {
            let key = "\(name)#\(scale)#\(sand)"
            if cache.object(forKey: key as NSString) != nil { continue }
            lock.lock()
            let new = pending.insert(key).inserted
            lock.unlock()
            guard new else { continue }
            queue.async { [weak self] in
                guard let self else { return }
                _ = self.get(name, scale, sand: sand)
                self.lock.lock()
                self.pending.remove(key)
                self.lock.unlock()
            }
        }
    }

    func warm(kind: Int, pixels: CGFloat, turn: Bool) {
        let scale = Self.scale(pixels)
        var names = ["m\(kind)_back", "m\(kind)_front", "b48", "b00", "b01"]
        if turn { names += (1...8).map { Self.turn(kind, $0) } }
        if scale <= 2 { names += ["fall", "land", "slide"] }
        prepare(names, scale: scale)
    }
}

struct Hourglass: View {
    var kind: Int
    var material: Int = 0
    var fraction: Double
    var running: Bool = false
    var angle: Double? = nil
    var lean: Double = 0
    var start: Date? = nil
    var motion: SandMotion? = nil
    @State private var stopped: ContinuousClock.Instant?
    @Environment(\.displayScale) private var scale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let model = kind.bounded(0...(GlassFinish.all.count - 1))
        let palette = SandMaterial.all[material.bounded(0...(SandMaterial.all.count - 1))]
        let animated = !reduceMotion && scenePhase == .active
        let flowing = running && animated && fraction < 1
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !flowing && stopped == nil)) { tick in
            let time = tick.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 40)
            let head = start.map { (tick.date.timeIntervalSince($0) / 0.136).bounded(0...1) } ?? 1
            let fill = (motion?.current ?? fraction).bounded(0...1)
            let trail = stopped.map { value -> Double in
                let d = value.duration(to: .now).components
                return ((Double(d.seconds) + Double(d.attoseconds) / 1e18) / 0.136).bounded(0...1)
            } ?? 1
            Canvas(opaque: false, colorMode: .nonLinear, rendersAsynchronously: false) { canvas, size in
                canvas.withCGContext { context in
                    let painter = GlassPainter(context: context, size: size, scale: scale, kind: model, sand: palette.id)
                    painter.render(fraction: CGFloat(fill), angle: angle.map { CGFloat($0) },
                                   lean: CGFloat(lean), seconds: time, head: flowing ? CGFloat(head) : (trail < 1 && animated ? 1 : 0),
                                   tail: flowing ? 0 : CGFloat(trail))
                }
            }
        }
        .onChange(of: running) { on in
            stopped = !on && animated && fraction < 1 ? ContinuousClock.now : nil
        }
        .task(id: stopped) {
            guard stopped != nil else { return }
            do { try await Task.sleep(for: .milliseconds(150)) } catch { return }
            stopped = nil
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(GlassFinish.all[model].name + "، " + palette.name)
        .accessibilityValue(ar(Int(fraction.bounded(0...1) * 100)) + "٪")
    }
}

struct GlassPainter {
    let context: CGContext
    let size: CGSize
    let scale: CGFloat
    let kind: Int
    var sand: Int = 0
    private var material: SandMaterial { SandMaterial.all[safe: sand] ?? SandMaterial.all[0] }
    let art = GlassImages.shared
    var height: CGFloat { min(size.height, size.width / 0.62) }
    var sample: Int { GlassImages.scale(height * scale) }
    var x: CGFloat { size.width / 2 }
    var y: CGFloat { size.height / 2 }
    var top: CGFloat { y - height / 2 }

    func render(fraction: CGFloat, angle: CGFloat?, lean: CGFloat, seconds: TimeInterval, head: CGFloat, tail: CGFloat = 0) {
        guard height >= 8 else { return }
        context.interpolationQuality = .high
        if let angle {
            let k = Int((abs(angle) / 6).rounded()).bounded(0...30)
            if k > 0 && k < 30 {
                let names = [k + 1, k + 2, k + 3, k - 1].filter { (1...29).contains($0) }.map { GlassImages.turn(kind, $0) }
                art.prepare(names, scale: sample)
                if sand != 0 { art.prepare(names, scale: sample, sand: sand) }
                if let image = art.get(GlassImages.turn(kind, k), sample) {
                    let side = min(height * 3.36 / 3.12, size.width * 1.1)
                    let way: CGFloat = angle < 0 ? -1 : 1
                    context.saveGState()
                    context.translateBy(x: x, y: y)
                    context.rotate(by: way * (abs(angle) - 6 * CGFloat(k)) * .pi / 180)
                    context.scaleBy(x: way, y: 1)
                    let frame = CGRect(x: -side / 2, y: -side / 2, width: side, height: side)
                    drawTurn(image, frame: frame, index: k)
                    context.restoreGState()
                    return
                }
            }
            if k == 0 { upright(fraction: 1, lean: 0, seconds: 0, head: 0, tail: 0); return }
        }
        upright(fraction: fraction, lean: lean, seconds: seconds, head: head, tail: tail)
    }

    private func drawTurn(_ image: CGImage, frame: CGRect, index: Int) {
        #if canImport(CoreGraphics)
        if sand != 0, let variant = art.get(GlassImages.turn(kind, index), sample, sand: sand) {
            let widths: [CGFloat] = [0.034,0.040,0.065,0.107,0.162,0.223,0.284,0.337,0.384,0.423,0.454,0.478,0.495,0.505,0.507,0.504,0.494,0.477,0.451,0.409,0.352]
            let mask = CGMutablePath()
            let a = CGFloat(index) * .pi / 30
            for i in 0...41 {
                let k = i <= 20 ? i : 41 - i
                let z = -CGFloat(k) / 20
                let r: CGFloat = (widths[k] + 0.015) * (i <= 20 ? 1 : -1)
                let dx = r * cos(a) + z * sin(a)
                let dz = z * cos(a) - r * sin(a)
                let d = frame.width * 3.12 / 3.36
                let point = CGPoint(x: dx * SandProfile.unit(dz) * d, y: (SandProfile.y(dz) - 0.5) * d)
                if i == 0 { mask.move(to: point) } else { mask.addLine(to: point) }
            }
            mask.closeSubpath()
            context.saveGState()
            context.addRect(frame)
            context.addPath(mask)
            context.clip(using: .evenOdd)
            draw(image, in: frame)
            context.restoreGState()
            context.saveGState()
            context.addPath(mask)
            context.clip()
            draw(variant, in: frame)
            context.restoreGState()
            return
        }
        #endif
        draw(image, in: frame)
    }

    private func halo(at p: CGPoint, radius: CGFloat, strength: CGFloat) {
        #if canImport(CoreGraphics)
        guard material.radiance > 0, strength > 0, height >= 45 else { return }
        let opacity = strength * CGFloat(material.radiance)
        let colors = [UIColor(rgb: material.hue, alpha: opacity).cgColor, UIColor(rgb: material.hue, alpha: 0).cgColor]
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: nil) else { return }
        context.drawRadialGradient(gradient, startCenter: p, startRadius: 0, endCenter: p, endRadius: radius, options: [])
        #endif
    }

    private func upright(fraction: CGFloat, lean: CGFloat, seconds: TimeInterval, head: CGFloat, tail: CGFloat) {
        let w = height * 0.62
        let frame = CGRect(x: x - w / 2, y: top, width: w, height: height)
        let box = CGRect(x: frame.minX + w * 170 / 769, y: top + height * 156 / 1240,
                         width: w * 430 / 769, height: height * 874 / 1240)
        let u = SandProfile.moment(fraction)
        let k = Int(u).bounded(0...48)
        let mix = u - CGFloat(k)
        draw(art.get("m\(kind)_back", sample), in: frame)
        let peak = SandProfile.value(SandProfile.peak, u)
        let pit = SandProfile.value(SandProfile.pit, u)
        halo(at: CGPoint(x: x, y: top + SandProfile.y(pit * 0.8) * height), radius: height * 0.35, strength: 0.27 * sqrt(1 - fraction))
        halo(at: CGPoint(x: x, y: top + SandProfile.y(peak - min(0.18, fraction)) * height), radius: height * 0.35, strength: 0.27 * sqrt(fraction))
        let image = art.get(GlassImages.sand(k), sample, sand: sand)
        if k < 48 && mix > 0.001 && height > 56 {
            context.saveGState()
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            draw(image, in: box, opacity: 1 - mix)
            context.setBlendMode(.plusLighter)
            draw(art.get(GlassImages.sand(k + 1), sample, sand: sand), in: box, opacity: mix)
            context.endTransparencyLayer()
            context.restoreGState()
        } else {
            draw(image, in: box)
        }
        if head > 0 && tail < head && fraction < 1 {
            flow(moment: u, lean: lean, seconds: seconds, head: head, tail: tail)
        }
        draw(art.get("m\(kind)_front", sample), in: frame)
    }

    private func flow(moment: CGFloat, lean: CGFloat, seconds: TimeInterval, head: CGFloat, tail: CGFloat) {
        let funnel: CGFloat = -0.055
        let peak = SandProfile.value(SandProfile.peak, moment)
        let bend = lean.bounded(-0.19...0.19)
        let depth = min(0.93, (funnel - peak) / (1 - 0.613 * abs(tan(bend))))
        let fall = min(depth, 1.05 * head * head)
        let stop = 1.05 * tail * tail
        guard stop < fall else { return }
        let end = funnel - fall
        let unit = SandProfile.unit(-0.5) * height
        let frame = Int(seconds * 30) % 40
        let startY = top + SandProfile.y(funnel) * height
        let endY = top + SandProfile.y(end) * height
        let length = max(0, endY - startY) / cos(bend)
        context.saveGState()
        context.translateBy(x: x, y: startY)
        context.rotate(by: bend)
        #if canImport(CoreGraphics)
        let offset = ((SandProfile.y(funnel - stop) - SandProfile.y(funnel)) * height) / cos(bend)
        if tail > 0 { context.clip(to: CGRect(x: -unit, y: offset, width: 2 * unit, height: length)) }
        if material.radiance > 0 {
            context.setStrokeColor(UIColor(rgb: material.hue, alpha: CGFloat(material.radiance) * 0.24).cgColor)
            context.setLineWidth(unit * 0.045)
            context.move(to: .zero)
            context.addLine(to: CGPoint(x: 0,y: length))
            context.strokePath()
        }
        #endif
        if sample <= 2 {
            let w = unit * 44 / 430
            let crop = (funnel - end) * 430 / 410
            sprite("fall", columns: 40, rows: 1, frame: frame, crop: crop,
                   box: CGRect(x: -w / 2, y: 0, width: w, height: length + 0.006 * unit))
        } else {
            context.setStrokeColor(UIColor(rgb: material.light, alpha: 0.92).cgColor)
            context.setLineWidth(max(0.65, unit * 0.020))
            context.move(to: .zero)
            context.addLine(to: CGPoint(x: 0, y: length))
            context.strokePath()
        }
        #if canImport(CoreGraphics)
        if height > 84 {
            context.setFillColor(UIColor(rgb: material.light, alpha: 0.84).cgColor)
            for i in 0..<19 {
                let age = (seconds / 0.136 + Double(i) * 0.618034).truncatingRemainder(dividingBy: 1)
                let distance = CGFloat(1.05 * age * age)
                if distance <= stop || distance >= fall { continue }
                let drift = sin(CGFloat(i * 17)) * (0.003 + 0.017 * CGFloat(age)) * unit
                let sy = ((SandProfile.y(funnel - distance) - SandProfile.y(funnel)) * height) / cos(bend)
                let r = unit * (0.0025 + CGFloat(i % 3) * 0.00115)
                context.fillEllipse(in: CGRect(x: drift - r, y: sy - r, width: r * 2, height: r * 2))
            }
        }
        #endif
        context.restoreGState()
        guard sample <= 2 else { return }
        if fall >= depth {
            let dx = -tan(bend) * (endY - startY)
            let landing = endY
            halo(at: CGPoint(x: x+dx, y: landing), radius: unit * 0.113, strength: 0.65 * (1 - tail))
            let box = CGRect(x: x + dx - 150 * unit / 430, y: landing - 56 * unit / 430,
                             width: 300 * unit / 430, height: 170 * unit / 430)
            sprite("land", columns: 8, rows: 5, frame: frame, box: box)
        }
        let width = SandProfile.value(SandProfile.wide, moment)
        if width > 0.05 && tail == 0 {
            let pit = SandProfile.value(SandProfile.pit, moment)
            let m = width * SandProfile.unit(pit) * height / 150
            let box = CGRect(x: x - 154 * m, y: top + SandProfile.y(pit) * height - 117.7 * m,
                             width: 308 * m, height: 58 * m)
            sprite("slide", columns: 5, rows: 8, frame: frame, box: box)
        }
    }

    private func sprite(_ name: String, columns: Int, rows: Int, frame: Int, crop: CGFloat = 1, box: CGRect) {
        guard let sheet = art.get(name, sample, sand: sand) else { return }
        let w = sheet.width / columns
        let h = sheet.height / rows
        let rect = CGRect(x: (frame % columns) * w, y: (frame / columns) * h,
                          width: w, height: max(1, Int(CGFloat(h) * crop.bounded(0...1))))
        draw(sheet.cropping(to: rect), in: box)
    }

    private func draw(_ image: CGImage?, in rect: CGRect, opacity: CGFloat = 1) {
        guard let image else { return }
        context.saveGState()
        context.setAlpha(opacity)
        context.translateBy(x: rect.minX, y: rect.maxY)
        context.scaleBy(x: 1, y: -1)
        context.draw(image, in: CGRect(origin: .zero, size: rect.size))
        context.restoreGState()
    }
}
