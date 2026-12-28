import SwiftUI
import UIKit

extension UIColor {
    convenience init(rgb value: UInt, alpha: CGFloat = 1) {
        self.init(red: CGFloat((value >> 16) & 255) / 255, green: CGFloat((value >> 8) & 255) / 255,
                  blue: CGFloat(value & 255) / 255, alpha: alpha)
    }
}

extension Color {
    init(rgb value: UInt) { self.init(uiColor: UIColor(rgb: value)) }

    static func adaptive(_ light: UInt, _ dark: UInt) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(rgb: dark) : UIColor(rgb: light) })
    }
}

enum Ink {
    static let deep = Color(rgb: 0x061628)
    static let sea = Color(rgb: 0x065D65)
    static let lagoon = Color(rgb: 0x083F47)
    static let teal = Color.adaptive(0x05606A, 0x91D8D8)
    static let text = Color.adaptive(0x092C34, 0xEDF7F5)
    static let muted = Color.adaptive(0x496970, 0xAAC3C5)
    static let faint = Color.adaptive(0xE4EEEE, 0x23414A)
    static let canvas = Color.adaptive(0xFFFFFF, 0x091E25)
    static let card = Color.adaptive(0xF3F7F6, 0x112F37)
    static let mist = Color.adaptive(0xE6F1F0, 0x143D44)
    static let parchment = Color.adaptive(0xFCF6E9, 0x122B33)
    static let brass = Color.adaptive(0x855405, 0xF9D889)
    static let gold = Color(rgb: 0xD9A747)
    static let honey = Color(rgb: 0xFFE29A)
    static let darkGold = Color(rgb: 0x382802)
    static let error = Color.adaptive(0xAE332A, 0xFFADA2)
    static let leaf = LinearGradient(colors: [Color(rgb: 0xFDE8AA), Color(rgb: 0xE8BE62), Color(rgb: 0xC69632)],
                                     startPoint: .topTrailing, endPoint: .bottomLeading)
    static let heading = LinearGradient(colors: [Color(rgb: 0x061C2B), Color(rgb: 0x06434A), Color(rgb: 0x0E6166)],
                                        startPoint: .topLeading, endPoint: .bottomTrailing)

    static let swatches: [UInt] = [0xEABC4F, 0x5AB9B5, 0xAACC66, 0xE99F6C]
    static func swatch(_ index: Int) -> Color { Color(rgb: swatches[index.bounded(0...3)]) }
}

extension Font {
    static func waqti(_ size: CGFloat = 16, bold: Bool = false) -> Font {
        .custom(bold ? "IBMPlexSansArabic-SemiBold" : "IBMPlexSansArabic-Regular", size: size, relativeTo: .body)
    }
    static func titleInk(_ size: CGFloat = 23) -> Font {
        .custom("KFGQPCKSARegular-Bold", size: size, relativeTo: .title3)
    }
    /// the verses of the mushaf and nothing else: its marks are right in no other face
    static func mushaf(_ size: CGFloat = 25) -> Font { .custom("KFGQPCHAFSUthmanicScript-Regula", size: size, relativeTo: .body) }
    static func manuscript(_ size: CGFloat = 22, bold: Bool = false) -> Font {
        .custom(bold ? "KFGQPCUthmanTahaNaskh-Bold" : "KFGQPCUthmanTahaNaskh", size: size, relativeTo: .body)
    }
}

extension Text {
    /// The words of a book. «May God be pleased with him» and its sisters are single signs that the face of the book does not draw:
    /// they are drawn in another, so that they never fall out of the text.
    static func book(_ text: String) -> Text {
        var out = Text(""), run = "", prayer = false
        func close() { if !run.isEmpty { out = out + (prayer ? Text(run).font(.custom("ScheherazadeNew-Regular", size: 22, relativeTo: .body)) : Text(run)); run = "" } }
        for c in text {
            let sign = c.unicodeScalars.contains { (0xFD40...0xFD4F).contains($0.value) || [0xFDCF, 0xFDFB, 0xFDFD, 0xFDFE, 0xFDFF].contains($0.value) }
            if sign != prayer { close(); prayer = sign }
            run.append(c)
        }
        close()
        return out
    }
}

enum Brand {
    static let word = image("word")
    static let emblem = image("emblem")
    static let charity = image("charity")
    private static func image(_ name: String) -> UIImage? {
        guard let file = Assets.url(name, "png", folder: "Brand") else { return nil }
        return UIImage(contentsOfFile: file.path)
    }
}

struct Wordmark: View {
    var color = Color.white
    var body: some View {
        Group {
            if let image = Brand.word {
                Image(uiImage: image).renderingMode(.template).resizable().scaledToFit().foregroundColor(color)
            } else {
                Text("وقتي ثمين").font(.titleInk(32)).foregroundColor(color)
            }
        }
        .accessibilityLabel("وقتي ثمين")
    }
}

struct Initiative: View {
    var compact = false
    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 24) {
                if let emblem = Brand.emblem {
                    Image(uiImage: emblem).resizable().scaledToFit()
                        .accessibilityLabel("مبادرة وقتي ثمين")
                }
                Rectangle().fill(Color(rgb: 0xDDEAE8)).frame(width: 1)
                if let logo = Brand.charity {
                    Image(uiImage: logo).resizable().scaledToFit()
                        .accessibilityLabel("جمعية الارتقاء الخيرية")
                }
            }
            .frame(height: compact ? 46 : 82)
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(.white, in: RoundedRectangle(cornerRadius: 20))
            Text("مبادرة وقتي ثمين من مشاريع جمعية الارتقاء الخيرية")
                .font(.waqti(compact ? 13 : 16, bold: true)).foregroundColor(Ink.teal)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct Pressed: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduce
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle()) // a painted background does not take touches: without this the space between the words is dead
            .opacity(configuration.isPressed ? 0.75 : 1)
            .scaleEffect(configuration.isPressed && !reduce ? 0.97 : 1)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

enum ActionTint { case primary, secondary, gilded, danger, glass }

struct ActionButton: View {
    let title: String
    let icon: String?
    let tint: ActionTint
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled

    init(_ title: String, _ icon: String? = nil, tint: ActionTint = .primary, action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.tint = tint
        self.action = action
    }

    private var foreground: Color {
        switch tint {
        case .gilded: return Ink.darkGold
        case .secondary: return Ink.teal
        case .danger: return Ink.error
        default: return .white
        }
    }

    @ViewBuilder private var fill: some View {
        switch tint {
        case .primary: Ink.sea
        case .secondary: Ink.mist
        case .gilded: Ink.leaf
        case .danger: Ink.error.opacity(0.1)
        case .glass: Color.white.opacity(0.14)
        }
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon { Image(systemName: icon).font(.system(size: 17, weight: .medium)) }
                Text(title).font(.waqti(16, bold: true)).multilineTextAlignment(.center)
            }
            .foregroundColor(foreground)
            .padding(.horizontal, 12).padding(.vertical, 9)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(fill).clipShape(Capsule()).contentShape(Capsule())
        }
        .buttonStyle(Pressed()).opacity(enabled ? 1 : 0.47)
    }
}

struct RoundButton: View {
    var icon: String
    var title: String
    var tint: Color
    var fill: Color
    var size: CGFloat
    var action: () -> Void
    @Environment(\.isEnabled) private var enabled
    init(_ icon: String, _ title: String, tint: Color = Ink.teal, fill: Color = Ink.mist,
         size: CGFloat = 44, action: @escaping () -> Void) {
        self.icon = icon
        self.title = title
        self.tint = tint
        self.fill = fill
        self.size = size
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size * 0.416, weight: .medium))
                .foregroundColor(tint).frame(width: size, height: size)
                .background(fill, in: Circle()).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(Pressed()).accessibilityLabel(title).opacity(enabled ? 1 : 0.42)
    }
}

struct Heading: View {
    let title: String
    var more: String?
    var action: (() -> Void)?

    init(_ title: String, more: String? = nil, action: (() -> Void)? = nil) {
        self.title = title
        self.more = more
        self.action = action
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.titleInk(23)).foregroundColor(Ink.text)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 6)
            if let more, let action {
                Button(action: action) {
                    HStack(spacing: 4) {
                        Text(more).font(.waqti(14, bold: true))
                        Image(systemName: "chevron.forward").font(.caption)
                    }.foregroundColor(Ink.teal)
                }.buttonStyle(.plain)
            }
        }
    }
}

struct RowAction: View {
    let icon: String
    let title: String
    var detail = ""
    var color = Ink.teal
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.system(size: 18)).frame(width: 40, height: 40)
                    .foregroundColor(color).background(color.opacity(0.09), in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.waqti(16, bold: true)).foregroundColor(Ink.text)
                    if !detail.isEmpty { Text(detail).font(.waqti(13)).foregroundColor(Ink.muted) }
                }.multilineTextAlignment(.leading)
                Spacer(minLength: 2)
                Image(systemName: "chevron.forward").font(.caption.bold()).foregroundColor(Ink.muted)
            }
            .padding(12).frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .background(Ink.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(Pressed())
    }
}

struct Chip: View {
    let title: String
    var selected: Bool
    var icon: String?
    var action: () -> Void

    init(_ title: String, selected: Bool = false, icon: String? = nil, action: @escaping () -> Void) {
        self.title = title
        self.selected = selected
        self.icon = icon
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let icon { Image(systemName: icon).font(.footnote) }
                Text(title).font(.waqti(14, bold: selected))
            }
            .foregroundColor(selected ? .white : Ink.teal)
            .padding(.vertical, 7).padding(.horizontal, 14)
            .background(selected ? Ink.sea : Ink.mist, in: Capsule())
            .frame(minHeight: 44)
        }
        .buttonStyle(Pressed())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct Choices: View {
    let labels: [String]
    let selection: Int
    let action: (Int) -> Void

    init(_ labels: [String], _ selection: Int, action: @escaping (Int) -> Void) {
        self.labels = labels
        self.selection = selection
        self.action = action
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            strip.fixedSize(horizontal: true, vertical: false)
            ScrollView(.horizontal, showsIndicators: false) { strip }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var strip: some View {
        HStack(spacing: 6) {
            ForEach(labels.indices, id: \.self) { i in
                Chip(labels[i], selected: i == selection) { action(i) }
            }
        }
    }
}

/// A choice between a few equal pages, in one strip.
struct Segments: View {
    let labels: [String]
    let selection: Int
    let action: (Int) -> Void

    init(_ labels: [String], _ selection: Int, action: @escaping (Int) -> Void) {
        self.labels = labels
        self.selection = selection
        self.action = action
    }

    var body: some View {
        HStack(spacing: 3) {
            ForEach(labels.indices, id: \.self) { i in
                Button { action(i) } label: {
                    Text(labels[i]).font(.waqti(15, bold: i == selection)).lineLimit(1).minimumScaleFactor(0.8)
                        .foregroundColor(i == selection ? .white : Ink.muted)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(i == selection ? Ink.sea : .clear, in: Capsule()).contentShape(Capsule())
                }
                .buttonStyle(Pressed()).accessibilityIdentifier("segment.\(i)")
                .accessibilityAddTraits(i == selection ? .isSelected : [])
            }
        }.padding(4).background(Ink.mist, in: Capsule())
    }
}

struct Meter: View {
    let fraction: Double
    var color = Ink.gold
    var height: CGFloat = 5
    var body: some View {
        GeometryReader { box in
            ZStack(alignment: .leading) {
                Capsule().fill(Ink.muted.opacity(0.16))
                Capsule().fill(color).frame(width: box.size.width * CGFloat(fraction.bounded(0...1)))
            }
        }
        .frame(height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("التقدّم")
        .accessibilityValue(ar(Int(fraction.bounded(0...1) * 100)) + "٪")
    }
}

struct Hint: View {
    let text: String
    var icon: String
    init(_ text: String, icon: String = "info.circle") { self.text = text; self.icon = icon }
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 9) {
            Image(systemName: icon).foregroundColor(Ink.teal)
            Text(text).font(.waqti(14)).foregroundColor(Ink.muted).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(14).background(Ink.card, in: RoundedRectangle(cornerRadius: 17))
    }
}

/// While the line is lost it tries again by itself, later and later, up to half a minute apart.
struct Retry: View {
    var text: String
    var alone = true
    var retry: () -> Void
    private var lost: Bool { text == Fault("network").localizedDescription }
    var body: some View {
        VStack(spacing: 10) {
            Hint(text, icon: "exclamationmark.circle")
            ActionButton(lost && alone ? "حاول الآن" : "أعد المحاولة", "arrow.clockwise", tint: .secondary, action: retry)
        }
        .task(id: text) {
            guard lost, alone else { return }
            var wait = 5
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(wait))
                if Task.isCancelled { return }
                retry()
                wait = min(30, wait * 2)
            }
        }
    }
}

extension View {
    func tile(_ fill: Color = Ink.card, radius: CGFloat = 22, padding: CGFloat = 16) -> some View {
        self.padding(padding).frame(maxWidth: .infinity, alignment: .leading)
            .background(fill, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }

    func field() -> some View {
        self.font(.waqti()).foregroundColor(Ink.text).padding(.horizontal, 14).padding(.vertical, 11)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(Ink.card, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Ink.faint))
    }

    func readingWidth(_ width: CGFloat = 740) -> some View {
        self.frame(maxWidth: width).frame(maxWidth: .infinity)
    }

    func rtl() -> some View {
        self.environment(\.layoutDirection, .rightToLeft)
            .environment(\.locale, Locale(identifier: "ar"))
            .font(.waqti()).tint(Ink.teal)
    }
}
