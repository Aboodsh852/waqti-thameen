import ImageIO
import SwiftUI
import UIKit

// «ركوة ومحبرة»: the café and library in which the initiative began. The facts are in Content/rakwa.json, the same file as on Android.
// The server's copy takes their place when it arrives, so an hour or the number of books changes without a new release.

struct Place: Equatable {
    struct Corner: Equatable, Identifiable {
        let photo: String, title: String, line: String
        var id: String { photo }
    }
    /// Minutes after midnight in Irbid.
    struct Hours: Hashable { let from: Int, to: Int }
    struct Row: Equatable, Identifiable {
        let days: [Int], time: String
        var id: [Int] { days }
    }

    let version: Int, since: Int, women: Int
    /// The number once it is known. Zero: «آلاف».
    let books: Int
    let line: String, about: String, womenLine: String, note: String
    /// An unexpected closing: its reason takes the place of the hours.
    let closed: String
    let city: String, place: String, plus: String, map: String, phone: String
    let facebook: String, instagram: String, film: String
    let corners: [Corner]
    /// Monday is 1 and Sunday is 7.
    let hours: [Int: Hours]

    init?(_ j: JSON) {
        let photos = (j["photos"] as? [[String]] ?? []).filter { $0.count == 3 }
        let times = j.obj("hours")
        guard !j.str("about").isEmpty, !j.str("place").isEmpty, !photos.isEmpty, !times.isEmpty,
              j.str("map").hasPrefix("https://"), j.str("phone").hasPrefix("+") else { return nil }
        version = j.int("v"); since = j.int("since"); women = j.int("women"); books = j.int("books")
        line = j.str("line"); about = j.str("about"); womenLine = j.str("womenLine"); note = j.str("note"); closed = j.str("closed")
        city = j.str("city"); place = j.str("place"); plus = j.str("plus"); map = j.str("map"); phone = j.str("phone")
        facebook = j.str("facebook"); instagram = j.str("instagram"); film = j.str("film")
        corners = photos.map { Corner(photo: $0[0], title: $0[1], line: $0[2]) }
        var open: [Int: Hours] = [:]
        for day in 1...7 {
            if let t = times[String(day)] as? [Int], t.count == 2, t[0] < t[1] { open[day] = Hours(from: t[0], to: t[1]) }
        }
        hours = open
    }
}

struct DoorState: Equatable {
    enum Door { case open, shut, women, closed }
    let door: Door
    let text: String
}

extension Place {
    private static let names = ["الاثنين", "الثلاثاء", "الأربعاء", "الخميس", "الجمعة", "السبت", "الأحد"]
    private static let week = [6, 7, 1, 2, 3, 4, 5]
    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Amman") ?? .autoupdatingCurrent
        return c
    }
    /// Foundation counts from Sunday, and here Monday is 1.
    static func weekday(_ date: Date) -> Int { (calendar.component(.weekday, from: date) + 5) % 7 + 1 }

    /// 810 is «١:٣٠ ظهرًا», and 1440 is «١٢ ليلًا».
    static func hour(_ minute: Int) -> String {
        let m = minute % 1440, h = m / 60
        let part: String
        switch h {
        case 0: part = "ليلًا"
        case 1..<12: part = "صباحًا"
        case 12..<15: part = "ظهرًا"
        case 15..<17: part = "عصرًا"
        case 17..<21: part = "مساءً"
        default: part = "ليلًا"
        }
        return ar((h + 11) % 12 + 1) + (m % 60 > 0 ? ":" + ar(String(format: "%02d", m % 60)) : "") + " " + part
    }

    /// «السبت إلى الثلاثاء، والخميس»
    static func days(_ list: [Int]) -> String {
        var runs: [[Int]] = []
        for (i, d) in week.enumerated() where list.contains(d) {
            if i > 0, list.contains(week[i - 1]) { runs[runs.count - 1].append(d) } else { runs.append([d]) }
        }
        return runs.map { run in
            let a = names[run[0] - 1], b = names[run[run.count - 1] - 1]
            return run.count == 1 ? a : run.count == 2 ? "\(a) و\(b)" : "\(a) إلى \(b)"
        }.joined(separator: "، و")
    }

    /// Days with the same hours share a line, in the order of the week.
    var timetable: [Row] {
        var order: [Hours] = [], days: [Hours: [Int]] = [:]
        for d in Self.week where d != women {
            guard let t = hours[d] else { continue }
            if days[t] == nil { order.append(t) }
            days[t, default: []].append(d)
        }
        var rows = order.map { Row(days: days[$0] ?? [], time: "من \(Self.hour($0.from)) إلى \(Self.hour($0.to))") }
        if (1...7).contains(women) { rows.append(Row(days: [women], time: womenLine)) }
        return rows
    }

    /// Now, by the clock of Irbid, wherever the reader is.
    func door(at date: Date = Date()) -> DoorState {
        if !closed.isEmpty { return DoorState(door: .closed, text: closed) }
        let day = Self.weekday(date)
        let parts = Self.calendar.dateComponents([.hour, .minute], from: date)
        let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        if day == women { return DoorState(door: .women, text: "اليوم للنساء") }
        if let t = hours[day] {
            if minute >= t.from && minute < t.to { return DoorState(door: .open, text: "مفتوح الآن، حتى " + Self.hour(t.to)) }
            if minute < t.from { return DoorState(door: .shut, text: "مغلق الآن، يفتح " + Self.hour(t.from)) }
        }
        for k in 1...7 {
            let d = (day - 1 + k) % 7 + 1
            if d == women && k == 1 { return DoorState(door: .shut, text: "مغلق الآن، وغدًا للنساء") }
            if let t = hours[d] { return DoorState(door: .shut, text: "مغلق الآن، يفتح " + (k == 1 ? "غدًا" : Self.names[d - 1]) + " " + Self.hour(t.from)) }
        }
        return DoorState(door: .shut, text: "مغلق الآن")
    }
}

/// The app's own copy at once, then what was kept from the server, and the server is asked once in six hours.
@MainActor final class RakwaDesk: ObservableObject {
    static let shared = RakwaDesk()
    @Published private(set) var place: Place?
    private let own: Int
    private var asked = Date.distantPast

    private init() {
        let mine = (try? JSON.decode(Data(Assets.text("rakwa", "json").utf8))).flatMap { Place($0) }
        let saved = UserDefaults.standard.data(forKey: "rakwa.data").flatMap { try? JSON.decode($0) }.flatMap { Place($0) }
        own = mine?.version ?? 0
        if let saved, saved.version >= (mine?.version ?? 0) { place = saved } else { place = mine }
    }

    func refresh() async {
        let last = UserDefaults.standard.object(forKey: "rakwa.at") as? Date ?? .distantPast
        guard Date().timeIntervalSince(max(asked, last)) > 6 * 3600 else { return }
        asked = Date()
        guard let got = try? await Web.call("rakwa"), let next = Place(got), next.version >= own else { return }
        if let data = try? got.encoded() {
            UserDefaults.standard.set(data, forKey: "rakwa.data")
            UserDefaults.standard.set(Date(), forKey: "rakwa.at")
        }
        if next != place { place = next }
    }
}

enum RakwaArt {
    private static let kept = NSCache<NSString, UIImage>()
    static let mark = picture("rakwa_mark"), word = picture("rakwa_word")
    private static func picture(_ name: String) -> UIImage? {
        Assets.url(name, "png", folder: "rakwa").flatMap { UIImage(contentsOfFile: $0.path) }
    }
    static func seen(_ name: String, _ side: Int) -> UIImage? { kept.object(forKey: "\(name)\(side)" as NSString) }
    static func photo(_ name: String, _ side: Int) -> UIImage? {
        if let image = seen(name, side) { return image }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceShouldCacheImmediately: true,
                                        kCGImageSourceThumbnailMaxPixelSize: side]
        guard let url = Assets.url(name, "webp", folder: "rakwa"), let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let out = UIImage(cgImage: image)
        kept.setObject(out, forKey: "\(name)\(side)" as NSString)
        return out
    }
}

/// A picture of the place. It fills its frame, and is read away from the main thread.
struct RakwaPhoto: View {
    let name: String
    private let side: Int
    @State private var image: UIImage?
    init(_ name: String, small: Bool = false) {
        self.name = name
        side = small ? 760 : 1216
        _image = State(initialValue: RakwaArt.seen(name, small ? 760 : 1216))
    }

    var body: some View {
        Ink.lagoon
            .overlay { if let image { Image(uiImage: image).resizable().scaledToFill().transition(.opacity) } }
            .clipped()
            .task(id: name) {
                guard image == nil else { return }
                let name = name, side = side
                let ready = await Task.detached(priority: .userInitiated) { RakwaArt.photo(name, side) }.value
                withAnimation(.easeOut(duration: 0.25)) { image = ready }
            }
            .accessibilityHidden(true)
    }
}

/// The logo as it is: the pot and the books, then the name. White and gold on a picture, its own two colours on paper.
struct RakwaLogo: View {
    var height: CGFloat = 44
    var body: some View {
        HStack(spacing: height * 0.245) {
            if let mark = RakwaArt.mark { piece(mark, Ink.honey) }
            if let word = RakwaArt.word { piece(word, .white) }
        }
        .environment(\.layoutDirection, .rightToLeft)
        .accessibilityElement(children: .ignore).accessibilityLabel("ركوة ومحبرة")
    }
    private func piece(_ image: UIImage, _ color: Color) -> some View {
        Image(uiImage: image).renderingMode(.template).resizable().scaledToFit().frame(height: height).foregroundColor(color)
    }
}

struct DoorPill: View {
    let place: Place
    var onPhoto = false
    var body: some View {
        TimelineView(.everyMinute) { time in
            let state = place.door(at: time.date)
            HStack(spacing: 8) {
                Circle().fill(dot(state.door)).frame(width: 8, height: 8)
                Text(state.text).font(.waqti(14, bold: true)).foregroundColor(onPhoto ? .white : Ink.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 13).padding(.vertical, 7)
            .background(onPhoto ? AnyShapeStyle(Ink.deep.opacity(0.64)) : AnyShapeStyle(state.door == .women ? Ink.parchment : Ink.mist), in: Capsule())
            .accessibilityElement(children: .combine)
        }
    }
    private func dot(_ door: DoorState.Door) -> Color {
        switch door {
        case .open: return onPhoto ? Color(rgb: 0x8FE3D6) : Color.adaptive(0x1F8791, 0x8FE3D6)
        case .women: return Ink.gold
        default: return onPhoto ? .white.opacity(0.6) : Ink.muted
        }
    }
}

/// Its card on the first screen: the hall, the logo, and whether the door is open now.
struct RakwaCard: View {
    @EnvironmentObject private var store: Store
    @ObservedObject private var desk = RakwaDesk.shared

    var body: some View {
        if let place = desk.place {
            Button { store.push(.rakwa) } label: {
                VStack(alignment: .leading, spacing: 0) {
                    DoorPill(place: place, onPhoto: true)
                    Spacer(minLength: 26)
                    HStack(alignment: .bottom, spacing: 12) {
                        VStack(alignment: .leading, spacing: 9) {
                            RakwaLogo(height: 32)
                            Text(place.line + "، منها انطلقت المبادرة").font(.waqti(14)).foregroundColor(.white.opacity(0.92))
                                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.forward").font(.system(size: 15, weight: .bold)).foregroundColor(Ink.darkGold)
                            .frame(width: 38, height: 38).background(Ink.leaf, in: Circle())
                    }
                }
                .padding(15).frame(maxWidth: .infinity, minHeight: 190, alignment: .leading)
                .background {
                    ZStack {
                        RakwaPhoto("hall", small: true)
                        LinearGradient(stops: [.init(color: Ink.deep.opacity(0.08), location: 0), .init(color: Ink.deep.opacity(0.28), location: 0.42),
                                               .init(color: Ink.deep.opacity(0.92), location: 1)], startPoint: .top, endPoint: .bottom)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            }
            .buttonStyle(Pressed()).accessibilityIdentifier("open.rakwa")
            .task { await desk.refresh() }
        }
    }
}

/// The page: the hall first, then whether it is open, its corners, its hours, and the way to it.
struct RakwaView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.openURL) private var openURL
    @ObservedObject private var desk = RakwaDesk.shared
    @State private var shown: Shown?
    @State private var share: ShareItem?
    @State private var away = false

    private struct Shown: Identifiable { let id: Int }

    var body: some View {
        Group {
            if let place = desk.place { page(place) } else { PageScreen("ركوة ومحبرة") { Loading() } }
        }
        .task { await desk.refresh() }
        .sheet(item: $share) { ActivitySheet(item: $0) }
        .fullScreenCover(item: $shown) { RakwaAlbum(corners: desk.place?.corners ?? [], from: $0.id) }
    }

    private func page(_ p: Place) -> some View {
        GeometryReader { screen in
            let top = screen.safeAreaInsets.top
            ScrollView(showsIndicators: false) {
                VStack(spacing: -28) {
                    front(p, top: top)
                    VStack(alignment: .leading, spacing: 28) {
                        VStack(alignment: .leading, spacing: 17) { first(p) }.padding(.horizontal, 20).readingWidth()
                        corners(p, edge: max(20, (screen.size.width - 740) / 2 + 20))
                        VStack(alignment: .leading, spacing: 28) {
                            section("المواعيد") { timetable(p) }
                            section("الموقع") { location(p) }
                            section("قارئ ركوة") { reader }
                            links(p)
                        }.padding(.horizontal, 20).readingWidth()
                    }
                    .padding(.top, 24).padding(.bottom, 40)
                    .background(TopCorners(radius: 26).fill(Ink.canvas))
                }
            }
            .ignoresSafeArea(edges: .top)
            .overlay(alignment: .top) { bar(p, top: top) }
        }
        .background(Ink.canvas.ignoresSafeArea())
        .navigationBarBackButtonHidden().toolbar(.hidden, for: .navigationBar)
        .accessibilityAction(.escape) { store.pop() }
    }

    /// The way back stays in reach. When the page has moved up the buttons stand on a band of night, never on the words.
    private func bar(_ p: Place, top: CGFloat) -> some View {
        ZStack(alignment: .top) {
            LinearGradient(colors: [Ink.deep, Ink.lagoon], startPoint: .top, endPoint: .bottom)
                .frame(height: top + 56)
                .overlay(alignment: .bottom) { Text("ركوة ومحبرة").font(.titleInk(20)).foregroundColor(.white).padding(.bottom, 13) }
                .opacity(away ? 1 : 0).animation(.easeOut(duration: 0.18), value: away)
                .ignoresSafeArea(edges: .top).allowsHitTesting(false).accessibilityHidden(true)
            HStack {
                RoundButton("arrow.backward", "رجوع", tint: .white, fill: away ? .white.opacity(0.14) : Ink.deep.opacity(0.62)) { store.pop() }
                    .keyboardShortcut(.escape, modifiers: [])
                Spacer()
                RoundButton("square.and.arrow.up", "شارك مكانها", tint: .white, fill: away ? .white.opacity(0.14) : Ink.deep.opacity(0.62)) {
                    share = .text("ركوة ومحبرة، \(p.line)\n\(p.place)\n\(p.map)")
                }
            }.padding(.horizontal, 18).padding(.top, 6)
        }
    }

    private func front(_ p: Place, top: CGFloat) -> some View {
        Button { shown = Shown(id: 0) } label: {
            VStack(alignment: .leading, spacing: 11) {
                Spacer()
                RakwaLogo(height: 46)
                Text(p.line).font(.waqti(16)).foregroundColor(.white.opacity(0.93))
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.bottom, 48).readingWidth()
            .frame(height: 316 + top)
            .background {
                ZStack {
                    RakwaPhoto("hall")
                    LinearGradient(stops: [.init(color: Ink.deep.opacity(0.70), location: 0), .init(color: Ink.deep.opacity(0.12), location: 0.26),
                                           .init(color: Ink.deep.opacity(0.10), location: 0.52), .init(color: Ink.deep.opacity(0.88), location: 0.86),
                                           .init(color: Ink.deep.opacity(0.93), location: 1)], startPoint: .top, endPoint: .bottom)
                }
            }
            .background {
                GeometryReader { box in
                    Color.clear.onChange(of: box.frame(in: .global).maxY < top + 84) { gone in away = gone }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel("ركوة ومحبرة، \(p.line)").accessibilityHint("عرض الصور")
    }

    @ViewBuilder private func first(_ p: Place) -> some View {
        DoorPill(place: p)
        Text(p.about).font(.waqti(17)).foregroundColor(Ink.text).lineSpacing(7).fixedSize(horizontal: false, vertical: true)
        HStack(spacing: 9) {
            ActionButton("الطريق إليها", "mappin.and.ellipse") { go(p.map) }
            ActionButton("اتصل", "phone", tint: .secondary) { go("tel:" + p.phone) }.frame(maxWidth: 136)
        }
        Facts([(p.books > 0 ? ar(p.books) : "آلاف", p.books > 0 ? unit(p.books, "كتب", "كتابًا", "كتاب") + " على رفوفها" : "العناوين على رفوفها"),
               (ar(p.since), "عام الافتتاح"), ("كل يوم", "تستقبل زوّارها")]).tile(Ink.parchment)
    }

    private func corners(_ p: Place, edge: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            Heading("في أرجائها").padding(.horizontal, edge)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(Array(p.corners.enumerated()), id: \.element.id) { i, corner in
                        Button { shown = Shown(id: i) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Spacer()
                                Text(corner.title).font(.titleInk(19)).foregroundColor(.white)
                                Text(corner.line).font(.waqti(13)).foregroundColor(.white.opacity(0.9)).lineLimit(2)
                            }
                            .multilineTextAlignment(.leading).padding(14).frame(width: 252, height: 180, alignment: .leading)
                            .background {
                                ZStack {
                                    RakwaPhoto(corner.photo, small: true)
                                    LinearGradient(stops: [.init(color: .clear, location: 0.38), .init(color: Ink.deep.opacity(0.94), location: 1)], startPoint: .top, endPoint: .bottom)
                                }
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        }
                        .buttonStyle(Pressed()).accessibilityElement(children: .combine)
                    }
                }.padding(.horizontal, edge)
            }.frame(height: 180)
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 13) { Heading(title); content() }
    }

    /// The reader's own day is lit among the others.
    private func timetable(_ p: Place) -> some View {
        let today = Place.weekday(Date())
        return VStack(alignment: .leading, spacing: 2) {
            ForEach(p.timetable) { row in
                let now = row.days.contains(today)
                HStack(spacing: 13) {
                    Image(systemName: row.days == [p.women] ? "person.2" : "clock").font(.system(size: 18)).foregroundColor(now ? Ink.brass : Ink.teal).frame(width: 26)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Place.days(row.days)).font(.waqti(16, bold: true)).foregroundColor(Ink.text)
                        Text(row.time).font(.waqti(15)).foregroundColor(Ink.muted)
                    }.fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    if now {
                        Text("اليوم").font(.waqti(13, bold: true)).foregroundColor(Ink.darkGold)
                            .padding(.horizontal, 11).padding(.vertical, 4).background(Ink.leaf, in: Capsule())
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 11)
                .background(now ? Ink.parchment : .clear, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
                .accessibilityElement(children: .combine)
            }
            if !p.note.isEmpty { Text(p.note).font(.waqti(14)).foregroundColor(Ink.muted).padding(.horizontal, 12).padding(.vertical, 7) }
        }.tile(padding: 8)
    }

    private func location(_ p: Place) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 15) {
                RakwaPhoto("counter", small: true).frame(width: 106, height: 94)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text(p.city).font(.titleInk(20)).foregroundColor(Ink.text)
                    Text(p.place).font(.waqti(16)).foregroundColor(Ink.text)
                    if !p.plus.isEmpty { Text("رمزها في الخرائط \u{2066}\(p.plus)\u{2069}").font(.waqti(13)).foregroundColor(Ink.muted) }
                }.fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 9) {
                ActionButton("افتح الخريطة", "map") { go(p.map) }
                ActionButton("انسخ العنوان", "doc.on.doc", tint: .secondary) {
                    UIPasteboard.general.string = "ركوة ومحبرة، \(p.city)، \(p.place)\n\(p.map)"
                    store.show("نُسخ العنوان")
                }
            }
        }.tile(padding: 14)
    }

    private var reader: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("كتاب يُختم في جلسة").font(.titleInk(20)).foregroundColor(Ink.text)
            Text("يجتمع القرّاء في المقهى يومًا على كتاب واحد، ولا يقومون حتى يختموه. وللنساء لقاء «قارئة ركوة».")
                .font(.waqti(16)).foregroundColor(Ink.text).lineSpacing(5).fixedSize(horizontal: false, vertical: true)
            Button { go(Web.channel) } label: {
                Text("تُعلن اللقاءات في قناة المبادرة").font(.waqti(15, bold: true)).foregroundColor(Ink.brass).frame(minHeight: 40)
            }.buttonStyle(Pressed())
        }.tile(Ink.parchment)
    }

    private func links(_ p: Place) -> some View {
        VStack(spacing: 10) {
            RowAction(icon: "message", title: "راسلها على واتساب") { go("https://wa.me/" + p.phone.filter(\.isNumber)) }
            if !p.film.isEmpty { RowAction(icon: "play.circle", title: "فيلم الافتتاح", detail: "دقيقة واحدة") { go(p.film) } }
            if !p.facebook.isEmpty { RowAction(icon: "person.2.wave.2", title: "صفحتها على فيسبوك") { go(p.facebook) } }
            if !p.instagram.isEmpty { RowAction(icon: "camera", title: "صفحتها على إنستغرام") { go(p.instagram) } }
        }
    }

    private func go(_ address: String) {
        guard let url = URL(string: address) else { return }
        openURL(url) { opened in if !opened { store.show("لا تطبيق على جهازك يفتح هذا") } }
    }
}

/// The pictures in full. The finger turns them.
struct RakwaAlbum: View {
    let corners: [Place.Corner]
    @Environment(\.dismiss) private var dismiss
    @State private var at: Int

    init(corners: [Place.Corner], from: Int) {
        self.corners = corners
        _at = State(initialValue: from.bounded(0...max(0, corners.count - 1)))
    }

    var body: some View {
        ZStack {
            Color(rgb: 0x020D10).ignoresSafeArea()
            Slides(count: corners.count, at: $at) { i in
                RakwaPhoto(corners[i].photo).aspectRatio(16 / 9, contentMode: .fit).frame(maxWidth: .infinity, maxHeight: .infinity)
            }.ignoresSafeArea()
            VStack(spacing: 4) {
                HStack {
                    RoundButton("xmark", "أغلق الصور", tint: .white, fill: .white.opacity(0.15)) { dismiss() }
                    Spacer()
                    Text(verbatim: "\(ar(at + 1)) من \(ar(corners.count))").font(.waqti(15)).foregroundColor(.white.opacity(0.88))
                }.padding(.horizontal, 18).padding(.top, 6)
                Spacer()
                if let corner = corners[safe: at] {
                    Text(corner.title).font(.titleInk(22)).foregroundColor(.white)
                    Text(corner.line).font(.waqti(16)).foregroundColor(.white.opacity(0.88))
                }
                Dots(count: corners.count, at: at).padding(.top, 12).padding(.bottom, 26)
            }.multilineTextAlignment(.center)
        }
        .rtl()
        .accessibilityAction(.escape) { dismiss() }
        .accessibilityAdjustableAction { way in
            at = (at + (way == .increment ? 1 : -1)).bounded(0...max(0, corners.count - 1))
        }
    }
}

/// Where we are among a few pages.
struct Dots: View {
    let count: Int, at: Int
    var body: some View {
        HStack(spacing: 7) {
            ForEach(0..<count, id: \.self) { i in
                Capsule().fill(i == at ? Ink.honey : .white.opacity(0.36)).frame(width: i == at ? 22 : 7, height: 7)
            }
        }
        .animation(.easeInOut(duration: 0.26), value: at).accessibilityHidden(true)
    }
}

/// Pages in the order of Arabic reading: the next one waits on the left. The system's own page view turns them the other way.
struct Slides<Page: View>: View {
    let count: Int
    @Binding var at: Int
    var swipe = true
    @ViewBuilder var page: (Int) -> Page
    @GestureState private var pull: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        GeometryReader { box in
            let w = box.size.width
            ZStack {
                ForEach(max(0, at - 1)..<max(0, min(count, at + 2)), id: \.self) { i in
                    page(i).environment(\.layoutDirection, .rightToLeft)
                        .frame(width: w, height: box.size.height)
                        .offset(x: CGFloat(at - i) * w + held(w))
                        .accessibilityHidden(i != at)
                }
            }
            .frame(width: w, height: box.size.height).clipped().contentShape(Rectangle())
            .simultaneousGesture(DragGesture(minimumDistance: 16).updating($pull) { v, state, _ in
                if abs(v.translation.width) > abs(v.translation.height) { state = v.translation.width }
            }.onEnded { v in
                guard abs(v.translation.width) > abs(v.translation.height) else { return }
                let far = v.predictedEndTranslation.width
                if far > w * 0.36, at < count - 1 { at += 1 } else if far < -w * 0.36, at > 0 { at -= 1 }
            }, including: swipe ? .all : .subviews)
            .animation(still ? nil : .spring(response: 0.42, dampingFraction: 0.9), value: at)
            .animation(still ? nil : .spring(response: 0.36, dampingFraction: 0.9), value: pull == 0)
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    /// The first and the last page give way a little, and no more.
    private func held(_ w: CGFloat) -> CGFloat {
        (at == 0 && pull < 0) || (at == count - 1 && pull > 0) ? pull * 0.22 : pull
    }
}
