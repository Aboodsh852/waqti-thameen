import SwiftUI
import PDFKit
import UniformTypeIdentifiers

@main struct WaqtiApp: App {
    @StateObject private var store = Store()
    var body: some Scene {
        WindowGroup {
            Welcome().environmentObject(store)
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "ar"))
                .tint(teal)
                .preferredColorScheme(.light)
                .task { await store.refresh() }
                .alert("وقتي ثمين", isPresented: Binding(get: { !store.message.isEmpty }, set: { if !$0 { store.message = "" } })) {
                    Button("حسنًا") { store.message = "" }
                } message: { Text(store.message) }
        }
    }
}

struct Root: View {
    @EnvironmentObject var s: Store
    @State private var tab = 0
    var body: some View {
        TabView(selection: $tab) {
            NavigationStack { Today(tab: $tab) }.tabItem { Label("الرئيسية", systemImage: "house") }.tag(0)
            NavigationStack { Shelf() }.tabItem { Label("المكتبة", systemImage: "books.vertical") }.tag(1)
            NavigationStack {
                ScrollView { VStack(alignment: .leading, spacing: 20) {
                    Monthly()
                    Reviews(book: nil)
                }.padding() }.navigationTitle("مجلس القرّاء")
            }.tabItem { Label("المجتمع", systemImage: "person.3") }.tag(2)
            NavigationStack { Quiz() }.tabItem { Label("التحديات", systemImage: "trophy") }.tag(3)
            NavigationStack { Profile() }.tabItem { Label("حسابي", systemImage: "person") }.tag(4)
        }.id(s.owner)
    }
}

struct Jacket: View {
    let book: Book
    var body: some View {
        Group {
            if let i = ["train","letters","olive"].firstIndex(of: book.id),
               let image = UIImage(named:"jackets.png")?.cgImage,
               let cover = image.cropping(to: CGRect(x: i*image.width/3+3, y: 0, width: image.width/3-6, height: image.height)) {
                Image(uiImage: UIImage(cgImage: cover)).resizable()
            } else {
                ArtCover(book:book)
            }
        }.aspectRatio(0.67, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 9)).shadow(radius: 3, y: 2)
    }
}
struct Monthly: View {
    @EnvironmentObject var s: Store
    var body: some View {
        if let book = s.selected {
            NavigationLink { Detail(book: book) } label: {
                HStack(spacing: 16) {
                    Jacket(book: book).frame(width: 56)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("كتاب الشهر  ·  "+s.period).font(.caption).foregroundStyle(teal)
                        Text(book.title).font(.headline)
                        Text(book.author).font(.subheadline)
                    }
                    Spacer()
                    Image(systemName: "chevron.forward")
                }.padding().background(teal.opacity(0.08), in: RoundedRectangle(cornerRadius: 18))
            }.buttonStyle(.plain)
        }
    }
}
struct Today: View {
    @EnvironmentObject var s: Store
    @Binding var tab: Int
    @State private var timer = false
    @State private var about = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Button { about = true } label: { Image("brand.jpg").resizable().frame(width: 82, height: 82) }
                    Text("أهلًا، " + (s.account["name"] as? String ?? "يا قارئ")).font(.title3.bold())
                    Spacer()
                    Button { tab = 1 } label: { Image(systemName: "magnifyingglass").font(.title2) }
                }
                VStack(alignment: .leading, spacing: 12) {
                    Text("وِرد اليوم").font(.title2.bold())
                    Text("\(s.num(s.day())) من \(s.num("goal",20)) دقيقة")
                    ProgressView(value: min(1,Double(s.num(s.day())) / Double(max(1,s.num("goal",20))))).tint(honey)
                    Button("ابدأ جلسة") { timer = true }.buttonStyle(.borderedProminent).tint(honey).foregroundStyle(ink)
                }.foregroundStyle(.white).frame(maxWidth: 153, alignment: .leading).padding()
                .frame(maxWidth: .infinity, minHeight: 181, alignment: .leading)
                .background { Image("hero.png").resizable() }.clipShape(RoundedRectangle(cornerRadius: 23))
                HStack {
                    Label("\((0...6).reduce(0){$0 + s.num(s.day(-$1))}) د في أسبوع",systemImage: "clock")
                    Spacer()
                    Label("\(s.books.filter{s.flag("done-"+$0.id)}.count) كتب مكتملة",systemImage: "checkmark.seal")
                }.foregroundStyle(teal).font(.subheadline.bold())
                if let last = s.books.first(where: { $0.id == (s.shelf["last"] as? String) }) {
                    NavigationLink("تابع القراءة  ·  "+last.title) { Detail(book: last) }
                }
                Text("قراءات قصيرة").font(.title3.bold())
                HStack(alignment: .top, spacing: 14) {
                    ForEach(Array(s.catalog.prefix(3))) { b in
                        NavigationLink { Detail(book: b) } label: {
                            VStack {
                                Jacket(book: b)
                                Text(b.title).font(.footnote.bold()).lineLimit(1).minimumScaleFactor(0.7)
                            }
                        }.buttonStyle(.plain)
                    }
                }
                DigitalEntrance()
                Suggestions()
                Text("من المبادرة").font(.title3.bold())
                Monthly()
                if let next=s.current["next"] as? JSON {
                    Text("القراءة التالية  ·  "+(next["title"] as? String ?? "")+"  ·  "+(next["start"] as? String ?? "")).foregroundStyle(teal).font(.footnote)
                }
            }.padding(.horizontal,18).padding(.bottom,12).foregroundStyle(ink)
        }
        .sheet(isPresented: $timer) { Session() }
        .sheet(isPresented: $about) {
            VStack(spacing: 16) {
                Image("brand.jpg").resizable().frame(width: 190,height: 190)
                Text("قراءة جماعية بدأت عام ٢٠٢٠ بالتعاون مع ركوة ومحبرة، برعاية جمعية الارتقاء الخيرية في إربد. نتشارك أوراد الكتاب وفوائده، ويختار كل قارئ مساره الخاص.")
                Text("نسخة تجريبية مستقلة").font(.caption)
                Link("قناة وقتي ثمين",destination: URL(string:"https://t.me/Waqti_th")!)
            }.padding()
        }
    }
}
struct Session: View {
    @EnvironmentObject var s: Store
    @Environment(\.dismiss) var dismiss
    @State private var start = Date()
    @State private var manual = false
    @State private var minutes = 15
    var body: some View {
        VStack(spacing: 22) {
            Text("جلسة قراءة حرّة").font(.title.bold())
            Toggle("تسجيل يدوي",isOn: $manual)
            if manual { Stepper("\(minutes) دقيقة",value: $minutes,in: 1...180) }
            else { Text(start,style: .timer).monospacedDigit().font(.largeTitle) }
            Button("حفظ الدقائق المكتملة") {
                let m = manual ? minutes : max(0,Int(Date().timeIntervalSince(start)/60))
                guard m > 0 else { return }
                s.set(s.day(), s.num(s.day()) + min(m,180))
                dismiss()
            }.buttonStyle(.borderedProminent)
            Button("إلغاء") { dismiss() }
        }.padding().presentationDetents([.medium])
    }
}
struct Shelf: View {
    @EnvironmentObject var s: Store
    @State private var text = ""
    @State private var results: [Book] = []
    @State private var saved = false
    @State private var importing = false
    var body: some View {
        List {
            DigitalEntrance()
            Toggle("المحفوظة فقط",isOn: $saved)
            Button("استيراد PDF أو TXT") { importing = true }
            if !text.isEmpty {
                Button("البحث في Open Library") {
                    s.perform {
                        var url = URLComponents(string:"https://openlibrary.org/search.json")!
                        url.queryItems = [URLQueryItem(name:"q",value:text),URLQueryItem(name:"limit",value:"25"),URLQueryItem(name:"fields",value:"key,title,author_name")]
                        guard let address = url.url else { return }
                        let (data,_) = try await URLSession.shared.data(from: address)
                        let obj = try JSONSerialization.jsonObject(with: data) as? JSON
                        results = (obj?["docs"] as? [JSON] ?? []).compactMap { j in
                            guard let path = j["key"] as? String,let key = path.split(separator:"/").last,let title = j["title"] as? String else { return nil }
                            return Book(id:"ol-"+String(key),title:String(title.prefix(150)),author:(j["author_name"] as? [String])?.first ?? "Open Library",url:"https://openlibrary.org"+path)
                        }
                    }
                }
            }
            Section("كتبك") {
                ForEach(s.books.filter { (!saved || s.flag("saved-"+$0.id)) && (text.isEmpty || ($0.title+$0.author).localizedCaseInsensitiveContains(text)) }) { b in
                    NavigationLink { Detail(book:b) } label: {
                        HStack { Jacket(book:b).frame(width:51); Text(b.title); Spacer(); if s.flag("saved-"+b.id) { Image(systemName:"bookmark.fill") } }
                    }
                }
            }
            if !results.isEmpty && !text.isEmpty {
                Section("بيانات من الفهرس") {
                    ForEach(results) { b in NavigationLink(b.title) { Detail(book:b) } }
                }
            }
        }.searchable(text:$text,prompt:"عنوان أو مؤلف").navigationTitle("مكتبتي")
        .fileImporter(isPresented:$importing,allowedContentTypes:[.pdf,.plainText]) { result in
            s.perform {
                let url = try result.get()
                guard url.startAccessingSecurityScopedResource() else { throw Issue("تعذّر الوصول") }
                defer { url.stopAccessingSecurityScopedResource() }
                let isPDF = url.pathExtension.lowercased() == "pdf"
                let size = try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0
                guard size > 0, size <= (isPDF ? 60_000_000 : 3_000_000) else { throw Issue("حجم الملف غير مدعوم") }
                let b = Book(id:(isPDF ? "pdf-" : "txt-")+UUID().uuidString,title:url.deletingPathExtension().lastPathComponent,author:"من جهازي")
                try FileManager.default.copyItem(at:url,to:s.localFile(b.id))
                s.set("saved-"+b.id,true,book:b)
            }
        }
    }
}
struct Detail: View {
    @EnvironmentObject var s: Store
    let book: Book
    @State private var note = ""
    var body: some View {
        ScrollView {
            VStack(spacing:16) {
                Jacket(book:book).frame(width:126)
                Text(book.title).font(.title.bold())
                Text(book.author)
                Button(s.flag("saved-"+book.id) ? "إزالة من المحفوظة" : "حفظ في مكتبتي") {
                    s.set("saved-"+book.id,!s.flag("saved-"+book.id),book:book)
                }
                if book.pages != nil || book.pdf || book.local {
                    NavigationLink("افتح الكتاب") { Reader(book:book) }.buttonStyle(.borderedProminent)
                    if book.pdf && s.admin { NavigationLink("جدولة هذا الكتاب") { Management(chosen:book) } }
                } else if book.id.hasPrefix("club-") {
                    if s.selected?.id == book.id {
                        PlanDetails()
                        let key = "part-"+book.id
                        Stepper("أورادي  \(s.num(key)) من \(s.parts)",value: Binding(get:{s.num(key)},set:{s.set(key,$0)}),in:0...max(1,s.parts))
                    }
                    Link("قناة المبادرة",destination:URL(string:"https://t.me/Waqti_th")!)
                } else if let link = book.url,let url = URL(string:link),url.scheme=="https",["books.google.com","openlibrary.org"].contains(url.host ?? "") {
                    Link("الكتاب في الفهرس",destination:url)
                }
                Toggle("أتممت الكتاب",isOn:Binding(get:{s.flag("done-"+book.id)},set:{s.set("done-"+book.id,$0,book:book)}))
                TextField("فائدة خاصة",text:$note,axis:.vertical).textFieldStyle(.roundedBorder)
                Button("حفظ الفائدة") { s.set("note-"+book.id,String(note.prefix(2500)),book:book) }
                if !book.local { Reviews(book:book) }
            }.padding()
        }.onAppear { note = s.shelf["note-"+book.id] as? String ?? "" }
    }
}
