import SwiftUI
import AVFoundation
import CoreMotion

enum Ambience: String, CaseIterable, Identifiable {
    case quiet = "صمت"
    case rain = "مطر"
    case waves = "موج"
    case fire = "نار"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .quiet: return "speaker.slash"
        case .rain: return "cloud.rain"
        case .waves: return "water.waves"
        case .fire: return "flame"
        }
    }
    var asset: String? {
        switch self {
        case .quiet: return nil
        case .rain: return "rain"
        case .waves: return "waves"
        case .fire: return "fire"
        }
    }
}

@MainActor
final class Sensory {
    static let shared = Sensory()
    private var loop: AVAudioPlayer?
    private var effect: AVAudioPlayer?
    private var ambience: Ambience = .quiet

    func play(_ option: Ambience) {
        if ambience == option && loop?.isPlaying == true { return }
        loop?.stop()
        loop = nil
        ambience = option
        guard let asset = option.asset, let player = makePlayer(asset) else { return }
        player.numberOfLoops = -1
        player.volume = 0.04
        player.play()
        player.setVolume(0.75, fadeDuration: 1.1)
        loop = player
    }

    func paper() {
        effect = makePlayer("paper")
        effect?.volume = 0.48
        effect?.play()
    }

    func bell() {
        guard UIApplication.shared.applicationState == .active else { return }
        effect = makePlayer("bell")
        effect?.play()
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    func tap() { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }

    private func makePlayer(_ name: String) -> AVAudioPlayer? {
        guard let url = Assets.url(name, "wav", folder: "Sounds") else { return nil }
        do {
            let audio = AVAudioSession.sharedInstance()
            try audio.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            return try AVAudioPlayer(contentsOf: url)
        } catch { return nil }
    }
}

@MainActor
final class MotionReader: ObservableObject {
    @Published private(set) var lean: Double = 0
    @Published private(set) var faceDown = false
    private let manager = CMMotionManager()
    var available: Bool { manager.isAccelerometerAvailable }

    func start() {
        guard available, !manager.isAccelerometerActive else { return }
        manager.accelerometerUpdateInterval = 1.0 / 20
        manager.startAccelerometerUpdates(to: .main) { [weak self] sample, _ in
            guard let g = sample?.acceleration else { return }
            Task { @MainActor in
                guard let self, self.manager.isAccelerometerActive else { return }
                let flat = abs(g.z) > 0.86
                let target = flat ? 0 : atan2(-g.x, max(0.1, abs(g.y))).bounded(-0.16...0.16)
                let value = self.lean + (target - self.lean) * 0.12
                if abs(self.lean - value) > 0.0008 { self.lean = value }
                let down = self.faceDown ? g.z > 0.72 : g.z > 0.86
                if down != self.faceDown { self.faceDown = down }
            }
        }
    }

    func stop() {
        manager.stopAccelerometerUpdates()
        lean = 0
        faceDown = false
    }
}

@MainActor
enum ScreenLease {
    private static var owners: Set<UUID> = []
    private static var original = false
    static func set(_ key: UUID, active: Bool) {
        let app = UIApplication.shared
        if active {
            if owners.isEmpty { original = app.isIdleTimerDisabled }
            owners.insert(key)
            app.isIdleTimerDisabled = true
        } else if owners.remove(key) != nil && owners.isEmpty {
            app.isIdleTimerDisabled = original
        }
    }
}
