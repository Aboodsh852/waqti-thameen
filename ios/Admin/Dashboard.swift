import SwiftUI

extension Store {
    func management(_ endpoint: String = "", _ body: JSON? = nil, timeout: TimeInterval = 25) async throws -> JSON {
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
                        if result.rows("flags").isEmpty { Hint("لا بلاغات تنتظرك.") }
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
    private let fields = [("members", "حسابات"), ("active", "قرؤوا هذا الأسبوع"), ("minutes", "دقائق مسجّلة"),
                          ("completed", "كتب خُتمت"), ("books", "كتب فُتحت"), ("answers", "إجابات اليوم"),
                          ("posts", "مشاركات"), ("reports", "بلاغات")]

    var body: some View {
        let metrics = data.obj("metrics")
        let week = data.rows("quiz")
        let maximum = max(1, week.map { $0.int("count") }.max() ?? 1)
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 131), spacing: 10)], spacing: 10) {
            ForEach(fields.indices, id: \.self) { i in
                VStack(alignment: .leading, spacing: 5) {
                    Text(ar(metrics.str(fields[i].0, "0"))).font(.titleInk(27)).foregroundColor(Ink.teal)
                    Text(fields[i].1).font(.waqti(14)).foregroundColor(Ink.muted)
                }.tile()
            }
        }
        Heading("سؤال اليوم خلال الأسبوع")
        ForEach(0..<7, id: \.self) { i in
            let date = Day.shift(data.str("today"), i - 6)
            let count = week.first { $0.str("day") == date }?.int("count") ?? 0
            HStack {
                Text(Day.label(date, format: "d MMM")).font(.waqti(14)).foregroundColor(Ink.muted)
                    .frame(minWidth: 68, alignment: .leading)
                Meter(fraction: Double(count) / Double(maximum), color: Ink.teal, height: 7)
                Text(ar(count)).font(.waqti(15, bold: true)).foregroundColor(Ink.text)
            }.accessibilityElement(children: .combine)
        }
        Hint("الأرقام من آخر مزامنة للحسابات. لا تظهر في هذه الإحصاءات أسماء القرّاء ولا ملاحظاتهم.")
    }
}

struct ReportedRow: View {
    let item: JSON
    let apply: @MainActor (String) async throws -> Void
    @State private var show = false
    @State private var remove = false
    @State private var busy = false
    @State private var error = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(item.str("name").or(item.str("title"))).font(.waqti(15, bold: true)).foregroundColor(Ink.teal)
            Text(item.str("body")).font(.waqti(16)).lineSpacing(5).foregroundColor(Ink.text)
            Text("البلاغات  ·  \(ar(item.int("flags")))").font(.waqti(14)).foregroundColor(Ink.brass)
            HStack {
                ActionButton("أبقِها", "checkmark", tint: .secondary) { remove = false; show = true }
                ActionButton("احذفها", "trash", tint: .danger) { remove = true; show = true }
            }.disabled(busy)
            InlineProblem(error)
        }
        .tile()
        .confirmationDialog(remove ? "حذف هذه المشاركة؟" : "إبقاء المشاركة وإغلاق البلاغات؟",
                            isPresented: $show, titleVisibility: .visible) {
            Button("تأكيد", role: remove ? .destructive : nil) {
                busy = true
                error = ""
                Task {
                    defer { busy = false }
                    do { try await apply(remove ? "remove" : "keep") }
                    catch { self.error = problem(error) }
                }
            }
            Button("إلغاء", role: .cancel) {}
        }
    }
}
