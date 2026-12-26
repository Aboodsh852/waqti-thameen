import SwiftUI

struct ManualTime: View {
    @EnvironmentObject private var store: Store
    var book: Book?
    var done: () -> Void
    @State private var value = ""
    var body: some View {
        Panel("سجّل وقتًا مضى") {
            Text(book?.title ?? "قرأت بعيدًا عن التطبيق؟ أضف الدقائق إلى يومك.")
                .font(.waqti()).foregroundColor(Ink.muted)
            TextField("عدد الدقائق", text: $value).keyboardType(.numberPad).field()
            Choices(["١٠ دقائق", "ربع ساعة", "نصف ساعة", "ساعة"], [10, 15, 30, 60].firstIndex(of: value.number ?? 0) ?? -1) { i in
                value = ar([10, 15, 30, 60][i])
            }
            ActionButton("أضف إلى يومي", "plus") {
                guard let minutes = value.number, (1...300).contains(minutes) else { return }
                store.log(minutes, book: book)
                done()
            }.disabled(!(1...300).contains(value.number ?? 0))
        }
    }
}

struct GoalForm: View {
    @EnvironmentObject private var store: Store
    var done: () -> Void
    @State private var minutes = 20.0
    var body: some View {
        Panel("وِردي اليومي") {
            HStack {
                Text("أريد أن أقرأ").font(.waqti(16))
                Spacer()
                Text("\(ar(Int(minutes))) دقيقة").font(.titleInk(26)).foregroundColor(Ink.brass)
            }
            Slider(value: $minutes, in: 5...180, step: 5).accessibilityLabel("هدف القراءة بالدقائق")
            HStack {
                Text("٥ دقائق")
                Spacer()
                Text("٣ ساعات")
            }.font(.waqti(13)).foregroundColor(Ink.muted)
            Choices(["١٠ د", "٢٠ د", "٣٠ د", "٤٥ د", "ساعة"], [10, 20, 30, 45, 60].firstIndex(of: Int(minutes)) ?? -1) {
                minutes = Double([10, 20, 30, 45, 60][$0])
            }
            Text("نحو \(ar(Int(minutes) * 365 / 60)) ساعة في السنة، تكفي \(booksCounted(max(1, Int(minutes) * 365 / Pick.minutes(pages: 250)))) من ٢٥٠ صفحة")
                .font(.waqti(15)).foregroundColor(Ink.muted).fixedSize(horizontal: false, vertical: true)
            ActionButton("احفظ هدفي", "checkmark") {
                store.set("goal", Int(minutes))
                store.flush()
                done()
            }
        }.onAppear { minutes = Double(store.goal) }
    }
}

struct PaperBookForm: View {
    @EnvironmentObject private var store: Store
    var done: (Book) -> Void
    @State private var title = ""
    @State private var author = ""
    @State private var pages = ""
    private var valid: Bool {
        !title.trimmed.isEmpty && (pages.isEmpty || (1...1_000_000).contains(pages.number ?? 0))
    }

    var body: some View {
        Panel("أضف كتابًا ورقيًا") {
            TextField("عنوان الكتاب", text: $title).field()
            TextField("المؤلّف", text: $author).field()
            TextField("عدد الصفحات، إن عرفت", text: $pages).keyboardType(.numberPad).field()
            Hint("اختر الكتاب في ساعة القراءة، ثم سجّل الصفحة التي وصلت إليها في نهاية الجلسة.", icon: "book")
            ActionButton("أضف إلى رفّي", "plus") {
                guard valid else { return }
                done(store.paperBook(title: title, author: author, pages: pages.number ?? 0))
            }.disabled(!valid)
        }
    }
}

struct PaperProgressForm: View {
    @EnvironmentObject private var store: Store
    let book: Book
    var allowSkip = false
    let done: () -> Void
    @State private var value = ""
    private var maximum: Int { book.length > 0 ? book.length : 1_000_000 }

    var body: some View {
        Panel("أين وصلت؟") {
            Text(book.title).font(.titleInk(20))
            if store.progress(book) > 0 {
                Text("آخر موضع محفوظ في الصفحة \(ar(store.position(book) + 1))").font(.waqti(14)).foregroundColor(Ink.muted)
            }
            TextField(book.length > 0 ? "الصفحة من \(ar(book.length))" : "رقم الصفحة", text: $value)
                .keyboardType(.numberPad).field()
            ActionButton("احفظ التقدّم", "bookmark") {
                guard let n = value.number, (1...maximum).contains(n) else { return }
                store.reach(book, page: n)
                done()
            }.disabled(!(1...maximum).contains(value.number ?? 0))
            if allowSkip { ActionButton("لا أذكر الصفحة", tint: .secondary, action: done) }
        }
    }
}

struct PlanForm: View {
    @EnvironmentObject private var store: Store
    let book: Book
    let total: Int
    let done: () -> Void
    @State private var days = 14.0
    var body: some View {
        Panel("خطة الختم") {
            Text(book.shortTitle).font(.titleInk(21))
            let count = max(0, total - store.position(book) - 1)
            let perDay = max(1, Int(ceil(Double(count) / max(1, days))))
            Facts([(ar(Int(days)), unit(Int(days), "أيام", "يومًا", "يوم")), (ar(perDay), unit(perDay, "صفحات يوميًا", "صفحة يوميًا")), (Day.label(Day.shift(store.day, Int(days) - 1)), "موعد الختم")])
                .tile(Ink.parchment)
            Slider(value: $days, in: 1...365, step: 1).accessibilityLabel("مدة الخطة بالأيام")
            Choices(["أسبوع", "أسبوعان", "شهر", "٣ أشهر", "عام"], [7, 14, 30, 90, 365].firstIndex(of: Int(days)) ?? -1) { i in
                days = Double([7, 14, 30, 90, 365][i])
            }
            Hint("يتغيّر هدف كل يوم بحسب الصفحات المتبقية ووقت الختم الذي حدّدته.")
            ActionButton("احفظ الخطة", "calendar") {
                store.setPlan(book, days: Int(days), count: total)
                done()
            }.disabled(total <= 0)
            if store.plan(book) != nil {
                ActionButton("ألغِ الخطة", tint: .danger) { store.removePlan(book); done() }
            }
        }.onAppear { days = Double((store.plan(book)?.days ?? 14).bounded(1...365)) }
    }
}

struct RackForm: View {
    @EnvironmentObject private var store: Store
    let book: Book
    let done: () -> Void
    @State private var name = ""
    var body: some View {
        Panel("رتّب كتابك") {
            Text(book.shortTitle).font(.titleInk(21))
            ForEach(store.racks) { rack in
                let on = rack.books.contains(book.id)
                RowAction(icon: on ? "checkmark.circle.fill" : "circle", title: rack.name, detail: rack.books.isEmpty ? "فارغ" : booksNamed(rack.books.count)) {
                    store.toggleRack(rack.name, book: book)
                }
            }
            TextField("اسم رفّ جديد", text: $name).field()
            ActionButton("أنشئ الرفّ وأضف الكتاب", "plus", tint: .secondary) {
                store.toggleRack(name, book: book)
                name = ""
            }.disabled(name.trimmed.isEmpty || store.racks.count >= 30 || store.racks.contains { $0.name == name.trimmed })
            ActionButton("تم", "checkmark", action: done)
        }
    }
}
