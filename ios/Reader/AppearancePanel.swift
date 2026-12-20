import SwiftUI

struct AppearancePanel: View {
    @EnvironmentObject private var store: Store
    @ObservedObject var reader: ReaderModel
    @State private var tab = 0
    private var paper: ReadingPaper { store.paper }
    private var pdf: Bool { reader.book.pdf }
    private var labels: [String] { pdf ? ["المظهر", "القراءة", "الإضاءة"] : ["المظهر", "الخط", "القراءة", "الإضاءة"] }

    var body: some View {
        Panel("مظهر الصفحة") {
            Choices(labels, tab) { tab = $0 }
            if !pdf && tab < 2 { preview }
            if tab == 0 { appearance }
            else if !pdf && tab == 1 { typography }
            else if tab == labels.count - 2 { reading }
            else { illumination }
            if !pdf && tab < 2 { memory }
            ActionButton("متابعة القراءة", "book") { reader.panel = nil; reader.chrome = false }
        }
    }

    private var preview: some View {
        let body = reader.leaf?.paragraphs.filter { !$0.heading && !$0.footnote } ?? []
        let sample = body.first { $0.text.count >= 66 }?.text ?? body.first?.text ?? "اختر ما يريح عينك، وتابع القراءة."
        let palette = paper.style
        return VStack(spacing: 6) {
            HStack {
                Rectangle().frame(height: 0.5)
                Text("معاينة").font(.waqti(12, bold: true)).layoutPriority(1)
                Rectangle().frame(height: 0.5)
            }.foregroundColor(Color(rgb: palette.muted))
            Text(sample)
                .font(.custom(paper.fontName, size: CGFloat(paper.pointSize)))
                .lineSpacing(CGFloat(paper.pointSize) * max(0, CGFloat(paper.tall) / 10 - 1.5))
                .lineLimit(paper.size > 27 ? 2 : 3)
                .foregroundColor(Color(rgb: palette.ink))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, CGFloat(paper.margin)).padding(.vertical, 12)
        .background(Color(rgb: palette.background), in: RoundedRectangle(cornerRadius: 19))
        .overlay(RoundedRectangle(cornerRadius: 19).stroke(Color(rgb: palette.muted).opacity(0.27)))
    }

    @ViewBuilder private var appearance: some View {
        if !pdf {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 129), spacing: 10)], spacing: 10) {
                ForEach(ReadingPaper.presets.indices, id: \.self) { i in
                    let preset = ReadingPaper.presets[i]
                    let selected = paper.values == preset.1
                    let style = PaperStyle.all[preset.1[0]]
                    Button { store.applyPaper(preset.1) } label: {
                        HStack(spacing: 9) {
                            Text("أب").font(.custom(ReadingPaper.fonts[preset.1[1]], size: 22))
                            Text(preset.0).font(.waqti(14, bold: true))
                            Spacer(minLength: 0)
                            if selected { Image(systemName: "checkmark.circle.fill").font(.caption) }
                        }
                        .foregroundColor(Color(rgb: style.ink))
                        .padding(.horizontal, 12).frame(minHeight: 51)
                        .background(Color(rgb: style.background), in: RoundedRectangle(cornerRadius: 17))
                        .overlay(RoundedRectangle(cornerRadius: 17).stroke(selected ? Ink.gold : Ink.faint, lineWidth: selected ? 2 : 1))
                    }.buttonStyle(Pressed()).accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
        Heading(pdf ? "إضاءة الملف" : "لون الورق")
        if pdf {
            Choices(["نهاري", "ليلي"], paper.style.dark ? 1 : 0) { store.set("paper", $0 == 1 ? 3 : 0) }
        } else {
            HStack(spacing: 7) {
                ForEach(PaperStyle.all.indices, id: \.self) { i in
                    let style = PaperStyle.all[i]
                    Button { store.set("paper", i) } label: {
                        VStack(spacing: 6) {
                            Text("نص").font(.manuscript(18))
                                .foregroundColor(Color(rgb: style.ink)).frame(maxWidth: .infinity, minHeight: 56)
                                .background(Color(rgb: style.background), in: RoundedRectangle(cornerRadius: 13))
                                .overlay(RoundedRectangle(cornerRadius: 13).stroke(i == paper.tone ? Ink.gold : Ink.faint,
                                                                              lineWidth: i == paper.tone ? 2 : 1))
                            Text(style.name).font(.waqti(12, bold: i == paper.tone))
                                .foregroundColor(i == paper.tone ? Ink.teal : Ink.muted).lineLimit(1).minimumScaleFactor(0.58)
                        }
                    }.buttonStyle(Pressed()).accessibilityAddTraits(i == paper.tone ? .isSelected : [])
                }
            }
        }
    }

    @ViewBuilder private var typography: some View {
        NumberSetting(title: "حجم الخط", value: paper.size, bounds: 15...40) { store.set("size", $0) }
        Text("الخط").font(.waqti(15, bold: true))
        Choices(ReadingPaper.names, paper.face) { store.set("type", $0) }
        NumberSetting(title: "تباعد الأسطر", value: paper.tall, bounds: 15...26) { store.set("tall", $0) }
        NumberSetting(title: "الهامش", value: paper.margin, bounds: 12...44) { store.set("side", $0) }
        option("محاذاة السطور من الجهتين", key: "even", active: paper.justified)
    }

    @ViewBuilder private var reading: some View {
        if pdf {
            Choices(["كتاب يُقلَّب", "صفحة تُكبَّر"], paper.pdfMode) { store.set("pdfmode", $0) }
        } else {
            Choices(["كتاب يُقلَّب", "صفحة صفحة", "نص متصل"], paper.mode) { store.set("mode", $0) }
            if reader.book.shamela > 0 { option("إظهار التشكيل", key: "vowels", active: paper.vowels) }
            option("زرّ اسأل في هامش الكتاب", key: "askCorner", active: paper.ask)
            if paper.mode == 0 { option("إطار الصفحة وترويساتها", key: "frame", active: paper.frame) }
        }
        if (pdf ? paper.pdfMode : paper.mode) == 0 { option("صوت الورق عند التقليب", key: "rustle", active: paper.sound) }
        option("مسطرة تركيز", key: "ruler", active: paper.ruler)
        option("إظهار وقت الجلسة", key: "showtime", active: paper.time)
        if !pdf {
            NumberSetting(title: "سرعة التمرير", value: paper.rate + 1, bounds: 1...15) { store.set("rate", $0 - 1) }
            ActionButton("مرّر النص تلقائيًا", "play.circle", tint: .secondary) {
                store.set("mode", 2)
                reader.panel = nil
                reader.chrome = false
                reader.automatic = true
            }
        }
        Hint("المس وسط الصفحة لإظهار الأدوات. استخدم سهمَي التنقّل للانتقال بين الصفحات، أو اسحب من اليسار إلى اليمين للتقدّم.")
    }

    @ViewBuilder private var illumination: some View {
        Toggle("إضاءة خاصة بالقراءة", isOn: Binding(get: { paper.light >= 0 }, set: { store.set("light", $0 ? 45 : -1) }))
        if paper.light >= 0 {
            Slider(value: Binding(get: { Double(max(1, paper.light)) }, set: { store.set("light", Int($0.rounded())) }),
                   in: 1...100, step: 1).accessibilityLabel("إضاءة القراءة")
            Hint("تعود الإضاءة السابقة عند الخروج من القارئ أو الانتقال إلى تطبيق آخر.")
        }
        Heading("دفء الشاشة")
        Slider(value: Binding(get: { Double(paper.warmth) }, set: { store.set("warm", Int($0.rounded())) }),
               in: 0...100, step: 1).tint(Ink.gold).accessibilityLabel("دفء الشاشة")
    }

    private var memory: some View {
        let saved = store.myPaper
        let valid = ReadingPaper.valid(saved)
        let current = saved == paper.values
        return HStack {
            ActionButton(current ? "مظهري محفوظ" : "احفظ مظهري", "bookmark", tint: .secondary) {
                store.set("myPaper", paper.savedValue)
            }.disabled(current)
            if valid && !current {
                ActionButton("استعده", "arrow.uturn.backward", tint: .secondary) { store.applyPaper(saved) }
            }
        }
    }

    private func option(_ title: String, key: String, active: Bool) -> some View {
        Toggle(title, isOn: Binding(get: { active }, set: { store.set(key, $0 ? 1 : 0) }))
            .font(.waqti(15)).frame(minHeight: 42)
    }
}
