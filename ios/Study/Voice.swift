import SwiftUI
@preconcurrency import Speech
@preconcurrency import AVFoundation

struct VoiceButton: View {
    var submitTitle = "استخدم النص"
    let receive: (String) -> Void
    @State private var presented = false

    var body: some View {
        RoundButton("mic.fill", "أملِ سؤالك", tint: Ink.teal, fill: Ink.mist, size: 41) { presented = true }
            .sheet(isPresented: $presented) {
                DictationPanel(submitTitle: submitTitle) { text in
                    presented = false
                    receive(text)
                }.rtl()
            }
    }
}

private struct DictationPanel: View {
    @StateObject private var voice = ArabicVoice()
    @Environment(\.scenePhase) private var scene
    let submitTitle: String
    let submit: (String) -> Void

    var body: some View {
        Panel("إملاء السؤال") {
            VStack(spacing: 13) {
                Image(systemName: voice.listening ? "waveform" : "mic.fill")
                    .font(.system(size: 37)).foregroundColor(voice.listening ? Ink.brass : Ink.teal)
                    .frame(width: 88, height: 88).background(voice.listening ? Ink.parchment : Ink.mist, in: Circle())
                Text(voice.listening ? "أصغي إليك…" : "راجع الكلمات قبل المتابعة")
                    .font(.titleInk(22)).foregroundColor(Ink.text)
            }.frame(maxWidth: .infinity)
            TextField("سؤالك هنا", text: $voice.words, axis: .vertical)
                .lineLimit(3...8).field().disabled(voice.listening)
                .onChange(of: voice.words) { if $0.utf16.count > 600 { voice.words = $0.clipped(600) } }
            if voice.listening {
                ActionButton("أوقف الإملاء", "stop.fill", tint: .secondary) { voice.stop() }
            } else {
                Hint("يستخدم الإملاء خدمة التعرّف على الكلام من Apple. قد يُعالَج الصوت عبر الإنترنت إذا تعذّر التعرّف على الجهاز.")
                ActionButton(voice.waiting ? "بانتظار الإذن…" : "ابدأ الإملاء", "mic.fill", tint: .secondary) {
                    Task { await voice.start() }
                }.disabled(voice.waiting)
            }
            InlineProblem(voice.message)
            ActionButton(submitTitle, "checkmark") {
                let text = voice.words.trimmed
                voice.stop()
                submit(text)
            }.disabled(voice.waiting || voice.listening || voice.words.trimmed.count < 2)
        }
        .onChange(of: scene) { if $0 == .background || ($0 == .inactive && voice.listening) { voice.stop() } }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { _ in
            if voice.listening { voice.stop() }
        }
        .onDisappear { voice.stop() }
    }
}

@MainActor
private final class ArabicVoice: ObservableObject {
    @Published var words = ""
    @Published private(set) var message = ""
    @Published private(set) var waiting = false
    @Published private(set) var listening = false
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var recognizer: SFSpeechRecognizer?
    private var recognition: SFSpeechRecognitionTask?
    private var recorder: AVAudioEngine?
    private var timer: Task<Void, Never>?
    private var ownsSession = false
    private var cycle = UUID()

    func start() async {
        guard !waiting, !listening else { return }
        waiting = true
        message = ""
        let token = UUID()
        cycle = token
        defer { if cycle == token { waiting = false } }
        let permitted = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { state in continuation.resume(returning: state == .authorized) }
        }
        guard cycle == token else { return }
        guard permitted else {
            message = "اسمح بالتعرّف على الكلام من الإعدادات، أو اكتب السؤال."
            return
        }
        let audio = AVAudioSession.sharedInstance()
        let microphone = await withCheckedContinuation { continuation in
            audio.requestRecordPermission { allowed in continuation.resume(returning: allowed) }
        }
        guard cycle == token else { return }
        guard microphone else {
            message = "اسمح بالوصول إلى الميكروفون من الإعدادات، أو اكتب السؤال."
            return
        }
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "ar-SA")), recognizer.isAvailable else {
            message = "تعذّر الإملاء بالعربية الآن. يمكنك كتابة سؤالك."
            return
        }
        do {
            try audio.setCategory(.record, mode: .measurement, options: [])
            ownsSession = true
            try audio.setActive(true)
            let engine = AVAudioEngine()
            let input = engine.inputNode
            let format = input.inputFormat(forBus: 0)
            let output = input.outputFormat(forBus: 0)
            guard format.channelCount > 0, format.sampleRate > 0, output.channelCount > 0, output.sampleRate > 0 else {
                throw Fault("mic")
            }
            self.recognizer = recognizer
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
            request.shouldReportPartialResults = true
            request.taskHint = .dictation
            self.request = request
            let base = words.trimmed
            recognition = recognizer.recognitionTask(with: request) { [weak self] result, error in
                let text = result?.bestTranscription.formattedString
                let done = result?.isFinal == true
                let failed = error != nil
                Task { @MainActor [weak self] in
                    guard let self, self.cycle == token else { return }
                    if let text, !text.isEmpty { self.words = (base + " " + text).trimmed.clipped(600) }
                    if done || failed {
                        if failed && self.words.isEmpty { self.message = "لم ألتقط كلمات واضحة. أعد المحاولة أو اكتب سؤالك." }
                        self.stop()
                    }
                }
            }
            input.installTap(onBus: 0, bufferSize: 1024, format: output) { [weak request] buffer, _ in
                request?.append(buffer)
            }
            recorder = engine
            engine.prepare()
            try engine.start()
            listening = true
            timer = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(50)) } catch { return }
                guard let self, self.cycle == token else { return }
                self.stop()
            }
        } catch {
            stop()
            message = "الميكروفون غير متاح الآن. جرّب الكتابة أو أعد المحاولة."
        }
    }

    func stop() {
        cycle = UUID()
        timer?.cancel()
        timer = nil
        recorder?.stop()
        recorder?.inputNode.removeTap(onBus: 0)
        recorder = nil
        request?.endAudio()
        request = nil
        recognition?.cancel()
        recognition = nil
        recognizer = nil
        if ownsSession {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            ownsSession = false
        }
        waiting = false
        listening = false
    }
}
