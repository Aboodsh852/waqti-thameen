import SwiftUI
import Foundation

struct Welcome: View {
    @State private var opening = true
    var body: some View {
        ZStack {
            Root()
            if opening {
                VStack(spacing:16) {
                    Image("brand.jpg").resizable().frame(width:205,height:205)
                    Text("نقرأ معًا، ونرتقي مع كل صفحة").font(.headline).foregroundStyle(teal)
                    ProgressView().tint(gold)
                }.frame(maxWidth:.infinity,maxHeight:.infinity).background(.white)
                    .transition(.opacity.combined(with:.scale(scale:1.04)))
            }
        }.task {
            try? await Task.sleep(for:.milliseconds(700))
            withAnimation(.easeOut(duration:0.3)){ opening = false }
        }
    }
}

struct CatalogItem: Identifiable {
    let book: Book
    let key: String
    var id: String { book.id }
    static func load() -> [CatalogItem] {
        guard let file = Bundle.main.url(forResource:"catalog",withExtension:"tsv"),
              let text = try? String(contentsOf:file,encoding:.utf8) else { return [] }
        return text.split(separator:"\n").compactMap { line in
            let cells = line.split(separator:"\t",omittingEmptySubsequences:false).map{String($0)}
            guard cells.count==5 else { return nil }
            return CatalogItem(book:Book(id:cells[0],title:cells[1],author:cells[2].isEmpty ? cells[3] : cells[2],topic:cells[3]),key:cells[4])
        }
    }
}
struct ArtCover: View {
    let book: Book
    var tile: Int {
        switch book.subject {
        case "تاريخ","سير الأعلام": return 1
        case "علوم","فلسفة","تكنولوجيا": return 2
        case "علوم البيئة","صحة","قصص الأطفال": return 3
        case "جغرافيا","أدب رحلات": return 4
        case "شعر","علوم اللغة": return 5
        default: return book.id.utf8.reduce(0){($0+Int($1))%6}
        }
    }
    var body: some View {
        ZStack(alignment:.top) {
            ink
            if let img=UIImage(named:"atlas.png")?.cgImage {
                let w=img.width/3, h=img.height/2
                if let cover=img.cropping(to:CGRect(x:(tile%3)*w+2,y:(tile/3)*h+2,width:w-4,height:h-4)){
                    Image(uiImage:UIImage(cgImage:cover)).resizable()
                }
            }
            Text(book.title).font(.headline).lineLimit(3).minimumScaleFactor(0.48).multilineTextAlignment(.center).foregroundStyle(.white).padding(6)
        }
    }
}
struct DigitalEntrance: View {
    @EnvironmentObject var s: Store
    var body: some View {
        NavigationLink { Catalog() } label: {
            HStack {
                Image(systemName:"books.vertical.fill").foregroundStyle(honey).font(.title)
                VStack(alignment:.leading,spacing:6){
                    Text("مكتبة PDF").font(.headline)
                    Text("\(s.index.count) عنوانًا ومجلدًا").font(.caption)
                }
                Spacer()
                Image(systemName:"chevron.forward")
            }.padding().background(LinearGradient(colors:[ink,teal],startPoint:.leading,endPoint:.trailing),in:RoundedRectangle(cornerRadius:18)).foregroundStyle(.white)
        }.buttonStyle(.plain)
    }
}

struct Catalog: View {
    @EnvironmentObject var s: Store
    @State private var q = ""
    @State private var source = 0
    @State private var topic = ""
    @State private var matches: [CatalogItem] = []
    @State private var topics: [String] = []
    var body: some View {
        VStack {
            Picker("المصدر",selection:$source) {
                Text("الكل").tag(0)
                Text("هنداوي").tag(1)
                Text("المجموعات العربية").tag(2)
            }.pickerStyle(.segmented).padding(.horizontal)
            HStack {
                Menu {
                    Button("كل المجالات"){ topic="" }
                    ForEach(topics,id:\.self){ item in Button(item){topic=item} }
                } label: { Label(topic.isEmpty ? "كل المجالات":topic,systemImage:"line.3.horizontal.decrease") }
                Spacer()
                Text("\(matches.count) نتيجة").font(.caption)
            }.padding(.horizontal)
            List(matches) { item in
                NavigationLink { Detail(book:item.book) } label: {
                    HStack {
                        Jacket(book:item.book).frame(width:62)
                        VStack(alignment:.leading,spacing:5) {
                            Text(item.book.title).font(.headline).lineLimit(2)
                            Text(item.book.author).lineLimit(1).font(.footnote)
                            Text(item.book.id.hasPrefix("h") ? "هنداوي" : "المجموعات العربية").font(.caption).foregroundStyle(teal)
                        }
                    }
                }
            }.listStyle(.plain)
        }.navigationTitle("مكتبة PDF")
        .searchable(text:$q,prompt:"ابحث عن كتاب")
        .task(id:"\(source)-\(topic)-\(s.index.count)-\(q)") {
            do { try await Task.sleep(for:.milliseconds(200)) } catch { return }
            let all=s.index, selected=source, field=topic
            let words=q.lowercased().decomposedStringWithCompatibilityMapping
                .replacingOccurrences(of:"[\\p{M}ـ]",with:"",options:.regularExpression)
                .replacingOccurrences(of:"ى",with:"ي").replacingOccurrences(of:"ة",with:"ه").split(separator:" ").map {String($0)}
            let result = await Task.detached(priority:.userInitiated){
                all.filter{ record in
                    (selected==0 || record.id.hasPrefix("h") == (selected==1)) &&
                    (field.isEmpty || field==record.book.topic) &&
                    words.allSatisfy{ record.key.contains($0) }
                }
            }.value
            if !Task.isCancelled {
                matches=result
                if topics.isEmpty {topics=Array(Set(all.compactMap{$0.book.topic})).sorted()}
            }
        }
    }
}
struct Suggestions: View {
    @EnvironmentObject var s: Store
    @State private var picks:[Book]=[]
    @State private var rotation=0
    var last: Book? { s.books.first { $0.id == (s.shelf["last"] as? String) } }
    var body: some View {
        VStack(alignment:.leading,spacing:8){
            HStack {
                Text(last == nil ? "مختارات اليوم" : "اخترنا لك").font(.title3.bold())
                Spacer()
                Button("بدّل الترشيحات"){rotation += 71}
            }
            if let last {Text("بعد قراءتك «"+last.title+"»").font(.footnote).foregroundStyle(teal)}
            ScrollView(.horizontal,showsIndicators:false){
                HStack(alignment:.top,spacing:14) {
                    ForEach(picks) { b in
                        NavigationLink { Detail(book:b) } label: {
                            VStack {
                                Jacket(book:b).frame(width:110,height:165)
                                Text(b.title).font(.caption.bold()).lineLimit(2)
                                Text(b.subject).font(.caption2).foregroundStyle(teal)
                            }.frame(width:110)
                        }.buttonStyle(.plain)
                    }
                }
            }
        }.task(id:"\(s.index.count)-\(last?.id ?? "")-\(rotation)") {
            let all=s.index
            guard !all.isEmpty else { return }
            var values:[Book]=[]
            for k in all.indices {
                let b=all[(k+rotation)%all.count].book
                guard b.id != last?.id, !s.flag("done-"+b.id) else { continue }
                if last==nil || b.subject==last?.subject || b.author==last?.author { values.append(b) }
                if values.count==8 { break }
            }
            picks=values
        }
    }
}

struct PlanDetails: View {
    @EnvironmentObject var s: Store
    var body: some View {
        if let days = s.current["days"] as? [JSON] {
            if let id=s.current["pdf_id"] as? String,let b=s.index.first(where:{$0.id==id})?.book {
                NavigationLink("الكتاب المرتبط بالخطة") { Detail(book:b) }
            }
            DisclosureGroup("جدول الأوراد") {
                ForEach(days.indices,id:\.self){i in
                    let d=days[i]
                    Text("\(d["day"] as? String ?? "")   ·   ص \(d["from"] as? Int ?? 0) – \(d["to"] as? Int ?? 0)")
                }
            }
            Text(s.current["prompt"] as? String ?? "")
        }
    }
}
struct Management: View {
    let chosen: Book?
    @EnvironmentObject var s: Store
    @State private var report: JSON = [:]
    @State private var title = ""
    @State private var author = ""
    @State private var prompt = ""
    @State private var first = "1"
    @State private var last = ""
    @State private var start = Date().addingTimeInterval(86400)
    @State private var parts = 7
    @State private var confirm = false
    @State private var refresh = 0
    @State private var sending = false

    var dateKey: String {
        let f=DateFormatter()
        f.locale=Locale(identifier:"en_US_POSIX")
        f.timeZone=TimeZone(identifier:"Asia/Amman")
        f.dateFormat="yyyy-MM-dd"
        return f.string(from:start)
    }
    func digits(_ v:String)->Int {
        Int(v.compactMap{$0.wholeNumberValue}.map{String($0)}.joined()) ?? 0
    }
    var body: some View {
        Form {
            if let m=report["metrics"] as? JSON {
                Section("إحصائيات المبادرة"){
                    LabeledContent("الحسابات",value:String(m["members"] as? Int ?? 0))
                    LabeledContent("القرّاء النشطون خلال أسبوع",value:String(m["active"] as? Int ?? 0))
                    LabeledContent("الدقائق",value:String(m["minutes"] as? Int ?? 0))
                    LabeledContent("إتمامات الكتب",value:String(m["completed"] as? Int ?? 0))
                    LabeledContent("المشاركات",value:String(m["posts"] as? Int ?? 0))
                    LabeledContent("إجابات اليوم",value:String(m["answers"] as? Int ?? 0))
                }
                Section("الكتاب التالي"){
                    if chosen != nil { Text("سيُربط ملف الكتاب بالخطة").font(.caption) }
                    TextField("العنوان",text:$title)
                    TextField("المؤلف",text:$author)
                    DatePicker("البداية",selection:$start,displayedComponents:.date)
                        .environment(\.timeZone,TimeZone(identifier:"Asia/Amman")!)
                    TextField("أول صفحة",text:$first).keyboardType(.numberPad)
                    TextField("آخر صفحة",text:$last).keyboardType(.numberPad)
                    Stepper("\(parts) أيام",value:$parts,in:1...60)
                    TextField("سؤال المجلس",text:$prompt)
                    Button("اعتماد الخطة"){confirm=true}
                        .disabled(title.isEmpty || author.isEmpty || digits(first)<1 || digits(last)-digits(first)+1<parts || sending)
                }
                if let plans=report["plans"] as? [JSON] {
                    Section("الخطط") {
                        ForEach(plans.indices,id:\.self){i in
                            let p=plans[i]
                            Text(p["title"] as? String ?? "")
                            Text(p["start"] as? String ?? "").font(.caption)
                        }
                    }
                }
            } else { ProgressView("تحميل لوحة الإدارة") }
        }.navigationTitle("إدارة المبادرة")
        .task(id:refresh) {
            guard s.admin else { return }
            do {
                report=try await s.call("admin")
                if refresh==0 { title=chosen?.title ?? "";author=chosen?.author ?? "" }
            } catch { s.message=error.localizedDescription }
        }
        .alert("نشر خطة ثابتة تبدأ في \(dateKey)؟",isPresented:$confirm) {
            Button("نشر") {
                sending=true
                s.perform {
                    defer { sending=false }
                    _ = try await s.call("admin/plan",["title":title,"author":author,"start":dateKey,"first":digits(first),"last":digits(last),"parts":parts,"pdf_id":chosen?.id ?? "","prompt":prompt])
                    refresh += 1
                    await s.refresh()
                    s.message="حُفظت الخطة"
                }
            }
            Button("إلغاء",role:.cancel) {}
        }
    }
}
