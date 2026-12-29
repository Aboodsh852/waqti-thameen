import SwiftUI

private enum AccountPane: String, Identifiable {
    case goal, minutes, delete, resolve
    var id: String { rawValue }
}

struct AccountView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var desk: StudyDesk
    var back = false
    @State private var pane: AccountPane?
    @State private var logout = false
    @State private var error = ""
    @State private var daily = -1
    @State private var bell: Reminders.Access?
    @Environment(\.scenePhase) private var phase

    var body: some View {
        PageScreen(store.logged ? store.name : "قارئ بلا حساب",
                   subtitle: store.logged ? store.status.or("مكتبتك محفوظة على الجهاز") : "مكتبتك محفوظة على هذا الجهاز",
                   back: back) {
            ZStack {
                Circle().fill(Ink.deep.opacity(0.55)).overlay(Circle().stroke(Ink.leaf, lineWidth: 1.5))
                if store.logged { Text(String(store.name.trimmed.prefix(1))).font(.titleInk(25)) }
                else { Image(systemName: "person.fill").font(.title3) }
            }.frame(width: 52, height: 52).foregroundColor(Ink.honey)
        } content: {
            Button { store.push(.journey) } label: {
                Facts([(durationText(store.totals.minutes), "قرأت"), (ar(store.totals.streak), unit(store.totals.streak, "أيام متتابعة", "يومًا متتابعًا", "يوم متتابع")),
                       (ar(store.finished), unit(store.finished, "ختمات", "ختمة")), (ar(store.grains), unit(store.grains, "حبّات", "حبّة"))]).tile(Ink.parchment)
            }.buttonStyle(Pressed())
            if store.conflict {
                ActionButton("راجع تعارض المزامنة", "arrow.triangle.2.circlepath") { pane = .resolve }
            }
            if store.admin {
                ActionButton("إدارة المبادرة", "slider.horizontal.3", tint: .secondary) { store.push(.admin) }
            }
            if !store.logged || store.needsLogin {
                AccountSignIn(expanded: back)
            }
            navigation
            preferences
            Heading("بياناتي")
            if store.logged {
                RowAction(icon: "arrow.triangle.2.circlepath", title: store.syncing ? "نزامن مكتبتك…" : "زامن الآن",
                          detail: store.status) {
                    if store.conflict { pane = .resolve }
                    else { Task { await store.sync() } }
                }.disabled(store.syncing || store.authBusy || store.needsLogin)
            }
            BackupOptions()
            RowAction(icon: "arrow.down.circle", title: "التنزيلات", detail: "الكتب المحفوظة دون اتصال ومساحتها") {
                store.push(.downloads)
            }
            if store.logged { RowAction(icon: "hand.raised", title: "المحظورون", detail: "من لا ترى مشاركاتهم") { store.push(.blocked) } }
            RowAction(icon: "info.circle", title: "عن وقتي ثمين", detail: "المبادرة والمصادر والخصوصية") { store.push(.about) }
            if store.logged {
                RowAction(icon: "rectangle.portrait.and.arrow.right", title: "تسجيل الخروج") { logout = true }
                    .disabled(store.authBusy || store.syncing)
                if !store.admin {
                    RowAction(icon: "trash", title: "احذف الحساب وبياناته", color: Ink.error) { pane = .delete }
                        .disabled(store.authBusy || store.syncing)
                }
            }
            InlineProblem(error)
            Initiative(compact: true).frame(maxWidth: .infinity)
        }
        .onAppear { daily = Reminders.dailyValue }
        .task(id: phase) { bell = await Reminders.access() }
        .sheet(item: $pane) { active in
            switch active {
            case .goal: GoalForm { pane = nil }
            case .minutes: ManualTime(book: nil) { pane = nil }
            case .delete: DeleteAccount()
            case .resolve: ResolveConflict()
            }
        }
        .confirmationDialog(store.dirty ? "لم تكتمل المزامنة. تبقى بيانات حسابك على هذا الجهاز حتى تعود." : "تسجيل الخروج؟",
                            isPresented: $logout, titleVisibility: .visible) {
            Button("تسجيل الخروج", role: .destructive) {
                Task {
                    do { try await store.leave(); store.select(.today) }
                    catch { self.error = problem(error) }
                }
            }
            Button("إلغاء", role: .cancel) {}
        }
    }

    private var navigation: some View {
        VStack(alignment: .leading, spacing: 10) {
            Heading("مكتبتي")
            RowAction(icon: "chart.bar.fill", title: "رحلتي وأوسمتي", detail: streakLabel(store.totals.streak)) { store.push(.journey) }.accessibilityIdentifier("account.journey")
            RowAction(icon: "books.vertical", title: "كتبي ورفوفي") { store.push(.shelf) }
            RowAction(icon: "quote.opening", title: "دفتر القراءة", detail: store.quotes.isEmpty ? "لا مقتطفات بعد" : counted(store.quotes.count, one: "مقتطف واحد", two: "مقتطفان", few: "مقتطفات", many: "مقتطفًا")) {
                store.push(.notebook(nil))
            }
            if !store.quotes.isEmpty {
                RowAction(icon: "rectangle.stack", title: "مراجعة المقتطفات", detail: "بانتظارك اليوم  ·  \(ar(store.due.count))") {
                    store.push(.review)
                }
            }
            RowAction(icon: "clock.arrow.circlepath", title: "أسئلتي", detail: desk.entries.isEmpty ? "لا أسئلة بعد" : counted(desk.entries.count, one: "إجابة محفوظة", two: "إجابتان محفوظتان", few: "إجابات محفوظة", many: "إجابة محفوظة")) { store.push(.history) }
            Heading("نقرأ معًا")
            if store.logged {
                RowAction(icon: "bell.badge", title: "الإشعارات", detail: "المجالس والردود ورسائل الإدارة") { store.push(.inbox) }
            }
            RowAction(icon: "person.3", title: "مجلس القراءة", detail: store.circle?.title ?? "") { store.push(.council) }
            RowAction(icon: "bubble.left.and.bubble.right", title: "آراء القرّاء") { store.push(.posts(nil)) }
            RowAction(icon: "checklist", title: "سؤال اليوم", detail: "وتحدّي الأسبوع", color: Ink.brass) { store.push(.dailyQuiz) }
            Heading("زُرنا")
            RowAction(icon: "cup.and.saucer", title: "ركوة ومحبرة", detail: "المقهى والمكتبة: صورها ومواعيدها وموقعها") { store.push(.rakwa) }.accessibilityIdentifier("account.rakwa")
        }
    }

    private var preferences: some View {
        VStack(alignment: .leading, spacing: 13) {
            Heading("القراءة")
            RowAction(icon: "target", title: "وِردي اليومي", detail: minutesName(store.goal)) { pane = .goal }
            RowAction(icon: "safari", title: "ميولي في القراءة", detail: likes) { store.push(.tastes) }.accessibilityIdentifier("account.tastes")
            RowAction(icon: "bell", title: "موعد القراءة", detail: reminder) { store.push(.reminders) }
            RowAction(icon: "clock.badge.checkmark", title: "سجّل وقتًا مضى", detail: "أضف دقائق قرأتها خارج التطبيق") { pane = .minutes }
            Toggle("صوت الورق عند التقليب", isOn: Binding(
                get: { store.paper.sound },
                set: { store.set("rustle", $0 ? 1 : 0) }
            )).font(.waqti(16, bold: true)).foregroundColor(Ink.text).tint(Ink.sea).tile()
            Heading("مظهر التطبيق")
            Choices(["نهاري", "ليلي", "مثل الجهاز"], [1, 2, 0].firstIndex(of: store.data.int("theme", 1)) ?? 0) { i in
                store.set("theme", [1, 2, 0][i])
            }
        }
    }

    private var likes: String {
        let names = store.taste.likes.sorted().compactMap { Liking.all[safe: $0]?.title }
        return names.isEmpty ? "سؤالان، ثم كتب تناسبك في «اليوم»" : names.count > 3 ? "\(ar(names.count)) مجالات" : names.joined(separator: "، ")
    }

    private var reminder: String {
        guard daily >= 0, bell != .unasked else { return "متوقف" }
        if bell == .blocked { return "الإشعارات مغلقة في إعدادات الجهاز" }
        return ar(String(format: "%02d:%02d", daily / 60, daily % 60))
    }
}

private struct AccountSignIn: View {
    @EnvironmentObject private var store: Store
    @State private var register = false
    @State private var phone = false
    @State private var name = ""
    @State private var identity = ""
    @State private var password = ""
    @State private var error = ""

    private var enabled: Bool {
        !store.authBusy && !store.syncing && (1...254).contains(identity.trimmed.utf16.count)
            && password.trimmed.utf16.count >= 12 && password.utf16.count <= 128
            && (!register || (2...32).contains(name.trimmed.utf16.count))
    }

    var body: some View {
        DisclosureGroup(isExpanded: Binding(get: { expanded || store.needsLogin }, set: { expanded = $0 })) {
            VStack(alignment: .leading, spacing: 12) {
                Hint("يتيح الحساب المزامنة ومشاركة المجلس، وما قرأته على هذا الجهاز ينتقل إليه.")
                Choices(["تسجيل الدخول", "حساب جديد"], register ? 1 : 0) { register = $0 == 1; error = "" }
                if register {
                    TextField("الاسم الذي يراه القرّاء", text: $name).textContentType(.nickname).field()
                        .onChange(of: name) { if $0.utf16.count > 32 { name = $0.clipped(32) } }
                }
                TextField(phone ? "رقم دولي يبدأ بـ +" : "البريد الإلكتروني", text: $identity)
                    .keyboardType(phone ? .phonePad : .emailAddress)
                    .textContentType(phone ? .telephoneNumber : .username)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().field()
                Button(phone ? "استخدم البريد الإلكتروني" : "استخدم رقم الهاتف") {
                    phone.toggle()
                    identity = ""
                }.font(.waqti(15, bold: true)).foregroundColor(Ink.teal)
                SecureField("كلمة المرور، ١٢ حرفًا على الأقل", text: $password)
                    .textContentType(register ? .newPassword : .password).field()
                if password.utf16.count > 128 { InlineProblem("أقصى طول لكلمة المرور ١٢٨ حرفًا.") }
                if register {
                    Hint("احفظ كلمة المرور جيدًا، فلا يمكن استعادتها.")
                    Text("بإنشاء الحساب توافق على شروط الاستخدام وقواعد المجلس، ولا مكان فيه للإساءة.").font(.waqti(14)).foregroundColor(Ink.muted)
                    HStack(spacing: 18) {
                        Link("الشروط والقواعد", destination: URL(string: Web.pages + "terms")!)
                        Link("سياسة الخصوصية", destination: URL(string: Web.pages + "privacy")!)
                    }.font(.waqti(15, bold: true)).tint(Ink.teal)
                }
                InlineProblem(error)
                ActionButton(store.authBusy ? "لحظة من فضلك…" : (register ? "أنشئ الحساب" : "ادخل"), "person.crop.circle") {
                    Task {
                        error = ""
                        do {
                            try await store.auth(register: register, name: name, identifier: identity, password: password)
                            password = ""
                        } catch { self.error = problem(error) }
                    }
                }.disabled(!enabled)
            }.padding(.top, 12).disabled(store.authBusy)
        } label: {
            Label(store.needsLogin ? "جدّد تسجيل الدخول" : "تسجيل الدخول أو إنشاء حساب", systemImage: "person.crop.circle")
                .font(.waqti(17, bold: true)).foregroundColor(Ink.teal)
        }.tile(Ink.mist)
    }
    @State var expanded = false
}
