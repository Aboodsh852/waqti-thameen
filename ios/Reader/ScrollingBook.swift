import SwiftUI
import UIKit

struct ScrollingBook: UIViewRepresentable {
    let model: ReaderModel
    let store: Store
    let settings: TextSettings
    let viewport: CGSize
    let window: [Int: Leaf]
    let jump: Int
    let automatic: Bool

    func makeCoordinator() -> Coordinator { Coordinator(model: model, store: store) }

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView(usingTextLayoutManager: false)
        context.coordinator.connect(view)
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) { context.coordinator.render(self, in: view) }

    static func dismantleUIView(_ view: UITextView, coordinator: Coordinator) {
        coordinator.stop()
        view.delegate = nil
    }

    @MainActor
    final class Coordinator: NSObject {
        let model: ReaderModel
        let store: Store
        weak var text: UITextView?
        private var interaction: TextInteraction?
        private var oldSettings: TextSettings?
        private var oldSize = CGSize.zero
        private var oldLeaves: [Leaf] = []
        private var oldJump = -1
        private var changing = false
        private var timer: Timer?
        private var lastTick: ContinuousClock.Instant?
        private var nextUpdate: ScrollingBook?
        private var pendingSpot: Spot?
        private var scheduled = false

        init(model: ReaderModel, store: Store) {
            self.model = model
            self.store = store
        }

        func connect(_ view: UITextView) {
            text = view
            view.showsVerticalScrollIndicator = false
            view.alwaysBounceVertical = true
            let interaction = TextInteraction(view, model: model)
            interaction.onScroll = { [weak self] view in self?.scrolled(view) }
            interaction.onRelease = { [weak self] view in
                guard let self else { return }
                if let update = self.nextUpdate {
                    self.nextUpdate = nil
                    self.render(update, in: view)
                }
                self.scrolled(view)
            }
            interaction.onEdge = { [weak self] by in
                guard let self, self.oldSettings?.paper.mode == 1 else { self?.model.center(); return }
                self.model.step(by, store: self.store)
            }
            self.interaction = interaction
            for direction: UISwipeGestureRecognizer.Direction in [.left, .right] {
                let gesture = UISwipeGestureRecognizer(target: self, action: #selector(swipe(_:)))
                gesture.direction = direction
                view.addGestureRecognizer(gesture)
            }
        }

        @objc private func swipe(_ gesture: UISwipeGestureRecognizer) {
            guard oldSettings?.paper.mode == 1 else { return }
            model.step(gesture.direction == .right ? 1 : -1, store: store)
        }

        func stop() {
            timer?.invalidate()
            timer = nil
            nextUpdate = nil
            lastTick = nil
        }

        func render(_ book: ScrollingBook, in view: UITextView) {
            guard book.viewport.width > 1 && book.viewport.height > 1 else { return }
            if book.automatic && timer == nil { beginTimer() }
            if !book.automatic && timer != nil { stop() }
            let flow = book.settings.paper.mode == 2
            let selected = model.page
            // A slow or unavailable page must never make the next two pages
            // look consecutive. Only display the unbroken range around the cursor.
            let ordered = ReadingWindow.pages(book.window, around: selected, continuous: flow)
            guard !ordered.isEmpty else { return }
            let seek = oldJump != book.jump
            let changed = oldSettings != book.settings || oldLeaves != ordered || oldSize != book.viewport
            guard changed || seek else { return }
            if !seek && (view.isDragging || view.isDecelerating) {
                nextUpdate = book
                return
            }
            changing = true
            defer { changing = false }
            var target = model.spot
            var withinLine: CGFloat = 0
            if !seek, let previous = interaction?.content, view.attributedText.length > 0 {
                let old = TextInteraction.character(atTop: view)
                if let s = previous.spot(old), ordered.contains(where: { $0.id == s.page + 1 }) {
                    target = s
                    withinLine = view.contentOffset.y - TextInteraction.line(at: old, view: view)
                }
            }
            let content = Typesetter.compose(ordered, settings: book.settings, flow: flow, markPage: selected)
            let side = min(CGFloat(book.settings.paper.margin), book.viewport.width * 0.16)
            view.textContainerInset = UIEdgeInsets(top: 10, left: side, bottom: 36, right: side)
            view.tintColor = UIColor(rgb: book.settings.paper.style.lead)
            view.frame.size = book.viewport
            view.attributedText = content.text
            interaction?.content = content
            oldJump = book.jump
            oldSettings = book.settings
            oldSize = book.viewport
            oldLeaves = ordered
            view.layoutIfNeeded()
            let mark = seek ? content.mark?.location : nil
            let destination = mark ?? content.positions.index(at: target)
            let y = TextInteraction.line(at: destination, view: view)
            let range = max(0, view.contentSize.height - view.bounds.height)
            let offset = (y + (mark == nil ? withinLine : -book.viewport.height * 0.22)).bounded(0...range)
            view.setContentOffset(CGPoint(x: 0, y: offset), animated: false)
            if let mark, let hit = content.spot(mark) {
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.model.jump == book.jump else { return }
                    self.model.move(hit, store: self.store)
                }
            }
        }

        private func scrolled(_ view: UITextView) {
            guard !changing, let doc = interaction?.content, !doc.positions.runs.isEmpty else { return }
            let top = TextInteraction.character(atTop: view)
            guard let at = doc.spot(top) else { return }
            pendingSpot = at
            if scheduled { return }
            scheduled = true
            let request = oldJump
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
                guard let self else { return }
                self.scheduled = false
                guard let pendingSpot = self.pendingSpot, self.model.visible,
                      self.model.jump == request, !self.changing else { return }
                self.model.move(pendingSpot, store: self.store)
            }
        }

        private func beginTimer() {
            lastTick = .now
            let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] timer in
                if self == nil { timer.invalidate(); return }
                Task { @MainActor in self?.scrollAutomatically() }
            }
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }

        private func scrollAutomatically() {
            guard let view = text, model.automatic, model.active, model.visible,
                  model.panel == nil, !view.isDragging, !changing else { return }
            let now = ContinuousClock.now
            let delta = (lastTick ?? now).duration(to: now).components
            lastTick = now
            let seconds = CGFloat((Double(delta.seconds) + Double(delta.attoseconds) / 1e18).bounded(0...0.08))
            let speed = CGFloat(6 + 5 * (oldSettings?.paper.rate ?? 4))
            let bottom = max(0, view.contentSize.height - view.bounds.height)
            let y = min(bottom, view.contentOffset.y + seconds * speed)
            if y >= bottom && view.contentOffset.y >= bottom - 0.5 {
                if let last = oldLeaves.last, last.id < model.count {
                    let index = max(model.page + 1, last.id - 1)
                    model.move(Spot(page: index), store: store, explicit: true)
                } else {
                    if let last = oldLeaves.last, model.page < last.id - 1 {
                        model.move(Spot(page: last.id - 1), store: store)
                    }
                    model.automatic = false
                    model.chrome = true
                }
            } else {
                view.setContentOffset(CGPoint(x: 0, y: y), animated: false)
            }
        }
    }
}
