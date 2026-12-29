import SwiftUI

@MainActor
final class Store: ObservableObject {
    @Published var tab: AppTab = .today
    @Published var path: [Route] = []
    @Published var focusVisible = false
    @Published var importing = false
    @Published var harvest: Harvest?
    /// Glasses and sands that opened and that the reader has not been told of yet.
    @Published var won: [Prize] = []
    @Published var notice = ""
    @Published var gain = 0
    @Published private(set) var catalog = Catalog.empty {
        didSet { cachedBooks = nil }
    }
    @Published private(set) var catalogFailed = false
    @Published private(set) var account: JSON
    @Published private(set) var data: JSON = [:] {
        didSet {
            cachedBooks = nil
            cachedQuotes = nil
        }
    }
    @Published private(set) var day = Day.key()
    @Published private(set) var totals = ReadingTotals([:], today: Day.key())
    @Published private(set) var dirty = false
    @Published private(set) var conflict = false
    @Published private(set) var syncing = false
    @Published private(set) var status = ""
    @Published private(set) var admin = false
    @Published private(set) var circle: Council?
    @Published private(set) var circleKnown = false
    @Published private(set) var circleError = ""
    @Published private(set) var authBusy = false
    @Published private(set) var needsLogin = false
    /// What was read on this phone without an account, when the account has reading too: its owner is asked before they are joined.
    @Published private(set) var arrival: JSON?

    let clock: FocusClock
    let study: StudyDesk
    var sitting: Sitting?
    /// the minutes that have passed of this day; only the tests set it
    #if DEBUG
    func previewAdministration() { if isPreview { admin = true } }
    #endif
    var passed: () -> Int = { let t = Day.calendar.dateComponents([.hour, .minute], from: Date()); return (t.hour ?? 0) * 60 + (t.minute ?? 0) }
    private let defaults: UserDefaults
    private var version = 0
    private var fresh = false
    private var newcomer = false
    /// The copy on the server comes first: writing before it would make a conflict for no reason.
    var settled: Bool { !logged || fresh || dirty }
    private var generation = 0
    private var scheduled: Task<Void, Never>?
    private var pendingWrite: Task<Void, Never>?
    private var fading: Task<Void, Never>?
    private var lastRefresh = Date.distantPast
    private var syncTurn = UUID()
    private var councilTurn = UUID()
    private var gainTurn = UUID()
    private var loadingBooks = false
    // A running reader updates its timer each second. Decode the shelf only after the data changes.
    var cachedBooks: [Book]?
    var cachedQuotes: [ReadingQuote]?
    let isPreview: Bool
    private let inMemory: Bool
    let samplePages: [String]

    init(defaults: UserDefaults = .standard, offline: Bool = false, sample: [String]? = nil) {
        self.defaults = defaults
        inMemory = sample != nil
        samplePages = sample ?? []
        isPreview = offline || sample != nil
        clock = FocusClock(defaults: defaults, notify: !isPreview, inMemory: inMemory)
        study = StudyDesk(offline: isPreview)
        account = isPreview ? [:] : Credentials.read()
        if !inMemory { load() }
    }

    func hasSample(_ book: Book) -> Bool { book.id == "txt-preview" && !samplePages.isEmpty }

    var owner: String { account.str("id", "guest") }
    var token: String { account.str("token") }
    var name: String { account.str("name").or("قارئ") }
    var logged: Bool { !token.isEmpty }
    var ready: Bool { !catalog.books.isEmpty }
    var goal: Int { data.int("goal", 20).bounded(5...180) }
    var minutes: Int { minutes(on: day) }
    var grains: Int { max(0, totals.minutes + data.int("bonus")) }
    var week: Int { (0..<7).reduce(0) { $0 + minutes(on: Day.shift(day, -$1)) } }
    var speed: Int { data.int("wsec") >= 180 ? data.int("words") * 60 / data.int("wsec") : 0 }

    func minutes(on date: String) -> Int { data.int("min-" + date).bounded(0...1440) }
    func pages(on date: String) -> Int { max(0, data.int("pg-" + date)) }

    func show(_ message: String) {
        guard !message.isEmpty else { return }
        fading?.cancel()
        notice = message
        fading = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { self?.notice = "" }
        }
    }

    func report(_ error: Error) { show(problem(error)) }

    func push(_ route: Route) {
        if path.last != route { path.append(route) }
    }

    func open(_ book: Book, at spot: Spot? = nil, ward: Ward? = nil, mark: String = "") {
        guard book.readable else { push(.book(book)); return }
        if clock.isRunning { clock.pause() }
        push(.read(ReadingRequest(book: book, spot: spot, ward: ward, mark: mark)))
    }

    func pop() { if !path.isEmpty { path.removeLast() } }

    func select(_ tab: AppTab) {
        if tab == .focus { focusVisible = true; return }
        path.removeAll()
        self.tab = tab
    }

    // Widget links and notification taps can arrive while the clock covers
    // a reader. Keep that reader's unsaved position when returning to it.
    func visit(_ destination: String) {
        switch destination {
        case "focus": focusVisible = true
        case "read":
            focusVisible = false
            harvest = nil // a page of harvest left open would lie over the book
            if case .read? = path.last {
                if clock.isRunning { clock.pause() }
                return
            }
            if let book = current { select(.today); open(book) }
            else { select(.library) }
        case "library": focusVisible = false; select(.library)
        case "ask": focusVisible = false; select(.ask)
        case "inbox":
            focusVisible = false
            if logged { push(.inbox) } else { select(.account) }
        case "council": focusVisible = false; push(.council)
        case "choose": focusVisible = false; push(.choose)
        default: break
        }
    }

    func loadCatalog() async {
        guard !loadingBooks, !ready else { return }
        loadingBooks = true
        defer { loadingBooks = false }
        do {
            catalog = try await Task.detached(priority: .userInitiated) { try Catalog.load() }.value
            catalogFailed = false
        } catch {
            catalogFailed = true
            show("تعذّر فتح فهرس المكتبة المحفوظ على الجهاز.")
        }
    }

    private func load() {
        let cache = defaults.data(forKey: "library-" + owner).flatMap { try? JSON.decode($0) } ?? [:]
        day = Day.key()
        data = cache.obj("data")
        version = max(0, cache.int("version"))
        dirty = cache.flag("dirty")
        totals = ReadingTotals(data, today: day)
        conflict = false
        syncing = false
        status = ""
        fresh = false
        won = []
        arrival = nil
        needsLogin = false
        admin = false
        generation &+= 1
        syncTurn = UUID()
        councilTurn = UUID()
        circle = defaults.data(forKey: "circle-" + owner).flatMap { try? JSON.decode($0) }.flatMap(Council.init)
        circleKnown = false
        circleError = ""
        lastRefresh = .distantPast
        if !isPreview {
            clock.restore(owner: owner)
            study.restore(owner: owner)
        }
    }

    func flush() {
        pendingWrite?.cancel()
        pendingWrite = nil
        guard !inMemory else { return }
        let snapshot: JSON = ["data": data, "version": version, "dirty": dirty]
        do {
            defaults.set(try snapshot.encoded(), forKey: "library-" + owner)
            if !isPreview {
                WidgetSnapshot.publish(self)
                Reminders.updateDaily(self)
            }
        } catch {
            show("تعذّر حفظ تغييرات المكتبة على الجهاز.")
        }
    }

    func edit(totalsChanged: Bool = false, _ change: (inout JSON) -> Void) {
        // A separate value avoids exclusivity collisions if a caller reads the current shelf.
        var copy = data
        change(&copy)
        data = copy
        generation &+= 1
        dirty = true
        if totalsChanged { totals = ReadingTotals(data, today: day) }
        pendingWrite?.cancel()
        pendingWrite = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(280))
            if !Task.isCancelled { self?.flush() }
        }
        if logged {
            if !conflict { status = "بانتظار المزامنة" }
            scheduleSync()
        }
    }

    func set(_ key: String, _ value: Any) { edit { $0[key] = value } }

    func refreshDay() {
        let today = Day.key()
        if today != day {
            day = today
            totals = ReadingTotals(data, today: day)
            study.newDay()
            if !isPreview {
                WidgetSnapshot.publish(self)
                Reminders.updateDaily(self)
            }
        }
    }

    func refresh(force: Bool = false) async {
        refreshDay()
        guard !isPreview, force || Date().timeIntervalSince(lastRefresh) > 60 else { return }
        lastRefresh = Date()
        let who = token
        if logged { scheduleSync() }
        await loadCouncil()
        if !who.isEmpty, who == token, let role = try? await Web.call("role", token: who), who == token {
            admin = role.flag("admin")
        }
    }

    private func scheduleSync() {
        guard !isPreview, logged, !conflict, !needsLogin else { return }
        scheduled?.cancel()
        scheduled = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(2500)) } catch { return }
            guard let self else { return }
            // Detach the debounce timer before a write starts. A subsequent edit must not cancel a POST.
            self.scheduled = nil
            await self.sync()
        }
    }

    enum Resolution { case normal, cloud, device }

    func sync(_ decision: Resolution = .normal) async {
        guard logged, !syncing, !isPreview, !conflict || decision != .normal else { return }
        let turn = UUID()
        syncTurn = turn
        let who = token
        let before = generation
        syncing = true
        status = "جارٍ المزامنة…"
        defer { if syncTurn == turn { syncing = false } }
        do {
            if decision != .normal || !dirty {
                let remote = try await Web.call("shelf", token: who)
                guard turn == syncTurn, token == who else { return }
                guard let shelf = remote["data"] as? JSON, remote.int("version", -1) >= 0 else { throw Fault("network") }
                guard before == generation else { throw Fault("updated") }
                if decision == .device {
                    // A device win must post our shelf against the latest server version.
                    dirty = true
                } else {
                    guard ShelfSnapshot.valid(shelf) else { throw Fault("shelfFormat") }
                    data = shelf
                    generation &+= 1
                    totals = ReadingTotals(data, today: day)
                    dirty = false
                }
                version = remote.int("version")
            }
            if dirty {
                let written = generation
                let payload: JSON = ["version": version, "data": data]
                // Once committed to the network the write outlives the presenting view.
                let result = try await Task { try await Web.call("shelf", payload, token: who) }.value
                guard turn == syncTurn, token == who else { return }
                guard result.int("version") == version + 1 else { throw Fault("network") }
                version = result.int("version")
                dirty = written != generation
            }
            conflict = false
            needsLogin = false
            status = dirty ? "بانتظار المزامنة" : "مكتبتك متزامنة"
            flush()
            if !fresh { fresh = true; settle(); arrive() }
            if dirty { scheduleSync() }
        } catch {
            guard turn == syncTurn, token == who else { return }
            let code = (error as? Fault)?.code
            if code == "conflict" { conflict = true }
            if code == "session" { needsLogin = true }
            status = problem(error)
            if code == "updated" { scheduleSync() }
        }
    }

    private func changeAccount(_ session: JSON) throws {
        try Credentials.save(session)
        if !isPreview { flush() }
        scheduled?.cancel()
        pendingWrite?.cancel()
        clock.suspend()
        study.suspend()
        account = session
        sitting = nil
        harvest = nil
        gain = 0
        load()
        path.removeAll()
        tab = .account
        WidgetSnapshot.publish(self)
        Reminders.opened(self) // and nothing that names the book of the reader before stays on the lock screen
    }

    func auth(register: Bool, name: String, identifier: String, password: String) async throws {
        guard !isPreview else { throw Fault("offline") }
        guard !authBusy else { return }
        authBusy = true
        defer { authBusy = false }
        var body: JSON = ["identifier": identifier.trimmed.latinDigits, "password": password]
        if register { body["name"] = name.trimmed }
        let session = try await Web.call(register ? "register" : "login", body)
        let guest = !logged
        try changeAccount(session)
        if guest { defaults.set(true, forKey: "adopt-" + owner) }
        await sync()
        await refresh(force: true)
    }

    private var guestShelf: JSON { defaults.data(forKey: "library-guest").flatMap { try? JSON.decode($0) }?.obj("data") ?? [:] }

    /// The first synchronisation that ends brings the shelf of the account, so it is known whether it is new or has reading of its own.
    /// Who signed in before this version and left his reading on the phone is asked about it too.
    func arrive() {
        newcomer = defaults.bool(forKey: "adopt-" + owner)
        defaults.removeObject(forKey: "adopt-" + owner)
        let guest = guestShelf
        if !Arrival.hasReading(guest) {
            if newcomer { welcome(Taste(guest)) }
        } else if !Arrival.hasReading(data) {
            adopt()
            show("انتقلت قراءتك السابقة إلى حسابك")
        } else if defaults.string(forKey: "apart-" + owner) != Arrival.trace(guest) {
            arrival = guest
        } else if newcomer { welcome(Taste()) }
    }

    /// The reading moves: the account has it on this phone before the guest's shelf is emptied of it, so nothing is lost and nothing is counted twice.
    func adopt() {
        guard owner != "guest" else { return }
        let guest = guestShelf
        arrival = nil
        edit(totalsChanged: true) { $0 = Arrival.joined($0, guest) }
        flush()
        Arrival.moveFiles(to: owner)
        if let left = try? (["data": Arrival.emptied(guest), "version": 0, "dirty": false] as JSON).encoded() { defaults.set(left, forKey: "library-guest") }
        if newcomer { welcome(Taste()) }
    }

    func keepApart() {
        defaults.set(Arrival.trace(guestShelf), forKey: "apart-" + owner)
        arrival = nil
        if newcomer { welcome(Taste()) }
    }

    func leave(password: String? = nil) async throws {
        guard logged, !authBusy else { return }
        authBusy = true
        defer { authBusy = false }
        let id = owner
        let secret = token
        if let password {
            _ = try await Web.call("delete", ["password": password], token: secret)
            guard secret == token else { return }
            try changeAccount([:])
            defaults.removeObject(forKey: "library-" + id)
            defaults.removeObject(forKey: "circle-" + id)
            FocusClock.clear(owner: id)
            StudyDesk.clear(owner: id)
            try LibraryFiles.removeAccount(id)
        } else {
            flush()
            if dirty && !conflict { await sync() }
            guard secret == token else { return }
            try changeAccount([:])
            _ = try? await Web.call("logout", [:], token: secret, timeout: 8)
        }
        await refresh(force: true)
    }

    func loadCouncil() async {
        guard !isPreview else { circleKnown = true; return }
        let turn = UUID()
        councilTurn = turn
        let who = token
        do {
            let result = try await Web.call(who.isEmpty ? "selection" : "majlis", token: who)
            guard turn == councilTurn, who == token else { return }
            circle = Council(result)
            circleKnown = true
            circleError = ""
            if circle == nil { defaults.removeObject(forKey: "circle-" + owner) }
            else if let encoded = try? result.encoded() { defaults.set(encoded, forKey: "circle-" + owner) }
        } catch {
            guard turn == councilTurn, who == token else { return }
            circleError = problem(error)
            if (error as? Fault)?.code == "session" { needsLogin = true }
        }
    }

    func authorized(_ path: String, _ body: JSON? = nil, timeout: TimeInterval = 25) async throws -> JSON {
        guard logged else { throw Fault("session") }
        let captured = token
        let reply = try await Web.call(path, body, token: captured, timeout: timeout)
        guard captured == token else { throw CancellationError() }
        return reply
    }

    func earn(_ n: Int) {
        guard n > 0 else { return }
        edit { $0.increment("bonus", by: n) }
        celebrate(n)
    }

    func celebrate(_ n: Int) {
        let turn = UUID()
        gainTurn = turn
        gain = n
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(1800))
            if self?.gainTurn == turn { self?.gain = 0 }
        }
    }

    func export() throws -> Data {
        guard !data.isEmpty, ShelfSnapshot.valid(data) else { throw Fault("shelfFormat") }
        let document: JSON = ["app": "waqti", "at": day, "data": data]
        let bytes = try document.encoded()
        guard bytes.count <= ShelfSnapshot.maxBackupSize else { throw Fault("size") }
        return bytes
    }

    static func backup(from bytes: Data) throws -> JSON {
        try ShelfSnapshot.read(bytes)
    }

    func restore(_ snapshot: JSON) {
        edit(totalsChanged: true) { $0 = snapshot }
        flush()
    }
}
