import SwiftUI

/// The answers of the tools: the Quran, the hadith, the men, the words, the estates and the open page. Every text in them is copied, and its source stands with it.
struct ToldAnswer: View {
    let response: StudyReply
    let visit: (Citation) -> Void
    @State private var showsOther = false

    /// what is said when a tool finds nothing on the page
    static let missing = ["words": "لا كلمة غريبة في هذه الصفحة", "hadith": "لا حديث في هذه الصفحة", "people": "لا نعرف أحدًا من المذكورين هنا"]
    private static let tints = [Color.adaptive(0x0B5C65, 0x79CFD6), Color.adaptive(0xD9AE45, 0xF3DDA0), Color.adaptive(0x1F8791, 0x4FA3AC),
                                Color.adaptive(0xA97C1C, 0xD9AE45), Color.adaptive(0x6FB4BA, 0xA9DDE1), Color.adaptive(0xE9CF8A, 0xB98F37)]

    private var sure: Bool { response.level == "sure" }
    private var heading: String {
        if response.split { return "اختلف فيه العلماء" }
        switch response.kind {
        case "quran": return "من المصحف وتفاسيره"
        case "hadith": return response.hadith.isEmpty ? "أحاديث الصفحة" : "معنى الحديث"
        case "saying": return response.points.contains { $0.kind == "grade" } ? "ما قاله أهل الحديث" : (response.saying.isEmpty && !sure ? "مواضع قريبة من بحثك" : "من قائلها؟")
        case "people": return "ترجمته"
        case "words": return "معناها"
        case "summary": return "زبدة الصفحة بلفظها"
        case "explain": return "شرحها من الكتب"
        case "page": return "الجواب في صفحتك"
        case "compare": return "بين هذه الصفحة وغيرها"
        default: return "جواب مسألتك"
        }
    }
    private var booksTitle: String {
        ["words": "في المعاجم الأخرى", "people": "في كتب التراجم", "quran": "من التفاسير", "hadith": "من الشروح"][response.kind] ?? "من كتب أخرى"
    }
    private var pledge: String {
        (response.kind == "kin" ? "الحكم محسوب من درجات القرابة والرضاع، لا رأي فيه للذكاء الاصطناعي." : response.kind == "heirs" ? "القسمة حساب من قواعد الفرائض، لا رأي فيه للذكاء الاصطناعي." : response.kind == "quran" && response.points.isEmpty && response.verses.isEmpty ? "عدد من المصحف نفسه." : "النصوص منقولة من مصادرها بلفظها.") + (response.free ? " ولم يُخصم هذا من أسئلتك." : "")
    }
    private func points(_ kind: String) -> [StudyPoint] { response.points.filter { $0.kind == kind } }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let division = response.division { estate(division) } else { opening }
            ForEach(["line", "word", "person", "hadith"], id: \.self) { part("", points($0)) }
            part("معاني الكلمات", points("words"))
            ForEach(points("rest").map(\.text).unique(), id: \.self) { title in part(title.or("تتمة الجواب"), points("rest").filter { $0.text == title }) }
            part("الدليل", points("proof"))
            part("يخالف ما في الصفحة", points("against"))
            part("على ما في الصفحة أو يزيده", points("with"))
            part("أحكام العلماء عليه", points("grade"))
            part("مواضع وروده", points("place"))
            part("عند المذاهب", points("school"))
            part(booksTitle, points("book"))
            part("", points("other"))
            part("للاستئناس: من الفتاوى المعاصرة", points("fatwa"))
            HStack(spacing: 10) {
                Image(systemName: "checkmark.seal").foregroundColor(Ink.teal)
                Text(pledge).font(.waqti(13)).foregroundColor(Ink.muted)
                Spacer(minLength: 0)
            }.tile(Ink.mist, radius: 18, padding: 12)
            if response.kind == "heirs" { Hint("راجع المحكمة أو أهل العلم قبل القسمة: قد يكون في الورثة أو الديون أو الوصايا ما لم يُذكر هنا.") }
        }
    }

    @ViewBuilder private var opening: some View {
        ForEach(response.verses.indices, id: \.self) { VerseCard(verse: response.verses[$0]) }
        if !response.hadith.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text.book(response.hadith).font(.manuscript(22)).lineSpacing(8).foregroundColor(Ink.text).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                if !response.grade.isEmpty { VerdictMark(text: response.grade) }
            }.frame(maxWidth: .infinity, alignment: .leading).tile(Ink.parchment, radius: 22, padding: 16)
        }
        if !response.saying.isEmpty {
            Text.book("«\(response.saying)»").font(.manuscript(22)).lineSpacing(7).foregroundColor(Ink.text).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity).tile(Ink.parchment, radius: 22, padding: 16)
        }
        if let own = response.own {
            VStack(alignment: .leading, spacing: 9) {
                Heading("قول هذه الصفحة")
                if !response.issue.isEmpty { Text(response.issue).font(.waqti(14)).foregroundColor(Ink.muted) }
                CitationRow(cite: own, visit: visit)
            }
        }
        if !response.lead.isEmpty { lead }
    }

    private var lead: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 9) {
                Image(systemName: sure && !response.split ? "checkmark" : "book").font(.footnote.bold())
                    .foregroundColor(sure ? Color(rgb: 0x3A2903) : Ink.teal).frame(width: 27, height: 27)
                    .background(sure ? Ink.gold : Ink.mist, in: Circle())
                Text(heading).font(.waqti(15, bold: true)).foregroundColor(sure ? Ink.brass : Ink.teal)
            }
            if !response.beyond.isEmpty { Text(response.beyond).font(.waqti(14)).foregroundColor(Ink.muted) }
            if !(response.word + response.name).isEmpty { Text(response.word.or(response.name)).font(.titleInk(26)).foregroundColor(Ink.text) }
            if !response.years.isEmpty { Text(response.years).font(.waqti(14, bold: true)).foregroundColor(Ink.brass) }
            Text.book(response.lead).font(.manuscript(22)).foregroundColor(Ink.text).lineSpacing(8).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            if !response.note.isEmpty { Text(response.note).font(.waqti(14)).foregroundColor(Ink.muted) }
            if let from = response.from {
                Button { visit(from) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(from.title).font(.waqti(14, bold: true)).foregroundColor(Ink.text)
                            if !from.house.isEmpty { Text(from.house.held).font(.waqti(13)).foregroundColor(Ink.brass) }
                            if !from.via.isEmpty { Text("عن " + from.via).font(.waqti(13)).foregroundColor(Ink.muted) }
                        }.multilineTextAlignment(.leading)
                        Spacer(minLength: 6)
                        if from.opens {
                            Text(from.here ? "في صفحتك" : from.inLibrary ? "افتح الكتاب" : "المصدر").font(.waqti(13, bold: true)).foregroundColor(Ink.teal)
                            Image(systemName: "chevron.forward").font(.caption).foregroundColor(Ink.teal)
                        }
                    }.contentShape(Rectangle()).frame(minHeight: 40)
                }.disabled(!from.opens)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tile(Ink.parchment, radius: 26, padding: 18)
        .overlay(RoundedRectangle(cornerRadius: 26).stroke(sure ? Ink.gold : Color.clear, lineWidth: 1.2))
    }

    @ViewBuilder private func part(_ title: String, _ list: [StudyPoint]) -> some View {
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                if !title.isEmpty { Heading(title) }
                ForEach(list.indices, id: \.self) { i in
                    let item = list[i]
                    if !item.text.isEmpty && item.text != title {
                        HStack(spacing: 9) {
                            Text(item.text).font(.waqti(item.kind == "word" || item.kind == "person" ? 18 : 15, bold: true)).foregroundColor(Ink.teal)
                            if !item.verdict.isEmpty { VerdictMark(text: item.verdict) }
                        }.padding(.top, 4)
                    }
                    if !item.note.isEmpty { Text(item.note).font(.waqti(14)).foregroundColor(Ink.muted) }
                    ForEach(item.sources.indices, id: \.self) { j in CitationRow(cite: item.sources[j], visit: visit) }
                }
            }
        }
    }

    // MARK: the estate

    @ViewBuilder private func estate(_ division: StudyDivision) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("قسمة التركة").font(.waqti(15, bold: true)).foregroundColor(Ink.brass)
            if !response.sum.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(response.sum).font(.waqti(30, bold: true)).foregroundColor(Ink.text)
                    Text(response.unit).font(.waqti(15)).foregroundColor(Ink.muted)
                }
            }
            if division.total > 0 { Text("أصل المسألة \(ar(division.total))").font(.waqti(14)).foregroundColor(Ink.muted) }
            if division.heirs.isEmpty { Text(response.lead).font(.waqti(17)).foregroundColor(Ink.text) }
            shares(division)
            if !response.note.isEmpty { Text(response.note).font(.waqti(14)).foregroundColor(Ink.muted) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tile(Ink.parchment, radius: 26, padding: 18)
        .overlay(RoundedRectangle(cornerRadius: 26).stroke(Ink.gold, lineWidth: 1.2))
        if !division.barred.isEmpty || !response.womb.isEmpty {
            VStack(alignment: .leading, spacing: 7) {
                Heading("من لا يرث هنا")
                ForEach(division.barred, id: \.self) { Text($0).font(.waqti(15)).foregroundColor(Ink.text) }
                if !response.womb.isEmpty {
                    Text(response.womb.joined(separator: "، ") + ": من ذوي الأرحام أو الأصهار، فلا نصيب لهم مع هؤلاء الورثة.").font(.waqti(15)).foregroundColor(Ink.muted)
                }
            }
        }
        if !response.notes.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Heading("انتبه")
                ForEach(response.notes, id: \.self) { Text($0).font(.waqti(15)).foregroundColor(Ink.muted) }
            }
        }
        if let other = response.other {
            VStack(alignment: .leading, spacing: 12) {
                Button { withAnimation(.easeInOut(duration: 0.22)) { showsOther.toggle() } } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("وفيها قول آخر").font(.waqti(13)).foregroundColor(Ink.muted)
                            Text(other.name).font(.waqti(16, bold: true)).foregroundColor(Ink.teal).multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 6)
                        Image(systemName: "chevron.down").font(.caption).rotationEffect(.degrees(showsOther ? 180 : 0)).foregroundColor(Ink.teal)
                    }.contentShape(Rectangle())
                }.accessibilityHint(showsOther ? "أخفِ القسمة الأخرى" : "اعرض القسمة الأخرى")
                if showsOther {
                    shares(other)
                    ForEach(other.barred, id: \.self) { Text($0).font(.waqti(14)).foregroundColor(Ink.muted) }
                }
            }.tile(Ink.card, radius: 22, padding: 16)
        }
        if !response.verses.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Heading("من القرآن")
                ForEach(response.verses.indices, id: \.self) { VerseCard(verse: response.verses[$0]) }
            }
        }
    }

    @ViewBuilder private func shares(_ division: StudyDivision) -> some View {
        let whole = division.heirs.reduce(0) { $0 + $1.percent }
        if whole > 1 {
            GeometryReader { space in
                HStack(spacing: 2) {
                    ForEach(division.heirs.indices, id: \.self) { i in
                        Self.tints[i % Self.tints.count].frame(width: max(0, (space.size.width - 2 * CGFloat(division.heirs.count - 1)) * division.heirs[i].percent / whole))
                    }
                }
            }.frame(height: 15).clipShape(Capsule()).accessibilityHidden(true)
        }
        ForEach(division.heirs.indices, id: \.self) { i in
            let heir = division.heirs[i]
            HStack(alignment: .top, spacing: 11) {
                Circle().fill(Self.tints[i % Self.tints.count]).frame(width: 11, height: 11).padding(.top, 8)
                VStack(alignment: .leading, spacing: 2) {
                    Text(heir.count > 1 ? "\(heir.who) (\(ar(heir.count)))" : heir.who).font(.waqti(17, bold: true)).foregroundColor(Ink.text)
                    Text(heir.why.or(heir.share)).font(.waqti(14)).foregroundColor(Ink.muted)
                    if heir.count > 1, !heir.moneyEach.isEmpty { Text("لكل واحد \(heir.moneyEach) \(response.unit)").font(.waqti(14)).foregroundColor(Ink.brass) }
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    if !heir.money.isEmpty { Text("\u{200F}\(heir.money) \(response.unit)").font(.waqti(17, bold: true)).foregroundColor(Ink.text) }
                    if division.total > 0 { Text("\u{200F}\(ar(heir.parts)) من \(ar(division.total))").font(.waqti(13)).foregroundColor(Ink.muted) }
                    if heir.percent > 0 { Text(percent(heir.percent)).font(.waqti(13)).foregroundColor(Ink.muted) }
                }
            }.accessibilityElement(children: .combine)
        }
    }

    private func percent(_ value: Double) -> String {
        let text = value.truncatingRemainder(dividingBy: 1) < 0.005 ? String(format: "%.0f", value) : String(format: "%.2f", value)
        // a line that begins with a number takes the direction of the number: the mark at its head keeps it Arabic
        return "\u{200F}" + ar(text).replacingOccurrences(of: ".", with: "٫") + "\u{200F}٪"
    }
}

/// A verse as the mushaf draws it. Its number stands under it in the face of the app: the Hafs face turns the digits of its rosette about.
private struct VerseCard: View {
    let verse: StudyVerse
    var body: some View {
        VStack(spacing: 10) {
            Text(verse.text).font(.mushaf(25)).lineSpacing(13).foregroundColor(Ink.text)
                .multilineTextAlignment(.center).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            Text("سورة \(verse.name)، الآية \(ar(verse.number))").font(.waqti(13, bold: true)).foregroundColor(Ink.brass)
        }.frame(maxWidth: .infinity).tile(Ink.parchment, radius: 22, padding: 18)
    }
}

/// A verdict on a hadith: its colour follows its meaning, and its words say it as well.
private struct VerdictMark: View {
    let text: String
    private var weak: Bool { text.range(of: "ضعيف|موضوع|منكر|باطل|لا أصل|واه", options: .regularExpression) != nil }
    var body: some View {
        let tint = weak ? Ink.error : Ink.teal
        Text(text.trimmingCharacters(in: CharacterSet(charactersIn: ". "))).font(.waqti(13, bold: true)).foregroundColor(tint)
            .padding(.horizontal, 11).padding(.vertical, 5).background(tint.opacity(0.11), in: Capsule())
    }
}

/// The estate by numbers: who is alive among the heirs, and how many. Nothing is typed but the amount, and nothing is taken from the reader's questions.
struct EstateSheet: View {
    struct Kin: Identifiable {
        let key: String
        let name: String
        let most: Int
        var id: String { key }
    }
    static let near = [
        Kin(key: "husband", name: "الزوج", most: 1),
        Kin(key: "wife", name: "الزوجة", most: 4),
        Kin(key: "son:1", name: "ابن", most: 30),
        Kin(key: "dau:1", name: "بنت", most: 30),
        Kin(key: "dad:1", name: "الأب", most: 1),
        Kin(key: "mom:m", name: "الأم", most: 1)
    ]
    static let further = [
        Kin(key: "son:2", name: "ابن الابن", most: 30),
        Kin(key: "dau:2", name: "بنت الابن", most: 30),
        Kin(key: "dad:2", name: "الجد أبو الأب", most: 1),
        Kin(key: "mom:mm", name: "الجدة أم الأم", most: 1),
        Kin(key: "mom:fm", name: "الجدة أم الأب", most: 1),
        Kin(key: "bro:full", name: "أخ شقيق", most: 30),
        Kin(key: "sis:full", name: "أخت شقيقة", most: 30),
        Kin(key: "bro:pat", name: "أخ لأب", most: 30),
        Kin(key: "sis:pat", name: "أخت لأب", most: 30),
        Kin(key: "bro:mat", name: "أخ لأم", most: 30),
        Kin(key: "sis:mat", name: "أخت لأم", most: 30),
        Kin(key: "neph:full:1", name: "ابن أخ شقيق", most: 30),
        Kin(key: "neph:pat:1", name: "ابن أخ لأب", most: 30),
        Kin(key: "unc:1:full:0", name: "عم شقيق", most: 30),
        Kin(key: "unc:1:pat:0", name: "عم لأب", most: 30),
        Kin(key: "unc:1:full:1", name: "ابن عم شقيق", most: 30)
    ]
    @Environment(\.dismiss) private var dismiss
    let ask: (StudyPrompt) -> Void
    @State private var heirs: [String: Int] = [:]
    @State private var more = false
    @State private var sum = ""
    @State private var unit = "دينار"

    /// Arabic digits and separators are read as they are written
    static func number(_ text: String) -> Double {
        let plain = text.map { c -> Character in
            if c == "٫" { return "." }
            if let n = c.wholeNumberValue { return Character(String(n)) }
            return c
        }
        return Double(String(plain.filter { $0.isASCII && ($0.isNumber || $0 == ".") })) ?? 0
    }
    static func prompt(heirs: [String: Int], sum: String, unit: String) -> StudyPrompt {
        let named = (near + further).filter { (heirs[$0.key] ?? 0) > 0 }
        let names = named.map { k in (heirs[k.key] ?? 0) > 1 ? "\(k.name) (\(ar(heirs[k.key] ?? 0)))" : k.name }.joined(separator: "، ")
        var prompt = StudyPrompt(text: "قسمة تركة: \(names)", mode: .heirs)
        prompt.heirs = heirs.filter { $0.value > 0 }
        prompt.sum = number(sum) > 0 ? number(sum) : nil
        prompt.unit = unit
        return prompt
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Hint("حدّد من بقي حيًّا من الورثة يوم الوفاة. القسمة حساب، ولا تُخصم من أسئلتك.")
                    ForEach(Self.near) { row($0) }
                    if more { ForEach(Self.further) { row($0) } }
                    else { ActionButton("الجد والجدة والإخوة والأعمام", "chevron.down", tint: .secondary) { more = true } }
                    TextField("مقدار التركة (اختياري)", text: $sum).keyboardType(.decimalPad).font(.waqti(17)).tile(Ink.mist, radius: 16, padding: 14)
                    Picker("العملة", selection: $unit) { ForEach(["دينار", "ريال", "جنيه", "درهم", "دولار"], id: \.self) { Text($0) } }.pickerStyle(.segmented)
                    ActionButton("اقسم التركة", "divide") { dismiss(); ask(Self.prompt(heirs: heirs, sum: sum, unit: unit)) }
                        .disabled(!heirs.values.contains { $0 > 0 }).accessibilityIdentifier("estate.ask")
                    Hint("تُقسم التركة بعد قضاء الديون وتنفيذ الوصية من الثلث.")
                }.padding(20)
            }
            .background(Ink.canvas).navigationTitle("قسمة تركة").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } } }
        }.rtl()
    }

    private func row(_ kin: Kin) -> some View {
        let count = heirs[kin.key] ?? 0
        return Stepper(value: Binding(get: { count }, set: { value in
            heirs[kin.key] = value
            // a husband and a wife are never heirs of one estate
            if value > 0 && kin.key == "husband" { heirs["wife"] = 0 }
            if value > 0 && kin.key == "wife" { heirs["husband"] = 0 }
        }), in: 0...kin.most) {
            HStack {
                Text(kin.name).font(.waqti(17, bold: count > 0)).foregroundColor(count > 0 ? Ink.text : Ink.muted)
                Spacer()
                Text(ar(count)).font(.waqti(18, bold: true)).foregroundColor(count > 0 ? Ink.teal : Ink.muted)
            }
        }.accessibilityIdentifier("estate." + kin.key)
    }
}
