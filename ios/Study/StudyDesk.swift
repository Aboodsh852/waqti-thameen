import Foundation
import SwiftUI

enum StudyService {
    static func parseLine(_ line: String) -> JSON? {
        guard line.hasPrefix("data:") else { return nil }
        return try? JSON.decode(Data(line.dropFirst(5).utf8))
    }

    static func quota(device: String) async throws -> (Int, Int) {
        var req = try Web.request(Web.ask)
        req.setValue(device, forHTTPHeaderField: "x-device")
        let (bytes, response) = try await Web.session.data(for: req)
        try Web.check(response, bytes)
        let obj = try JSON.decode(bytes)
        let cap = max(1, obj.int("cap", 4))
        return (obj.int("left").bounded(0...cap), cap)
    }

    /// The question, what was shown and the reason. The text of a reader's own file is never sent with it.
    static func flag(_ prompt: StudyPrompt, reason: String, lead: String, device: String) async throws {
        var request = try Web.request(Web.flag)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(device, forHTTPHeaderField: "x-device")
        var ask = prompt.body
        ask["text"] = nil
        let payload: JSON = ["ask": ask, "reason": reason, "lead": lead.clipped(1500)]
        request.httpBody = try payload.encoded()
        let (bytes, response) = try await Web.session.data(for: request)
        try Web.check(response, bytes)
    }

    static func stream(_ prompt: StudyPrompt, device: String, event: @escaping @MainActor (JSON) -> Void) async throws -> JSON {
        var request = try Web.request(Web.ask, timeout: 85)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        request.setValue(device, forHTTPHeaderField: "x-device")
        request.httpBody = try prompt.body.encoded()
        let (bytes, response) = try await Web.session.bytes(for: request)
        guard let http = response as? HTTPURLResponse else { throw Fault("network") }
        if !(200...299).contains(http.statusCode) {
            var body = Data()
            for try await byte in bytes {
                if body.count >= 16_384 { break }
                body.append(byte)
            }
            try Web.check(http, body)
        }
        for try await line in bytes.lines {
            try Task.checkCancellation()
            guard let j = parseLine(line) else { continue }
            switch j.str("t") {
            case "stage", "quote": await event(j)
            case "answer": return j
            case "error": throw Fault(j.str("code"))
            default: continue
            }
        }
        throw Fault("network")
    }

    static func ask(_ prompt: StudyPrompt, device: String, event: @escaping @MainActor (JSON) -> Void) async throws -> JSON {
        do {
            // A dropped connection is asked again: the server finishes the answer and does not count it twice.
            // Text from a personal file is never kept there, so it is sent only once.
            var turn = 0
            while true {
                do { return try await stream(prompt, device: device, event: event) }
                catch let error where turn < 2 && !prompt.local && (error is URLError || (error as? Fault)?.code == "network") {
                    try Task.checkCancellation()
                    turn += 1
                    try await Task.sleep(for: .milliseconds(1500 * turn))
                }
            }
        } catch {
            try Task.checkCancellation()
            let code = (error as? Fault)?.code ?? ""
            if ["yours", "question", "page", "limit"].contains(code) { throw error }
            // Never hand an imported document to a second service on a failed request.
            guard !prompt.local, !prompt.pick.trimmed.isEmpty || !prompt.text.trimmed.isEmpty else { throw error }
            let filler: Set<String> = ["ما","ماذا","من","هل","كيف","لماذا","متي","اين","كم","اي","هو","هي","حكم","معني","الفرق","بين","عن","كان","كانوا","يجوز","سبب","اشرح","لي"]
            let words = prompt.pick.or(prompt.text).folded.split { !$0.isLetter && !$0.isNumber }
                .map(String.init).filter { $0.count > 1 && !filler.contains($0) }
            guard !words.isEmpty else { throw error }
            let term = words.prefix(7).joined(separator: " ")
            await event(["t": "stage", "s": "search", "phrases": [term]])
            let found = try await Shamela.shared.search(term, book: prompt.only?.shamela, categories: prompt.categories)
            let seen: [JSON] = found.hits.prefix(10).map { h in
                ["b": h.book, "p": h.page, "title": h.title, "author": h.author,
                 "at": h.place, "text": h.snippet.clipped(420)]
            }
            return ["plain": true, "none": seen.isEmpty, "spent": code == "spent", "seen": seen]
        }
    }
}

@MainActor
final class StudyDesk: ObservableObject {
    @Published private(set) var entries: [StudyEntry] = []
    @Published private(set) var left = 4
    @Published private(set) var cap = 4
    @Published private(set) var historyError = false
    private var owner = "guest"
    private let offline: Bool

    init(offline: Bool = false) { self.offline = offline }
    private var revision = UUID()
    private var lastCheck = Date.distantPast
    private var counting = false
    private var quotaDay = -1
    /// The service's day begins at midnight in Amman.
    private var serviceDay: Int { Int((Date().timeIntervalSince1970 + 10_800) / 86_400) }
    private var pending = [Data: Pending]()
    private var index = [Data: StudyEntry]()
    private var temporary = [Data: (until: Date, response: Data)]()

    private final class Pending {
        var stage = StudyStage()
        var listeners: [UUID: (StudyStage) -> Void] = [:]
        var task: Task<Data, Error>?
    }

    private lazy var device: String = {
        func good(_ key: String?) -> String? { key.flatMap { $0.fileKey && (16...64).contains($0.utf8.count) ? $0 : nil } }
        let defaults = UserDefaults.standard
        let id = good(Credentials.device()) ?? good(defaults.string(forKey: "questions.device")) ?? UUID().uuidString.lowercased()
        // The keychain outlives the app: deleting it and installing it again does not renew the day's questions.
        Credentials.keep(device: id)
        defaults.set(id, forKey: "questions.device")
        return id
    }()

    func flag(_ prompt: StudyPrompt, reason: String, lead: String) async throws {
        guard !offline else { return }
        try await StudyService.flag(prompt, reason: reason, lead: lead, device: device)
    }

    private static func file(_ owner: String) -> URL? {
        guard owner.fileKey, let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        return root.appendingPathComponent("Study", isDirectory: true).appendingPathComponent(owner + ".json")
    }

    func restore(owner: String) {
        suspend()
        self.owner = owner
        historyError = false
        if let url = Self.file(owner), FileManager.default.fileExists(atPath: url.path) {
            do {
                let bytes = try Data(contentsOf: url)
                let history = try JSONDecoder().decode([StudyEntry].self, from: bytes)
                for var entry in history.prefix(60) {
                    entry.prompt = entry.prompt.bounded
                    let key = entry.prompt.cacheKey
                    guard !key.isEmpty, index[key] == nil, (try? JSON.decode(entry.response)) != nil else { continue }
                    entries.append(entry)
                    index[key] = entry
                }
            } catch { historyError = true }
        }
    }

    func suspend() {
        revision = UUID()
        for current in pending.values { current.task?.cancel() }
        pending = [:]
        index = [:]
        temporary = [:]
        entries = []
    }

    static func clear(owner: String) {
        if let url = file(owner) { try? FileManager.default.removeItem(at: url) }
    }

    func forget() {
        suspend()
        guard !offline else { return }
        Self.clear(owner: owner)
        historyError = Self.file(owner).map { FileManager.default.fileExists(atPath: $0.path) } ?? false
    }

    private func remember(_ prompt: StudyPrompt, response: Data, key: Data) {
        let item = StudyEntry(prompt: prompt, response: response, day: Day.key())
        if let old = index[key] { entries.removeAll { $0.id == old.id } }
        entries.insert(item, at: 0)
        index[key] = item
        while entries.count > 60 {
            let last = entries.removeLast()
            index[last.prompt.cacheKey] = nil
        }
        guard let url = Self.file(owner) else { historyError = true; return }
        do {
            var folder = url.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var flags = URLResourceValues()
            flags.isExcludedFromBackup = true
            try folder.setResourceValues(flags)
            let data = try JSONEncoder().encode(entries)
            try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            historyError = false
        } catch { historyError = true }
    }

    #if DEBUG
    /// An answer for the pictures of the screens. It stays in memory.
    func show(_ prompt: StudyPrompt, response: Data) {
        let item = StudyEntry(prompt: prompt.bounded, response: response, day: Day.key())
        entries.insert(item, at: 0)
        index[item.prompt.cacheKey] = item
    }
    #endif

    func newDay() { lastCheck = .distantPast }

    func count() async {
        guard !offline, !counting, serviceDay != quotaDay || Date().timeIntervalSince(lastCheck) > 60 else { return }
        counting = true
        defer { counting = false }
        let previous = left
        if let (remaining, limit) = try? await StudyService.quota(device: device), left == previous {
            quotaDay = serviceDay
            left = remaining
            cap = limit
            lastCheck = Date()
        }
    }

    func cached(_ prompt: StudyPrompt) -> StudyReply? {
        let key = prompt.cacheKey
        if let record = index[key], let value = try? JSON.decode(record.response) { return StudyReply(value) }
        guard let item = temporary[key], item.until > Date(),
              let result = try? JSON.decode(item.response) else { return nil }
        return StudyReply(result)
    }

    // An in-flight answer belongs to the desk, not to a transient sheet. Reopening
    // the same question attaches another observer without spending a second request.
    func answer(_ input: StudyPrompt, localApproved: Bool = false,
                onStage: @escaping (StudyStage) -> Void) async throws -> StudyReply {
        try Task.checkCancellation()
        let prompt = input.bounded
        if let ready = cached(prompt) { return ready }
        // A cached answer might disappear between navigation and the task starting.
        // Permission lives only in the current interaction, never in persisted history.
        guard !prompt.local || localApproved else { throw Fault("localConsent") }
        guard !offline else { throw Fault("offline") }
        let key = prompt.cacheKey
        guard !key.isEmpty else { throw Fault("question") }
        let ticket = UUID()
        let turn = revision
        let job: Pending
        if let previous = pending[key] {
            job = previous
        } else {
            if quotaDay == serviceDay && left == 0 && Date().timeIntervalSince(lastCheck) < 60 {
                throw Fault("yours")
            }
            job = Pending()
            pending[key] = job
            job.task = Task { [weak self, weak job] in
                guard let self, let job else { throw CancellationError() }
                defer { if self.pending[key] === job { self.pending[key] = nil } }
                do {
                    let reply = try await StudyService.ask(prompt, device: self.device) { [weak job] event in
                        guard let job else { return }
                        job.stage.receive(event)
                        for callback in job.listeners.values { callback(job.stage) }
                    }
                    try Task.checkCancellation()
                    guard self.revision == turn else { throw CancellationError() }
                    let bytes = try reply.encoded()
                    if reply["left"] != nil {
                        let remaining = reply.int("left").bounded(0...self.cap)
                        self.left = self.serviceDay == self.quotaDay ? min(self.left, remaining) : remaining
                        self.quotaDay = self.serviceDay
                        self.lastCheck = Date()
                    }
                    if reply.flag("none") || reply.flag("plain") {
                        // A request with no matching passage may still use a question.
                        self.temporary = self.temporary.filter { $0.value.until > Date() }
                        if self.temporary.count >= 12, let oldest = self.temporary.min(by: { $0.value.until < $1.value.until }) {
                            self.temporary[oldest.key] = nil
                        }
                        self.temporary[key] = (Date().addingTimeInterval(300), bytes)
                    } else {
                        self.remember(prompt, response: bytes, key: key)
                    }
                    return bytes
                } catch {
                    if (error as? Fault)?.code == "yours" {
                        self.quotaDay = self.serviceDay
                        self.left = 0
                        self.lastCheck = Date()
                    }
                    throw error
                }
            }
        }
        job.listeners[ticket] = onStage
        defer { job.listeners[ticket] = nil }
        onStage(job.stage)
        guard let request = job.task else { throw CancellationError() }
        let bytes = try await request.value
        try Task.checkCancellation()
        guard turn == revision else { throw CancellationError() }
        return try StudyReply(JSON.decode(bytes))
    }
}
