import SwiftUI

extension Store {
    func management(_ endpoint: String = "", _ body: JSON? = nil, timeout: TimeInterval = 25) async throws -> JSON {
        #if DEBUG
        if isPreview, admin { return AppSamples.administration(day) }
        #endif
        guard logged, admin else { throw Fault("admin") }
        return try await authorized("admin" + endpoint, body, timeout: timeout)
    }
}

struct AdminView: View {
    @EnvironmentObject private var store: Store
    @State private var result: JSON?
    @State private var busy = false
    @State private var error = ""
    @State private var tab = 0

    var body: some View {
        PageScreen("إدارة المبادرة") {
            RoundButton("arrow.clockwise", "حدّث", tint: .white, fill: .white.opacity(0.14)) {
                Task { await load() }
            }.disabled(busy)
        } content: {
            if store.admin {
                RowAction(icon: "megaphone", title: "رسالة للقرّاء", detail: "اكتب رسالة من إدارة المبادرة") { store.push(.inbox) }
            }
            if !store.admin {
                InlineProblem(Fault("admin").localizedDescription)
            } else {
                ActionButton("اعقد مجلسًا جديدًا", "calendar.badge.plus", tint: .gilded) { store.push(.adminPlan(nil)) }
                Choices(["الأرقام", "المجالس", "البلاغات"], tab) { tab = $0 }
                if !error.isEmpty { Retry(text: error) { Task { await load() } } }
                if let result {
                    if tab == 0 {
                        Metrics(data: result)
                    } else if tab == 1 {
                        plans(result.rows("plans"))
                    } else {
                        let doubted = result.obj("asks").rows("flagged")
                        if result.rows("flags").isEmpty && doubted.isEmpty { Hint("لا بلاغات تنتظرك.") }
                        if !doubted.isEmpty { Heading("أجوبة أبلغ عنها القرّاء") }
                        ForEach(doubted.indices, id: \.self) { i in
                            DoubtedRow(item: doubted[i]) { action in
                                _ = try await store.management("/answer", ["id": doubted[i].str("id"), "action": action])
                                await load()
                            }.id(doubted[i].str("id"))
                        }
                        if !doubted.isEmpty && !result.rows("flags").isEmpty { Heading("مشاركات أبلغ عنها القرّاء") }
                        ForEach(result.rows("flags").indices, id: \.self) { i in
                            let item = result.rows("flags")[i]
                            ReportedRow(item: item) { action in
                                _ = try await store.management("/moderate", ["id": item.str("id"), "action": action])
                                await load()
                            }.id(item.str("id"))
                        }
                    }
                } else if error.isEmpty { Loading("نجمع الأرقام…") }
            }
        }
        .task { await load() }
        .refreshable { await load() }
    }

    @ViewBuilder private func plans(_ list: [JSON]) -> some View {
        if list.isEmpty { Hint("لم يُعقد مجلس بعد.") }
        ForEach(list.indices, id: \.self) { i in
            let plan = list[i]
            let pages = "\(ar(plan.int("first_page"))) – \(ar(plan.int("last_page")))"
            let timing = Day.label(plan.str("start"), format: "d MMMM yyyy") + "  ·  " + ar(plan.int("parts")) + " وِرد"
            RowAction(icon: "book.closed", title: plan.str("title"), detail: "\(timing)\nالصفحات \(pages)") {
                store.push(.manageCouncil(plan.str("id")))
            }.tile()
        }
    }

    private func load() async {
        guard store.admin, !busy else { return }
        busy = true
        error = ""
        defer { busy = false }
        do { result = try await store.management() }
        catch { self.error = problem(error) }
    }
}

private struct Metrics: View {
    let data: JSON
    private let fields = [("members", "حسابات"), ("today", "قرؤوا اليوم"), ("active", "قرؤوا هذا الأسبوع"), ("fresh", "حسابات جديدة هذا الأسبوع"), ("minutes", "دقائق مسجّلة"),
                          ("completed", "كتب خُتمت"), ("books", "كتب فُتحت"), ("answers", "إجابات اليوم"),
                          ("posts", "مشاركات"), ("reports", "بلاغات")]

    var body: some View {
        let metrics = data.obj("metrics")
        let week = data.rows("quiz")
        let maximum = max(1, week.map { $0.int("count") }.max() ?? 1)
        Tiles(least: 131) {
            ForEach(fields.indices, id: \.self) { i in
                VStack(alignment: .leading, spacing: 5) {
                    Text(ar(metrics.str(fields[i].0, "0"))).font(.titleInk(27)).foregroundColor(Ink.teal)
                    Text(fields[i].1).font(.waqti(14)).foregroundColor(Ink.muted)
                }.tile()
            }
        }
        Heading("سؤال اليوم خلال الأسبوع")
        bars(week, maximum)
        if let asks = data["asks"] as? JSON { questions(asks) }
        Hint("الأرقام من آخر مزامنة للحسابات. لا تظهر في هذه الإحصاءات أسماء القرّاء ولا ملاحظاتهم.")
    }

    /// Counts only: the questions themselves are kept with no name and are not shown.
    @ViewBuilder private func questions(_ asks: JSON) -> some View {
        let days = asks.rows("days")
        let today = days.first { $0.str("day") == data.str("today") }?.int("count") ?? 0
        Heading("«اسأل الكتب» خلال الأسبوع")
        Text("\(ar(days.reduce(0) { $0 + $1.int("count") })) من الأسئلة، منها \(ar(today)) اليوم").font(.waqti(15)).foregroundColor(Ink.muted)
        bars(days, max(1, days.map { $0.int("count") }.max() ?? 1))
        VStack(spacing: 8) {
            ForEach([("sure", "أجوبة جازمة"), ("books", "مواضع من الكتب بلا جزم"), ("none", "لم يوجد لها جواب"), ("failed", "تعطّلت")], id: \.0) { key, title in
                HStack {
                    Text(title).font(.waqti(15)).foregroundColor(Ink.muted)
                    Spacer()
                    Text(ar(asks.int(key))).font(.waqti(16, bold: true)).foregroundColor(Ink.teal)
                }.accessibilityElement(children: .combine)
            }
        }.tile()
        Hint("استُهلك \(ar(asks.int("spent")))٪ من حدّ الخادم اليوم. والكلفة التقديرية لهذا الأسبوع \(ar(String(format: "%.2f", Double(asks.int("cents")) / 100).replacingOccurrences(of: ".", with: "٫"))) دولار.")
    }

    // In a stack of its own: two charts of seven rows side by side in one lazy list would share their names, and the second would not be drawn.
    private func bars(_ week: [JSON], _ maximum: Int) -> some View {
        VStack(spacing: 11) {
            ForEach(0..<7, id: \.self) { i in
                let date = Day.shift(data.str("today"), i - 6)
                let count = week.first { $0.str("day") == date }?.int("count") ?? 0
                HStack {
                    Text(Day.label(date, format: "d MMMM")).font(.waqti(14)).foregroundColor(Ink.muted)
                        .frame(minWidth: 104, alignment: .leading)
                    Meter(fraction: Double(count) / Double(maximum), color: Ink.teal, height: 7)
                    Text(ar(count)).font(.waqti(15, bold: true)).foregroundColor(Ink.text)
                }.accessibilityElement(children: .combine)
            }
        }
    }
}

/// An answer that readers reported: it is left as it is, or removed and thought out anew when it is asked again.
struct DoubtedRow: View {
    let item: JSON
    let apply: @MainActor (String) async throws -> Void
    @State private var remove = false
    @State private var show = false
    @State private var busy = false
    @State private var error = ""
    private let why = ["matter": "ليس عن السؤال", "wrong": "خطأ", "improper": "غير لائق", "other": "سبب آخر"]

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(item.str("q")).font(.waqti(15, bold: true)).foregroundColor(Ink.teal)
            Text(item.str("lead")).font(.waqti(16)).lineSpacing(5).lineLimit(8).foregroundColor(Ink.text)
            Text("البلاغات  ·  \(ar(item.int("flags")))  ·  " + item.str("reasons").split(separator: ",").compactMap { why[String($0)] }.joined(separator: "، "))
                .font(.waqti(14)).foregroundColor(Ink.brass)
            HStack {
                ActionButton("سليم", "checkmark", tint: .secondary) { remove = false; show = true }
                ActionButton("أزله", "trash", tint: .danger) { remove = true; show = true }
            }.disabled(busy)
            InlineProblem(error)
        }
        .tile()
        .confirmationDialog(remove ? "إزالة هذا الجواب، ليُبحث عنه من جديد إن سُئل؟" : "إبقاء الجواب وإغلاق البلاغ؟", isPresented: $show, titleVisibility: .visible) {
            Button("تأكيد", role: remove ? .destructive : nil) {
                busy = true
                error = ""
                Task {
                    defer { busy = false }
                    do { try await apply(remove ? "remove" : "keep") } catch { self.error = problem(error) }
                }
            }
            Button("إلغاء", role: .cancel) {}
        }
    }
}

struct ReportedRow: View {
    let item: JSON
    let apply: @MainActor (String) async throws -> Void
    @State private var show = false
    @State private var remove = false
    @State private var stop = false
    @State private var busy = false
    @State private var error = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(item.str("name").or(item.str("title"))).font(.waqti(15, bold: true)).foregroundColor(Ink.teal)
            Text(item.str("body")).font(.waqti(16)).lineSpacing(5).foregroundColor(Ink.text)
            Text("البلاغات  ·  \(ar(item.int("flags")))").font(.waqti(14)).foregroundColor(Ink.brass)
            HStack {
                ActionButton("أبقِها", "checkmark", tint: .secondary) { remove = false; stop = false; show = true }
                ActionButton("احذفها", "trash", tint: .danger) { remove = true; stop = false; show = true }
            }.disabled(busy)
            Button("احذفها وأوقف كاتبها عن الكتابة") { remove = true; stop = true; show = true }
                .font(.waqti(14, bold: true)).foregroundColor(Ink.brass).disabled(busy)
            InlineProblem(error)
        }
        .tile()
        .confirmationDialog(stop ? "حذف المشاركة وإيقاف كاتبها؟" : remove ? "حذف هذه المشاركة؟" : "إبقاء المشاركة وإغلاق البلاغات؟",
                            isPresented: $show, titleVisibility: .visible) {
            Button("تأكيد", role: remove ? .destructive : nil) {
                busy = true
                error = ""
                Task {
                    defer { busy = false }
                    do { try await apply(stop ? "mute" : remove ? "remove" : "keep") }
                    catch { self.error = problem(error) }
                }
            }
            Button("إلغاء", role: .cancel) {}
        }
    }
}
