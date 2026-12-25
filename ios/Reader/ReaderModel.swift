import SwiftUI
import PDFKit

struct PassageSelection: Identifiable {
    let id = UUID()
    let leaf: Leaf
    let paragraph: Int
    let range: NSRange
    var continuation: [QuoteFragment] = []
    var startWithWord = false
    var asks = false

    var spot: Spot { Spot(page: leaf.id - 1, paragraph: paragraph, offset: range.location) }
    var source: String { leaf.paragraphs[safe: paragraph]?.text ?? "" }
    var fragments: [QuoteFragment] {
        let first = QuoteFragment(page: spot.page, paragraph: paragraph, start: range.location,
                                  end: NSMaxRange(range), text: source.slice(range).trimmed)
        return [first] + continuation
    }
    var text: String { fragments.map(\.text).joined(separator: "\n") }
}

/// A selection that goes on from an earlier leaf of the book.
struct Carry {
    let before: PassageSelection?
    let content: TypesetPage
    let start: Int

    private func same(_ now: TypesetPage) -> Bool { Set(content.leaves.keys) == Set(now.leaves.keys) }
    private static func add(_ a: PassageSelection?, _ b: PassageSelection?) -> PassageSelection? {
        guard var a else { return b }
        a.continuation += b?.fragments ?? []
        return a
    }
    private var whole: PassageSelection? {
        Self.add(before, content.selection(NSRange(location: start, length: max(0, content.bodyEnd - start))))
    }

    /// The whole selection when it now ends at `end` in the text of `now`.
    func joined(_ now: TypesetPage, end: Int) -> PassageSelection? {
        if same(now) { return Self.add(before, now.selection(NSRange(location: start, length: max(0, end - start)))) }
        return Self.add(whole, now.selection(NSRange(location: 0, length: max(0, end))))
    }

    /// The same selection, about to leave the text of `now` as well.
    func onward(_ now: TypesetPage) -> Carry { same(now) ? self : Carry(before: whole, content: now, start: 0) }
}

enum ReaderPanel: Identifiable {
    case appearance, search, navigate, mark, ask, end, ward, time
    case selected(PassageSelection)
    case foot(String)
    case narrator(Int)
    case note

    var id: String {
        switch self {
        case .appearance: return "appearance"
        case .search: return "search"
        case .navigate: return "navigate"
        case .mark: return "mark"
        case .ask: return "ask"
        case .end: return "end"
        case .ward: return "ward"
        case .selected(let value): return value.id.uuidString
        case .foot: return "foot"
        case .narrator(let n): return "n\(n)"
        case .time: return "time"
        case .note: return "note"
        }
    }
}

@MainActor
final class ReaderModel: ObservableObject {
    let request: ReadingRequest
    @Published private(set) var page = 0
    @Published private(set) var count = 0
    @Published private(set) var card: BookCard?
    @Published private(set) var document: PDFDocument?
    @Published private(set) var window: [Int: Leaf] = [:]
    @Published private(set) var jump = 0
    @Published private(set) var revision = 0
    @Published private(set) var preparing = true
    @Published private(set) var error = ""
    @Published private(set) var elapsed = 0
    @Published private(set) var sleeping = false
    @Published private(set) var trail: SearchTrail?
    @Published var backSpot: Spot?
    @Published private(set) var citation = ""
    @Published var chrome = true
    @Published var panel: ReaderPanel?
    /// What the finger has chosen, once it rests: the bar of colours is shown for it.
    @Published private(set) var picked: PassageSelection?
    private(set) var pickLow = false
    private(set) var pickFar = false
    var carry: Carry?
    weak var holder: AnyObject?
    var unpick: (() -> Void)?
    var goOn: (() -> Void)?
    private var resting: Task<Void, Never>?
    @Published var automatic = false
    @Published var active = false
    @Published var visible = false
    @Published var needsFile = false
    @Published var rulerPosition: CGFloat = 0.45
    private(set) var texts: [String] = []
    private(set) var spot = Spot(page: 0)
    private var lastTouch = ContinuousClock.now
    private var pulse: ContinuousClock.Instant?
    private var spare = 0.0
    private var dwell = 0
    private var wardSeen = false
    private var loadJob: Task<Void, Never>?
    private var delayedSave: Task<Void, Never>?
    private let readerID = UUID()
    private var owner = ""
    private var currentMode = 0
    private var currentVowels = true
    private var setup = UUID()
    private var suppressSave = false
    var leafTurn: ((Int) -> Void)?

    init(_ request: ReadingRequest) { self.request = request }
    deinit { loadJob?.cancel(); delayedSave?.cancel(); resting?.cancel() }

    var book: Book { request.book }
    var leaf: Leaf? { window[page] }
    var ready: Bool { !preparing && count > 0 && (book.pdf ? document != nil : leaf != nil) }
    var place: String { leaf?.place ?? "ص \(ar(page + 1))" }
    var atEnd: Bool { count > 0 && page == count - 1 }
    var atWardEnd: Bool { request.ward.map { page + 1 >= $0.to } ?? false }
    var progress: Double { count > 0 ? Double(page + 1) / Double(count) : 0 }

    func prepare(_ store: Store) async {
        guard count == 0 || !error.isEmpty || needsFile else {
            ensureWindow(store)
            return
        }
        let turn = UUID()
        setup = turn
        owner = store.owner
        preparing = true
        needsFile = false
        currentVowels = store.paper.vowels
        currentMode = store.paper.mode
        defer { if turn == setup { preparing = false } }
        do {
            let pages: Int
            var loadedCard: BookCard?
            var loadedDocument: PDFDocument?
            var loadedText: [String] = []
            if store.isPreview {
                guard store.hasSample(book) else { throw Fault("offline") }
                loadedText = store.samplePages
                pages = loadedText.count
            } else if book.shamela > 0 {
                if let cached = await Shamela.shared.cachedCard(book.shamela) {
                    loadedCard = cached
                    pages = cached.pages
                } else {
                    do {
                        let fetched = try await Shamela.shared.card(book.shamela)
                        loadedCard = fetched
                        pages = fetched.pages
                    } catch {
                        try Task.checkCancellation()
                        let known = store.total(book)
                        let previous = await Shamela.shared.available(book.shamela)
                        guard known > 0 || !previous.isEmpty else { throw error }
                        pages = max(known, previous.last ?? 1)
                    }
                }
            } else {
                guard LibraryFiles.exists(owner: owner, book: book) else { needsFile = true; return }
                if book.pdf {
                    let url = try LibraryFiles.url(owner: owner, book: book)
                    guard let pdf = PDFDocument(url: url), !pdf.isLocked, pdf.pageCount > 0 else { throw Fault("file") }
                    loadedDocument = pdf
                    pages = pdf.pageCount
                } else {
                    loadedText = try await LibraryFiles.readText(book, owner: owner)
                    pages = loadedText.count
                }
            }
            try Task.checkCancellation()
            guard owner == store.owner, turn == setup else { return }
            guard pages > 0 else { throw Fault("file") }
            count = pages
            error = ""
            card = loadedCard
            document = loadedDocument
            texts = loadedText
            let start = request.spot ?? store.readerSpot(book, vowels: currentVowels ? 1 : 0)
            spot = checked(start)
            page = spot.page
            citation = request.mark
            jump &+= 1
            ensureWindow(store)
            if store.isPreview { await loadJob?.value }
        } catch {
            if turn == setup, !Task.isCancelled { self.error = problem(error) }
        }
    }

    func enter(_ store: Store) {
        if !store.focusVisible && store.clock.isRunning { store.clock.pause() }
        visible = true
        touch()
        store.beginReading(book, readerID: readerID)
        elapsed = store.sitting?.seconds ?? 0
    }

    func leave(_ store: Store) {
        visible = false
        automatic = false
        setup = UUID()
        loadJob?.cancel()
        delayedSave?.cancel()
        guard store.sitting?.readerID == readerID else { return }
        save(store)
        let pushed = store.path.contains(.read(request))
        store.endReading(book, show: !pushed)
    }

    func touch() {
        lastTouch = .now
        if sleeping { sleeping = false }
    }

    /// The bar comes when the finger has rested for a moment, and hides while it moves.
    func pick(_ selection: PassageSelection?, low: Bool = false, far: Bool = false) {
        resting?.cancel()
        if picked != nil { picked = nil }
        guard let selection, !selection.text.isEmpty else { return }
        resting = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(240)) } catch { return }
            guard let self, self.visible else { return }
            if self.chrome { self.chrome = false }
            self.pickLow = low
            self.pickFar = far
            self.picked = selection
        }
    }

    func dropPick() {
        carry = nil
        pick(nil)
        let clear = unpick
        unpick = nil
        goOn = nil
        clear?()
    }

    func center() {
        touch()
        if automatic { automatic = false; chrome = true }
        else { withAnimation(.easeInOut(duration: 0.18)) { chrome.toggle() } }
    }

    func setStyle(_ paper: ReadingPaper, store: Store) {
        let reflow = currentMode != paper.mode
        currentMode = paper.mode
        let revisit = currentVowels != paper.vowels && book.shamela > 0
        if revisit {
            currentVowels = paper.vowels
            if let origin = trail?.origin {
                spot = checked(origin)
                page = spot.page
                dwell = 0
                citation = ""
            }
            spot.offset = 0
            trail = nil
            suppressSave = false
            window = [:]
            jump &+= 1
        }
        if paper.mode != 2 { automatic = false }
        if revisit || reflow { ensureWindow(store) }
    }

    func tick(_ store: Store) {
        guard visible, active, ready, panel == nil, !store.focusVisible, !store.clock.isRunning, owner == store.owner,
              store.sitting?.readerID == readerID else { pulse = nil; return }
        let inactive = !automatic && lastTouch.duration(to: .now) > .seconds(180)
        if sleeping != inactive { sleeping = inactive }
        guard !inactive else { pulse = nil; return }
        // the time that really passed is counted, not the number of beats; a longer gap means that the device slept
        let now = ContinuousClock.now, gone = pulse.map { p -> Double in let c = p.duration(to: now).components; return Double(c.seconds) + Double(c.attoseconds) / 1e18 } ?? 1
        pulse = now
        spare += (0.9...2).contains(gone) ? gone : 1
        let beats = Int(spare)
        guard beats > 0 else { return }
        spare -= Double(beats)
        for _ in 0..<beats { store.tick(book) }
        elapsed = store.sitting?.seconds ?? 0
        let before = dwell
        dwell += beats
        let words = leaf?.words ?? 0
        let required = Int(ceil((Double(words) * 0.11).bounded(3.5...22)))
        if before < required && dwell >= required { store.turned(book, page: page, words: words) }
        if atWardEnd && !wardSeen && dwell >= required && trail == nil {
            wardSeen = true
            automatic = false
            panel = .ward
        }
    }

    func move(_ target: Spot, store: Store, explicit: Bool = false) {
        guard count > 0, owner == store.owner else { return }
        let destination = checked(target)
        let changed = page != destination.page
        if !changed && !explicit && destination == spot { return }
        if changed {
            save(store)
            dwell = 0
            if (book.pdf || store.paper.mode != 2) && carry == nil { pick(nil) }
            page = destination.page
            error = ""
            if trail == nil { citation = "" }
        }
        spot = destination
        if explicit { jump &+= 1; touch() }
        if changed || leaf == nil { ensureWindow(store) }
        if ready { queueSave(store) }
    }

    func seek(_ target: Spot, store: Store, mark: String = "") {
        let original = trail?.origin ?? spot
        go(target, store: store)
        if original != spot { backSpot = original }
        citation = mark
    }

    func go(_ target: Spot, store: Store) {
        panel = nil
        chrome = false
        automatic = false
        trail = nil
        citation = ""
        move(target, store: store, explicit: true)
        suppressSave = false
        if ready { queueSave(store) }
    }

    func turn(_ by: Int, store: Store) {
        if store.paper.mode == 0, !book.pdf, let leafTurn { leafTurn(by) }
        else { step(by, store: store) }
    }

    func step(_ by: Int, store: Store) {
        touch()
        let p = page + by
        if p >= count { panel = atWardEnd ? .ward : .end; return }
        guard p >= 0 else { return }
        if store.paper.sound { Sensory.shared.paper() }
        go(Spot(page: p), store: store)
    }

    func startSearch(_ results: [BookMatch], index: Int, store: Store) {
        guard let match = results[safe: index] else { return }
        save(store)
        let original = trail?.origin ?? spot
        suppressSave = true
        trail = SearchTrail(origin: original, results: results, index: index)
        panel = nil
        chrome = false
        automatic = false
        citation = match.remote ? match.text : ""
        move(match.spot, store: store, explicit: true)
    }

    func nextMatch(_ step: Int, store: Store) {
        guard var trail, let match = trail.results[safe: trail.index + step] else { return }
        trail.index += step
        self.trail = trail
        citation = match.remote ? match.text : ""
        move(match.spot, store: store, explicit: true)
    }

    func endSearch(back: Bool, store: Store) {
        guard let trail else { return }
        self.trail = nil
        citation = ""
        if back { move(trail.origin, store: store, explicit: true) }
        suppressSave = false
        save(store)
        touch()
    }

    func clearCitation() { citation = "" }

    func retry(_ store: Store) {
        if count == 0 { Task { await prepare(store) } }
        else { ensureWindow(store) }
    }

    func save(_ store: Store) {
        delayedSave?.cancel()
        guard ready, !suppressSave, owner == store.owner, store.sitting?.readerID == readerID else { return }
        store.setPosition(book, spot: spot, count: count, vowels: currentVowels ? 1 : 0)
    }

    private func checked(_ raw: Spot) -> Spot {
        Spot(page: raw.page.bounded(0...max(0, count - 1)),
             paragraph: max(0, raw.paragraph), offset: max(0, raw.offset))
    }

    private func queueSave(_ store: Store) {
        delayedSave?.cancel()
        guard !suppressSave else { return }
        delayedSave = Task { [weak self, weak store] in
            do { try await Task.sleep(for: .milliseconds(400)) } catch { return }
            if let self, let store, self.visible { self.save(store) }
        }
    }

    private func ensureWindow(_ store: Store) {
        loadJob?.cancel()
        let selected = page
        let vowels = currentVowels
        let radius = store.paper.mode == 2 ? 2 : 1
        let indices = [selected, selected + 1, selected - 1, selected + 2, selected - 2]
            .filter { $0 >= 0 && $0 < count && abs($0 - selected) <= radius }
        let retained = window.filter { indices.contains($0.key) }
        if retained.count != window.count { window = retained; revision &+= 1 }
        if let document {
            let text = document.page(at: selected)?.string ?? ""
            window = [selected: Leaf.local(text, page: selected)]
            revision &+= 1
            queueSave(store)
            return
        }
        if window[selected] != nil { queueSave(store) }
        loadJob = Task { [weak self, weak store] in
            guard let self, let store else { return }
            for i in indices {
                guard !Task.isCancelled, self.page == selected, self.owner == store.owner else { return }
                if self.window[i] != nil { continue }
                do {
                    let leaf: Leaf
                    if self.book.shamela > 0 {
                        if i != selected { try await Task.sleep(for: .milliseconds(280)) }
                        leaf = try await Shamela.shared.page(self.book.shamela, i + 1, vowels: vowels)
                    } else {
                        guard let text = self.texts[safe: i] else { throw Fault("file") }
                        leaf = Leaf.local(text, page: i)
                    }
                    try Task.checkCancellation()
                    guard self.page == selected && vowels == self.currentVowels else { return }
                    self.window[i] = leaf
                    self.revision &+= 1
                    if i == selected {
                        self.error = ""
                        self.queueSave(store)
                    }
                } catch {
                    if i == selected && !Task.isCancelled { self.error = problem(error); return }
                }
            }
            // The pages after this one are kept quietly, so that a weak line does not stop the reader.
            guard self.book.shamela > 0, selected + 3 <= self.count else { return }
            try? await Task.sleep(for: .milliseconds(1600))
            for n in (selected + 3)...max(selected + 3, min(self.count, selected + 10)) {
                guard !Task.isCancelled, self.page == selected else { return }
                if await Shamela.shared.has(self.book.shamela, page: n) { continue }
                do { _ = try await Shamela.shared.page(self.book.shamela, n, vowels: vowels) }
                catch { if (error as? Fault)?.code != "missing" { return } }
                try? await Task.sleep(for: .milliseconds(260))
            }
        }
    }
}
