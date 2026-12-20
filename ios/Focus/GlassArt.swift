import SwiftUI
import ImageIO

struct GlassFinish: Identifiable, Hashable {
    let id: Int
    let name: String
    let threshold: Int
    static let all = [
        GlassFinish(id: 0, name: "ساعة الفيروز", threshold: 0),
        GlassFinish(id: 1, name: "ساعة العاج", threshold: 300),
        GlassFinish(id: 2, name: "ساعة الفضّة", threshold: 1500),
        GlassFinish(id: 3, name: "ساعة الذهب", threshold: 5000)
    ]
}

extension Store {
    var unlocked: Int { GlassFinish.all.last(where: { $0.threshold <= grains })?.id ?? 0 }
    var glass: Int { data.int("glass").bounded(0...unlocked) }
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

    func get(_ name: String, _ scale: Int) -> CGImage? {
        let key = "\(name)#\(scale)" as NSString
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
        guard let image = thumbnail ?? CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        cache.setObject(image, forKey: key, cost: image.bytesPerRow * image.height)
        return image
    }

    func prepare(_ names: [String], scale: Int) {
        for name in names {
            let key = "\(name)#\(scale)"
            if cache.object(forKey: key as NSString) != nil { continue }
            lock.lock()
            let new = pending.insert(key).inserted
            lock.unlock()
            guard new else { continue }
            queue.async { [weak self] in
                guard let self else { return }
                _ = self.get(name, scale)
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
    var fraction: Double
    var running: Bool = false
    var angle: Double? = nil
    var lean: Double = 0
    var start: Date? = nil
    @Environment(\.displayScale) private var scale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let flowing = running && !reduceMotion && fraction < 0.999 && scenePhase == .active
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !flowing)) { tick in
            let time = tick.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 40)
            let head = start.map { (tick.date.timeIntervalSince($0) / 0.62).bounded(0...1) } ?? 1
            Canvas(opaque: false, colorMode: .nonLinear, rendersAsynchronously: false) { canvas, size in
                canvas.withCGContext { context in
                    let painter = GlassPainter(context: context, size: size, scale: scale, kind: kind.bounded(0...3))
                    painter.render(fraction: CGFloat(fraction.bounded(0...1)), angle: angle.map { CGFloat($0) },
                                   lean: CGFloat(lean), seconds: time, head: flowing ? CGFloat(head) : 0)
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(GlassFinish.all[kind.bounded(0...3)].name)
        .accessibilityValue(ar(Int(fraction.bounded(0...1) * 100)) + "٪")
    }
}

struct GlassPainter {
    let context: CGContext
    let size: CGSize
    let scale: CGFloat
    let kind: Int
    let art = GlassImages.shared
    var height: CGFloat { min(size.height, size.width / 0.62) }
    var sample: Int { GlassImages.scale(height * scale) }
    var x: CGFloat { size.width / 2 }
    var y: CGFloat { size.height / 2 }
    var top: CGFloat { y - height / 2 }

    func render(fraction: CGFloat, angle: CGFloat?, lean: CGFloat, seconds: TimeInterval, head: CGFloat) {
        guard height >= 8 else { return }
        context.interpolationQuality = .high
        if let angle {
            let k = Int((abs(angle) / 6).rounded()).bounded(0...30)
            if k > 0 && k < 30 {
                let names = [k + 1, k + 2, k + 3, k - 1].filter { (1...29).contains($0) }.map { GlassImages.turn(kind, $0) }
                art.prepare(names, scale: sample)
                if let image = art.get(GlassImages.turn(kind, k), sample) {
                    let side = min(height * 3.36 / 3.12, size.width * 1.1)
                    let way: CGFloat = angle < 0 ? -1 : 1
                    context.saveGState()
                    context.translateBy(x: x, y: y)
                    context.rotate(by: way * (abs(angle) - 6 * CGFloat(k)) * .pi / 180)
                    context.scaleBy(x: way, y: 1)
                    draw(image, in: CGRect(x: -side / 2, y: -side / 2, width: side, height: side))
                    context.restoreGState()
                    return
                }
            }
            if k == 0 { upright(fraction: 1, lean: 0, seconds: 0, head: 0); return }
        }
        upright(fraction: fraction, lean: lean, seconds: seconds, head: head)
    }

    private func upright(fraction: CGFloat, lean: CGFloat, seconds: TimeInterval, head: CGFloat) {
        let w = height * 0.62
        let frame = CGRect(x: x - w / 2, y: top, width: w, height: height)
        let box = CGRect(x: frame.minX + w * 170 / 769, y: top + height * 156 / 1240,
                         width: w * 430 / 769, height: height * 874 / 1240)
        let u = SandProfile.moment(fraction)
        let k = Int(u).bounded(0...48)
        let mix = u - CGFloat(k)
        draw(art.get("m\(kind)_back", sample), in: frame)
        let image = art.get(GlassImages.sand(k), sample)
        if k < 48 && mix > 0.03 && height > 90 {
            context.saveGState()
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            draw(image, in: box, opacity: 1 - mix)
            context.setBlendMode(.plusLighter)
            draw(art.get(GlassImages.sand(k + 1), sample), in: box, opacity: mix)
            context.endTransparencyLayer()
            context.restoreGState()
        } else {
            draw(image, in: box)
        }
        if head > 0 && fraction < 0.9985 {
            flow(moment: u, lean: lean, seconds: seconds, head: head)
        }
        draw(art.get("m\(kind)_front", sample), in: frame)
    }

    private func flow(moment: CGFloat, lean: CGFloat, seconds: TimeInterval, head: CGFloat) {
        let funnel: CGFloat = -0.055
        let peak = SandProfile.value(SandProfile.peak, moment)
        let end = max(peak, funnel - 1.05 * head * head)
        let unit = SandProfile.unit(-0.5) * height
        let bend = lean.bounded(-0.16...0.16)
        let frame = Int(seconds * 30) % 40
        let startY = top + SandProfile.y(funnel) * height
        let endY = top + SandProfile.y(end) * height
        let length = max(0, endY - startY)
        context.saveGState()
        context.translateBy(x: x, y: startY)
        context.rotate(by: bend)
        if sample <= 2 {
            let w = unit * 44 / 430
            let crop = (funnel - end) * 430 / 410
            sprite("fall", columns: 40, rows: 1, frame: frame, crop: crop,
                   box: CGRect(x: -w / 2, y: 0, width: w, height: length + 0.006 * unit))
        } else {
            context.setStrokeColor(UIColor(rgb: 0xF9CF7D, alpha: 0.92).cgColor)
            context.setLineWidth(max(0.65, unit * 0.020))
            context.move(to: .zero)
            context.addLine(to: CGPoint(x: 0, y: length))
            context.strokePath()
        }
        context.restoreGState()
        guard sample <= 2 else { return }
        if end <= peak {
            let dx = -tan(bend) * (funnel - peak) * unit
            let landing = top + SandProfile.y(peak) * height + abs(dx) * 0.6
            let box = CGRect(x: x + dx - 150 * unit / 430, y: landing - 56 * unit / 430,
                             width: 300 * unit / 430, height: 170 * unit / 430)
            sprite("land", columns: 8, rows: 5, frame: frame, box: box)
        }
        let width = SandProfile.value(SandProfile.wide, moment)
        if width > 0.05 {
            let pit = SandProfile.value(SandProfile.pit, moment)
            let m = width * SandProfile.unit(pit) * height / 150
            let box = CGRect(x: x - 154 * m, y: top + SandProfile.y(pit) * height - 117.7 * m,
                             width: 308 * m, height: 58 * m)
            sprite("slide", columns: 5, rows: 8, frame: frame, box: box)
        }
    }

    private func sprite(_ name: String, columns: Int, rows: Int, frame: Int, crop: CGFloat = 1, box: CGRect) {
        guard let sheet = art.get(name, sample) else { return }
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
