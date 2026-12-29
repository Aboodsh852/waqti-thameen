import SwiftUI
import UserNotifications
import UniformTypeIdentifiers

@main
@MainActor
struct WaqtiApp: App {
    @UIApplicationDelegateAdaptor(WaqtiDelegate.self) private var delegate
    @StateObject private var store = WaqtiApp.makeStore()

    @MainActor private static func makeStore() -> Store {
        #if DEBUG
        let environment = ProcessInfo.processInfo.environment
        if Web.isSampleRun {
            return AppSamples.makeStore(reader: environment["WAQTI_READER_SAMPLE"] == "1",
                                        answer: environment["WAQTI_ANSWER_SAMPLE"] ?? "",
                                        firstLook: environment["WAQTI_FIRST_LOOK"] == "1",
                                        admin: environment["WAQTI_ADMIN_SAMPLE"] == "1",
                                        newcomer: environment["WAQTI_INTRO_SAMPLE"] == "1",
                                        place: environment["WAQTI_RAKWA_SAMPLE"] == "1",
                                        offers: environment["WAQTI_OFFERS_SAMPLE"] == "1")
        }
        #endif
        return Store()
    }

    var body: some Scene {
        WindowGroup {
            Root()
                .environmentObject(store)
                .environmentObject(store.clock)
                .environmentObject(store.study)
                .environmentObject(delegate)
                .rtl()
        }
    }
}

final class WaqtiDelegate: NSObject, UIApplicationDelegate, ObservableObject, UNUserNotificationCenterDelegate {
    @Published var destination = ""

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        Self.current = self
        return true
    }

    fileprivate static weak var current: WaqtiDelegate?

    /// A long press on the icon: read on, the clock, a question, or a book to begin.
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        if let item = options.shortcutItem { destination = item.type }
        let configuration = UISceneConfiguration(name: nil, sessionRole: session.role)
        configuration.delegateClass = QuickActions.self
        return configuration
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                           withCompletionHandler completionHandler: @escaping () -> Void) {
        let destination = response.notification.request.content.userInfo["open"] as? String ?? ""
        DispatchQueue.main.async {
            self.destination = destination
            completionHandler()
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                           withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        let open = notification.request.content.userInfo["open"] as? String ?? ""
        DispatchQueue.main.async { completionHandler(Reminders.shown(open)) }
    }
}

final class QuickActions: NSObject, UIWindowSceneDelegate {
    func windowScene(_ scene: UIWindowScene, performActionFor item: UIApplicationShortcutItem,
                     completionHandler: @escaping (Bool) -> Void) {
        WaqtiDelegate.current?.destination = item.type
        completionHandler(true)
    }
}

struct Root: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var delegate: WaqtiDelegate
    @Environment(\.scenePhase) private var phase
    @State private var opening = true
    @State private var welcomed = false
    @State private var importError = ""
    @State private var importing = false
    @State private var initialized = false
    @State private var typing = false

    private var welcome: Bool {
        !welcomed && !store.data.flag("hello") && store.totals.minutes == 0 && !store.logged
    }

    /// the opening, the introduction or the harvest lies over the pages: a screen reader does not go under it
    private var covered: Bool { (opening && !store.isPreview) || welcome || store.harvest != nil }

    private var theme: ColorScheme? {
        switch store.data.int("theme", 1) {
        case 2: return .dark
        case 1: return .light
        default: return nil
        }
    }

    var body: some View {
        ZStack {
            NavigationStack(path: $store.path) {
                MainTabs()
                    .id(store.owner)
                    .safeAreaInset(edge: .bottom, spacing: 0) { if !typing { Dock() } }
                    // the keyboard needs the room, and nobody changes the page while typing
                    .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in typing = true }
                    .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in typing = false }
                    .toolbar(.hidden, for: .navigationBar)
                    .navigationDestination(for: Route.self) { route in
                        Destination(route: route)
                            .navigationBarBackButtonHidden()
                            .toolbar(.hidden, for: .navigationBar)
                    }
                    .accessibilityHidden(covered) // said of the stack alone it does not reach the page inside it
            }
            .accessibilityHidden(covered)
            if (opening && !store.isPreview) || welcome {
                Opening(opening: opening && !store.isPreview, done: {
                    opening = false
                    deliver()
                }, begin: {
                    withAnimation(.easeOut(duration: 0.26)) { welcomed = true }
                    deliver()
                }).transition(.opacity).zIndex(4)
            }
            if let harvest = store.harvest, !store.focusVisible {
                HarvestView(harvest: harvest) { store.harvest = nil; store.won = [] }
                    .transition(.opacity).zIndex(5)
            }
            if !store.notice.isEmpty {
                Text(store.notice).font(.waqti(15, bold: true)).multilineTextAlignment(.center)
                    .foregroundColor(.white).padding(.vertical, 13).padding(.horizontal, 20)
                    .background(Ink.deep.opacity(0.96), in: RoundedRectangle(cornerRadius: 22))
                    .shadow(color: .black.opacity(0.16), radius: 12)
                    .padding(.horizontal, 24).padding(.bottom, 90)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .onTapGesture { store.notice = "" }.zIndex(6)
            }
            if store.gain > 0 {
                GainView(amount: store.gain).id(store.gain).allowsHitTesting(false).zIndex(7)
            }
            if importing {
                Color.black.opacity(0.25).ignoresSafeArea()
                Loading("نجهّز كتابك…").frame(maxWidth: 245).background(Ink.canvas, in: Capsule())
            }
        }
        .background(Ink.canvas.ignoresSafeArea())
        .preferredColorScheme(theme)
        .fullScreenCover(isPresented: $store.focusVisible) { FocusView().rtl() }
        .fileImporter(isPresented: $store.importing, allowedContentTypes: [.pdf, .plainText, .utf8PlainText]) { result in
            if let url = try? result.get() { importBook(url) }
        }
        .sheet(isPresented: Binding(get: { store.arrival != nil }, set: { if !$0, store.arrival != nil { store.keepApart() } })) {
            if let guest = store.arrival { ArrivalPanel(guest: guest).presentationDetents([.medium, .large]) }
        }
        .alert("تعذّر فتح الكتاب", isPresented: Binding(get: { !importError.isEmpty }, set: { if !$0 { importError = "" } })) {
            Button("حسنًا") { importError = "" }
        } message: { Text(importError) }
        .onOpenURL { url in
            if url.isFileURL {
                if ["pdf", "txt"].contains(url.pathExtension.lowercased()) { importBook(url) }
            } else if url.scheme == "waqti", let host = url.host {
                delegate.destination = host
            }
        }
        .onChange(of: delegate.destination) { _ in deliver() }
        // what the reader has earned is written at once, and told when the book is closed
        .task(id: store.feats) { store.settle() }
        .task(id: news) {
            guard !news.isEmpty else { return }
            do { try await Task.sleep(for: .milliseconds(900)) } catch { return }
            store.show("فُتح لك " + news + "، وتجده في رحلتي")
            store.won = []
        }
        .onChange(of: phase) { state in
            if state == .active {
                if initialized && !store.isPreview {
                    store.refreshDay()
                    Reminders.opened(store)
                    if store.clock.hasSession { store.clock.persist() }
                    Task { await store.refresh() }
                }
            } else if state == .background {
                store.flush()
                store.clock.persist()
                Sensory.shared.play(.quiet)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            store.refreshDay()
            if !store.isPreview { Reminders.updateDaily(store) }
            store.clock.persist()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
            GlassImages.shared.purge()
            Task { await Shamela.shared.releaseMemory() }
        }
        .task {
            guard !initialized else { return }
            initialized = true
            SkyStatusBar.attach()
            if store.isPreview { opening = false }
            await store.loadCatalog()
            #if DEBUG
            if store.isPreview && store.data.flag("showSampleReader") && store.path.isEmpty {
                store.open(AppSamples.book)
            }
            if store.isPreview && store.data.flag("showSampleAdmin") && store.path.isEmpty {
                store.previewAdministration()
                store.push(.admin)
            }
            if store.isPreview && store.data.flag("showSamplePlace") && store.path.isEmpty { store.push(.rakwa) }
            let shown = store.data.str("showSampleAnswer")
            if store.isPreview && !shown.isEmpty && store.path.isEmpty {
                store.push(.ask(AppSamples.told[shown]?.0 ?? AppSamples.question(near: shown == "near")))
            }
            #endif
            deliver()
            guard !store.isPreview else { return }
            Reminders.opened(store)
            await store.refresh(force: true)
        }
    }

    private var news: String {
        if case .read? = store.path.last { return "" }
        guard store.harvest == nil, !store.focusVisible, !opening, !welcome else { return "" }
        return store.won.map { "«\($0.name)»" }.joined(separator: " و")
    }

    private func deliver() {
        guard !opening, !welcome, initialized, !delegate.destination.isEmpty else { return }
        store.visit(delegate.destination)
        delegate.destination = ""
    }

    private func importBook(_ url: URL) {
        guard !importing else { return }
        importing = true
        Task {
            defer { importing = false }
            do { try await store.importBook(url) }
            catch { importError = (error as? Fault)?.localizedDescription ?? Fault("file").localizedDescription }
        }
    }
}

// Keep unfinished input in memory when switching tabs. A new reader gets a
// fresh identity, and neither draft is part of the synced library or backup.
private struct MainTabs: View {
    @EnvironmentObject private var store: Store
    @State private var library = LibraryDraft()
    @State private var question = QuestionDraft()

    @ViewBuilder var body: some View {
        switch store.tab {
        case .today, .focus: TodayView()
        case .library: LibraryView(draft: $library)
        case .ask: AskView(draft: $question)
        case .account: AccountView()
        }
    }
}

struct Destination: View {
    let route: Route
    @EnvironmentObject private var store: Store
    @State private var question = QuestionDraft()

    @ViewBuilder var body: some View {
        switch route {
        case .book(let b): BookView(book: b)
        case .read(let request): ReaderView(request: request).id(request)
        case .notebook(let b): NotebookView(book: b)
        case .review: ReviewView()
        case .journey: JourneyView()
        case .hall(let i): HallView(index: i)
        case .trail(let i): TrailView(index: i)
        case .centuries: CenturiesView()
        case .browse(let label, let cats, let century): BrowseView(title: label, categories: cats, century: century)
        case .shelf: ShelfView()
        case .choose: ChooseView()
        case .tastes:
            Intro(tastes: { told in
                store.pop()
                if told, store.tab != .today || !store.path.isEmpty { store.show("كتبك المقترحة في صفحة «اليوم»") }
            })
        case .ask(let q, let approved): AnswerView(prompt: q, localApproved: approved).id(route)
        case .askBook(let b): AskView(draft: $question, only: b, inner: true)
        case .history: HistoryView()
        case .savedAnswer(let id): SavedAnswerView(id: id)
        case .fullText(let text, let cats): FullTextView(term: text, categories: cats)
        case .author(let name): AuthorView(name: name)
        case .posts(let b): PostsView(book: b)
        case .dailyQuiz: DailyQuizView()
        case .council: CouncilView()
        case .ward(let id, let part): WardView(id: id, part: part)
        case .admin: AdminView()
        case .adminPlan(let book): AdminPlanView(initialBook: book)
        case .finished(let book): FinishedView(book: book)
        case .manageCouncil(let id): ManageCouncilView(id: id)
        case .about: AboutView()
        case .rakwa: RakwaView()
        case .intro: Intro(again: true) { store.pop() }
        case .blocked: BlockedReaders()
        case .account: AccountView(back: true)
        case .reminders: ReminderView()
        case .downloads: DownloadsView()
        }
    }
}
