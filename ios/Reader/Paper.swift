import Foundation

struct PaperStyle: Hashable, Sendable, Identifiable {
    let name: String
    let background: UInt
    let ink: UInt
    let muted: UInt
    let lead: UInt
    let quote: UInt
    let speech: UInt
    let dark: Bool
    var id: String { name }

    init(_ name: String, _ background: UInt, _ ink: UInt, _ muted: UInt, _ lead: UInt,
         _ quote: UInt, _ speech: UInt, _ dark: Bool) {
        self.name = name
        self.background = background
        self.ink = ink
        self.muted = muted
        self.lead = lead
        self.quote = quote
        self.speech = speech
        self.dark = dark
    }

    static let all: [PaperStyle] = [
        PaperStyle("أبيض", 0xFFFFFF, 0x14262A, 0x546D72, 0x0B6A86, 0x146B3A, 0x8A2B22, false),
        PaperStyle("ورق", 0xFAF1DC, 0x33271A, 0x796348, 0x1B6070, 0x3D6420, 0x8C3420, false),
        PaperStyle("سحاب", 0xE4EBEA, 0x1B2F33, 0x496468, 0x0E6077, 0x1D6442, 0x823028, false),
        PaperStyle("ليل", 0x0A2126, 0xD9E5E1, 0x8AA5A6, 0x7CCBD8, 0x9AD3A6, 0xEBB09F, true),
        PaperStyle("عتمة", 0x000000, 0xB6C0BD, 0x879590, 0x68AEBB, 0x83B78E, 0xCB9687, true)
    ]
}

struct ReadingPaper: Hashable, Sendable {
    static let names = ["عثمان طه", "نسخ", "شهرزاد", "بلكس"]
    static let fonts = ["KFGQPCUthmanTahaNaskh", "NotoNaskhArabic-Regular", "ScheherazadeNew-Regular", "IBMPlexSansArabic-Regular"]
    static let presets: [(String, [Int])] = [
        ("كلاسيكي", [1, 0, 21, 20, 24, 1]),
        ("مسائي", [3, 1, 22, 19, 22, 0]),
        ("خط كبير", [0, 0, 29, 18, 16, 0]),
        ("دراسة", [2, 3, 18, 18, 17, 1])
    ]
    static let keys = ["paper", "type", "size", "tall", "side", "even"]
    static let bounds = [0...4, 0...3, 15...40, 15...26, 12...44, 0...1]

    let tone: Int
    let face: Int
    let size: Int
    let tall: Int
    let margin: Int
    let justified: Bool
    let mode: Int
    let pdfMode: Int
    let vowels: Bool
    let frame: Bool
    let sound: Bool
    let ruler: Bool
    let time: Bool
    let ask: Bool
    let warmth: Int
    let light: Int
    let rate: Int

    var style: PaperStyle { PaperStyle.all[tone] }
    var fontName: String { ReadingPaper.fonts[face] }
    var pointSize: Int { size + (face == 2 ? 3 : 0) }
    var values: [Int] { [tone, face, size, tall, margin, justified ? 1 : 0] }
    var savedValue: String { values.map { String($0) }.joined(separator: ",") }

    static func valid(_ values: [Int]) -> Bool {
        values.count == bounds.count && values.indices.allSatisfy { bounds[$0].contains(values[$0]) }
    }

    init(_ data: JSON) {
        tone = data.int("paper", 1).bounded(0...4)
        face = data.int("type").bounded(0...3)
        size = data.int("size", 21).bounded(15...40)
        tall = data.int("tall", 20).bounded(15...26)
        margin = data.int("side", 24).bounded(12...44)
        justified = data.int("even", 1) == 1
        mode = data.int("mode").bounded(0...2)
        pdfMode = data.int("pdfmode").bounded(0...1)
        vowels = data.int("vowels", 1) == 1
        frame = data.int("frame", 1) == 1
        sound = data.int("rustle", 1) == 1
        ruler = data.int("ruler") == 1
        time = data.int("showtime", 1) == 1
        ask = data.int("askCorner") == 1
        warmth = data.int("warm").bounded(0...100)
        light = data.int("light", -1).bounded(-1...100)
        rate = data.int("rate", 4).bounded(0...14)
    }
}

extension Store {
    var paper: ReadingPaper { ReadingPaper(data) }
    var myPaper: [Int] { data.str("myPaper").split(separator: ",").compactMap { Int($0) } }

    func applyPaper(_ values: [Int]) {
        guard ReadingPaper.valid(values) else { return }
        edit { shelf in
            for (key, value) in zip(ReadingPaper.keys, values) { shelf[key] = value }
        }
    }

    func toggleNight() {
        let style = paper
        edit { shelf in
            if style.style.dark { shelf["paper"] = shelf.int("dayPaper", 1).bounded(0...2) }
            else {
                shelf["dayPaper"] = style.tone
                shelf["paper"] = 3
            }
        }
    }
}
