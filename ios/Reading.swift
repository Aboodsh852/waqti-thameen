import SwiftUI
import PDFKit

struct PDFCanvas: UIViewRepresentable {
    let document: PDFDocument
    let page: Int
    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.displayMode = .singlePage
        view.document = document
        view.autoScales = true
        return view
    }
    func updateUIView(_ view: PDFView, context: Context) {
        if let p = document.page(at:page), view.currentPage != p { view.go(to:p) }
    }
}
struct Reader: View {
    @EnvironmentObject var s: Store
    @Environment(\.scenePhase) var phase
    @Environment(\.dismiss) var dismiss
    let book: Book
    @State private var pdf: PDFDocument?
    @State private var pages: [String] = []
    @State private var position = 0
    @State private var error = ""
    var count: Int { pdf?.pageCount ?? pages.count }
    var body: some View {
        let night = s.num("paper")==2
        VStack(spacing: 10) {
            if !error.isEmpty { Text(error) }
            else if count == 0 {
                VStack(spacing:24) {
                    Jacket(book:book).frame(width:125)
                    ProgressView("نجهّز صفحتك")
                    Button("إلغاء") { dismiss() }
                }
            }
            else {
                ProgressView(value: Double(position+1)/Double(count))
                if let pdf { PDFCanvas(document:pdf,page:position) }
                else if pages.indices.contains(position) {
                    ScrollView {
                        Text(pages[position]).textSelection(.enabled)
                            .font(.system(size: CGFloat(s.num("font",24)),design:.serif))
                            .lineSpacing(12).padding(22)
                    }.id(position)
                }
                HStack {
                    Button("السابق") { position -= 1 }.disabled(position==0)
                    Spacer()
                    Text("\(position+1) / \(count)")
                    Spacer()
                    if position+1<count {
                        Button("التالي") { position += 1 }
                    } else {
                        Button("أتممت") { s.set("done-"+book.id,true); dismiss() }
                    }
                }.padding()
            }
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
        .foregroundStyle(night ? Color.white : ink)
        .background(night ? ink : s.num("paper")==1 ? honey.opacity(0.28) : Color.white)
        .navigationTitle(book.title).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Menu {
                Button("فاصل هنا") { s.set("mark-"+book.id,position) }
                let mark = s.num("mark-"+book.id,-1)
                if (0..<count).contains(mark) { Button("إلى الفاصل") { position = mark } }
                Button("تكبير النص") { s.set("font",min(36,s.num("font",24)+2)) }
                Button("تصغير النص") { s.set("font",max(18,s.num("font",24)-2)) }
                Button("تغيير لون الورق") { s.set("paper",(s.num("paper")+1)%3) }
            } label: { Image(systemName:"textformat.size") }
        }
        .task {
            do {
                if let text = book.pages { pages = text }
                else {
                    let path = try s.localFile(book.id)
                    if book.pdf && !FileManager.default.fileExists(atPath:path.path) {
                        guard let url = book.pdfURL else { throw Issue("مصدر غير متاح") }
                        let (tmp,_) = try await URLSession.shared.download(from:url)
                        guard PDFDocument(url:tmp) != nil else { throw Issue("ملف غير صالح") }
                        try FileManager.default.moveItem(at:tmp,to:path)
                    }
                    if book.id.hasPrefix("txt-") {
                        let text = try String(contentsOf:path,encoding:.utf8)
                        var i = text.startIndex
                        var chunks: [String] = []
                        while i < text.endIndex {
                            let j = text.index(i,offsetBy:1100,limitedBy:text.endIndex) ?? text.endIndex
                            chunks.append(String(text[i..<j]))
                            i = j
                        }
                        pages = chunks
                    } else { pdf = PDFDocument(url:path) }
                }
                guard count > 0 else { throw Issue("لا توجد صفحات") }
                position = min(count-1,max(0,s.num("pos-"+book.id)))
                s.set("last",book.id,book:book)
                let previous = (s.shelf["recent"] as? String ?? "").split(separator:",").map { String($0) }.filter { $0 != book.id }
                s.set("recent",([book.id]+previous.prefix(9)).joined(separator:","))
                s.set("total-"+book.id,count)
            } catch { self.error = "تعذّر فتح الكتاب. تحقّق من الاتصال أو استورد الملف على هذا الجهاز." }
        }
        .onChange(of:position) { _, value in s.set("pos-"+book.id,value) }
        .task(id:phase) {
            guard phase == .active else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for:.seconds(60)) } catch { break }
                if count>0 { s.set(s.day(),s.num(s.day())+1) }
            }
        }
    }
}

struct Reviews: View {
    @EnvironmentObject var s: Store
    let book: Book?
    @State private var posts: [JSON] = []
    @State private var draft = ""
    @State private var stars = 0
    @State private var refresh = 0
    var body: some View {
        VStack(alignment:.leading,spacing:15) {
            Text("تجارب القرّاء").font(.title2.bold())
            if s.token.isEmpty { Text("سجّل الدخول من حسابي للمشاركة والاطّلاع على الآراء.") }
            else {
                if let book {
                    TextField("رأيك في الكتاب",text:$draft,axis:.vertical).textFieldStyle(.roundedBorder)
                    Stepper("تقييمي  \(stars) / ٥",value:$stars,in:0...5)
                    Button("نشر للمجتمع باسمي") {
                        s.perform {
                            _ = try await s.call("posts",["book":book.id,"title":book.title,"body":draft,"stars":stars])
                            draft = ""
                            stars = 0
                            refresh += 1
                        }
                    }.disabled(!(3...600).contains(draft.count))
                }
                if posts.isEmpty { Text("لا توجد مشاركات معروضة حاليًا").foregroundStyle(.secondary) }
                ForEach(posts.indices,id:\.self) { index in
                    let item = posts[index]
                    let mine = item["mine"] as? Int == 1
                    Divider()
                    Text((item["name"] as? String ?? "")+"  ·  "+(item["title"] as? String ?? "")).bold()
                    Text(String(repeating:"★",count:max(0,min(5,item["stars"] as? Int ?? 0)))).foregroundStyle(gold)
                    Text(item["body"] as? String ?? "")
                    Button(mine ? "حذف مشاركتي" : "إخفاء وإبلاغ") {
                        s.perform {
                            _ = try await s.call(mine ? "remove":"report",["id":item["id"] as? String ?? ""])
                            refresh += 1
                        }
                    }.font(.caption)
                }
            }
        }.task(id:refresh) {
            guard !s.token.isEmpty else { return }
            do {
                let path = "posts"+(book.map{"?book="+$0.id} ?? "")
                posts = try await s.call(path)["items"] as? [JSON] ?? []
            } catch { s.message = error.localizedDescription }
        }
    }
}
struct Quiz: View {
    @EnvironmentObject var s: Store
    @State private var quiz: JSON = [:]
    var body: some View {
        List {
            Section("تحدّي الساعة") {
                let minutes = (0...6).reduce(0) { $0+s.num(s.day(-$1)) }
                ProgressView(value:min(Double(minutes)/60,1))
                Text(minutes>=60 ? "نلت وسام ساعة بين الكتب" : "\(minutes) من ٦٠ دقيقة في ٧ أيام")
                Stepper("هدفي اليومي  \(s.num("goal",20)) دقيقة",value: Binding(get:{s.num("goal",20)},set:{s.set("goal",$0)}),in:5...120,step:5)
            }
            Section("مسابقة اليوم") {
                if s.token.isEmpty { Text("سجّل الدخول للمشاركة من حسابي") }
                else if let question = quiz["question"] as? String, let options = quiz["options"] as? [String] {
                    Text(question).bold()
                    Text("محاولة واحدة. يظهر اسم الفائز في الترتيب.").font(.caption)
                    if let correct = quiz["correct"] as? Int, options.indices.contains(correct) {
                        Text((quiz["score"] as? Int ?? 0)>0 ? "أحسنت، عشر نقاط!" : "الإجابة الصحيحة هي "+options[correct])
                    } else {
                        ForEach(options.indices,id:\.self) { index in
                            Button(options[index]) {
                                s.perform {
                                    quiz = try await s.call("quiz",["day":quiz["day"] as? String ?? "","answer":index])
                                }
                            }
                        }
                    }
                }
            }
            if let board = quiz["board"] as? [JSON] {
                Section("الترتيب خلال ٧ أيام") {
                    ForEach(board.indices,id:\.self) { i in
                        Text((board[i]["name"] as? String ?? "")+"  ·  "+String(board[i]["points"] as? Int ?? 0))
                    }
                }
            }
        }.navigationTitle("التحديات").task {
            guard !s.token.isEmpty else { return }
            do { quiz = try await s.call("quiz") } catch { s.message = error.localizedDescription }
        }
    }
}
struct Profile: View {
    @EnvironmentObject var s: Store
    @State private var name = ""
    @State private var id = ""
    @State private var password = ""
    @State private var register = true
    @State private var phone = false
    @State private var deleting = false
    @State private var submitting = false
    var body: some View {
        Form {
            if s.token.isEmpty {
                Picker("الحساب",selection:$register) {
                    Text("حساب جديد").tag(true)
                    Text("دخول").tag(false)
                }.pickerStyle(.segmented)
                Picker("الطريقة",selection:$phone) {
                    Text("بريد إلكتروني").tag(false)
                    Text("رقم الهاتف").tag(true)
                }.pickerStyle(.segmented)
                if register { TextField("الاسم الظاهر",text:$name) }
                TextField(phone ? "رقم دولي +962" : "البريد الإلكتروني",text:$id)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(phone ? .phonePad : .emailAddress)
                SecureField("كلمة المرور، ١٢ حرفًا على الأقل",text:$password)
                Text("الدخول بكلمة مرور دون توثيق ملكية الهاتف أو البريد. الاستعادة غير متاحة حاليًا. مكتبة الضيف منفصلة.").font(.caption)
                Button(register ? "إنشاء حساب" : "تسجيل الدخول") {
                    submitting = true
                    s.perform {
                        defer { submitting = false }
                        let session = try await s.call(register ? "register" : "login",["identifier":id,"name":name,"password":password])
                        try s.change(session)
                        await s.checkRole()
                        password = ""
                        await s.sync()
                    }
                }.disabled(id.isEmpty || password.count < 12 || submitting || (register && name.count < 2))
            } else {
                Text(s.account["name"] as? String ?? "قارئ")
                if s.admin { NavigationLink("لوحة إدارة المبادرة") { Management(chosen:nil) } }
                Button("مزامنة الآن") { Task { await s.sync() } }
                if s.conflict {
                    Button("تجاهل التغييرات المحلية وتحميل نسخة الخادم",role:.destructive) { Task { await s.sync(discard:true) } }
                }
                Button("تسجيل الخروج") {
                    s.perform {
                        await s.sync()
                        _ = try? await s.call("logout",[:])
                        try s.change([:])
                    }
                }
                if !s.admin { Button("حذف حسابي",role:.destructive) { deleting = true } }
            }
            Text("تُزامَن بيانات المكتبة والفوائد مع الحساب في Cloudflare. الملفات الشخصية تبقى على الجهاز.")
        }.navigationTitle("حسابي")
        .alert("حذف الحساب نهائيًا مع المكتبة والمشاركات؟",isPresented:$deleting) {
            SecureField("كلمة المرور",text:$password)
            Button("حذف",role:.destructive) {
                s.perform {
                    _ = try await s.call("delete",["password":password])
                    UserDefaults.standard.removeObject(forKey:s.key)
                    try? FileManager.default.removeItem(at:URL.documentsDirectory.appending(path:s.owner,directoryHint:.isDirectory))
                    try s.change([:])
                }
            }
            Button("إلغاء",role:.cancel) { password = "" }
        }
    }
}
