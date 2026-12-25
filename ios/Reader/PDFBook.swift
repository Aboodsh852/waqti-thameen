import SwiftUI
import PDFKit

struct PDFBook: UIViewRepresentable {
    let model: ReaderModel
    let store: Store
    let document: PDFDocument
    let target: Int
    let jump: Int
    let zoom: Bool
    let mark: String
    let highlights: [ReadingQuote]
    let match: BookMatch?

    func makeCoordinator() -> Coordinator { Coordinator(model: model, store: store) }

    func makeUIView(context: Context) -> PDFView {
        let pdf = PDFView()
        pdf.backgroundColor = .clear
        pdf.displaysRTL = true
        pdf.displayMode = zoom ? .singlePageContinuous : .singlePage
        pdf.displayDirection = zoom ? .vertical : .horizontal
        pdf.displaysPageBreaks = zoom
        if !zoom { pdf.usePageViewController(true, withViewOptions: nil) }
        pdf.document = document
        pdf.autoScales = true
        context.coordinator.attach(to: pdf)
        return pdf
    }

    func updateUIView(_ pdf: PDFView, context: Context) { context.coordinator.update(self, view: pdf) }
    static func dismantleUIView(_ view: PDFView, coordinator: Coordinator) { coordinator.detach() }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        let model: ReaderModel
        let store: Store
        private weak var pdf: PDFView?
        private var lastJump = -1
        private var currentPage = -1
        private var highlightedPage = -1
        private var lastQuotes: [ReadingQuote] = []
        private var lastMatch: BookMatch?
        private var lastMark = ""
        private var seeking = false

        init(model: ReaderModel, store: Store) { self.model = model; self.store = store }

        func attach(to view: PDFView) {
            pdf = view
            let tap = UITapGestureRecognizer(target: self, action: #selector(tapped(_:)))
            tap.cancelsTouchesInView = false
            tap.delegate = self
            view.addGestureRecognizer(tap)
            let center = NotificationCenter.default
            center.addObserver(self, selector: #selector(pageChanged), name: .PDFViewPageChanged, object: view)
            center.addObserver(self, selector: #selector(selectionChanged), name: .PDFViewSelectionChanged, object: view)
            center.addObserver(self, selector: #selector(interacted), name: .PDFViewScaleChanged, object: view)
        }

        func detach() {
            NotificationCenter.default.removeObserver(self)
            pdf = nil
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool { true }

        @objc private func interacted() { model.touch() }

        @objc private func tapped(_ recognizer: UITapGestureRecognizer) {
            guard let pdf, recognizer.state == .ended else { return }
            model.touch()
            if pdf.currentSelection?.string?.trimmed.isEmpty == false { return }
            let p = recognizer.location(in: pdf)
            if store.paper.pdfMode == 0 && !model.chrome && p.x < pdf.bounds.width * 0.16 {
                model.step(1, store: store)
            } else if store.paper.pdfMode == 0 && !model.chrome && p.x > pdf.bounds.width * 0.84 {
                model.step(-1, store: store)
            } else { model.center() }
        }

        @objc private func pageChanged() {
            guard !seeking, let view = pdf, let doc = view.document, let page = view.currentPage else { return }
            let index = doc.index(for: page)
            guard index >= 0, index < doc.pageCount, index != currentPage else { return }
            currentPage = index
            DispatchQueue.main.async { [weak self] in
                guard let self, self.currentPage == index, !self.seeking, self.model.visible else { return }
                if self.model.page != index && self.store.paper.pdfMode == 0 && self.store.paper.sound {
                    Sensory.shared.paper()
                }
                self.model.touch()
                self.model.move(Spot(page: index), store: self.store)
            }
        }

        @objc private func selectionChanged() {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.model.visible else { return }
                let chosen = self.selection()
                if chosen != nil { self.model.touch() }
                self.model.unpick = chosen == nil ? nil : { [weak self] in self?.pdf?.setCurrentSelection(nil, animate: false) }
                self.model.goOn = nil
                self.model.pick(chosen)
            }
        }

        private func selection() -> PassageSelection? {
            guard let view = pdf, let selected = view.currentSelection, let text = selected.string?.trimmed,
                  !text.isEmpty, let source = selected.pages.first, let doc = view.document else { return nil }
            let number = doc.index(for: source)
            guard number >= 0, number < doc.pageCount else { return nil }
            var first: PassageSelection?
            for page in selected.pages {
                let index = doc.index(for: page)
                guard index >= 0, index < doc.pageCount, let body = page.string else { continue }
                let map = LocalTextIndex(body, page: index)
                for i in 0..<selected.numberOfTextRanges(on: page) {
                    let range = selected.range(at: i, on: page)
                    for part in map.fragments(in: range) {
                        if first == nil {
                            let local = NSRange(location: part.start, length: part.end - part.start)
                            first = PassageSelection(leaf: map.leaf, paragraph: part.paragraph, range: local)
                        } else {
                            first?.continuation.append(part)
                        }
                    }
                }
            }
            if let first { return first }
            let excerpt = Leaf(id: number + 1, printed: number + 1, paragraphs: [Paragraph(text: text)])
            return PassageSelection(leaf: excerpt, paragraph: 0, range: NSRange(location: 0, length: text.utf16.count))
        }

        func update(_ input: PDFBook, view: PDFView) {
            guard input.target >= 0, input.target < input.document.pageCount,
                  let page = input.document.page(at: input.target) else { return }
            let jump = input.jump != lastJump
            let changed = jump || highlightedPage != input.target || lastQuotes != input.highlights ||
                lastMatch != input.match || lastMark != input.mark
            if jump {
                lastJump = input.jump
                currentPage = input.target
                seeking = true
                view.go(to: page)
                DispatchQueue.main.async { [weak self, weak view] in
                    guard let self, self.lastJump == input.jump else { return }
                    if view?.currentPage !== page { view?.go(to: page) }
                    self.seeking = false
                }
            }
            guard changed else { return }
            highlightedPage = input.target
            lastQuotes = input.highlights
            lastMatch = input.match
            lastMark = input.mark
            let relevant = input.highlights.filter { quote in quote.fragments.contains { $0.page == input.target } }
            let hit = input.match.flatMap { $0.spot.page == input.target ? $0 : nil }
            if relevant.isEmpty && hit == nil && input.mark.isEmpty {
                view.highlightedSelections = []
                return
            }
            let source = page.string ?? ""
            let map = LocalTextIndex(source, page: input.target)
            var selections = [PDFSelection]()
            for q in relevant {
                for anchor in q.fragments where anchor.page == input.target {
                    let range = map.sourceRange(paragraph: anchor.paragraph, start: anchor.start, end: anchor.end, matching: anchor.text)
                        ?? PassageTools.locate(anchor.text, in: source)
                    if let range, let highlight = page.selection(for: range) {
                        highlight.color = UIColor(rgb: Ink.swatches[q.color], alpha: 0.4)
                        selections.append(highlight)
                    }
                }
            }
            let selected = hit.map { $0.text.slice($0.range) } ?? input.mark
            let exact = hit.flatMap {
                map.sourceRange(paragraph: $0.spot.paragraph, start: $0.spot.offset,
                                end: $0.spot.offset + $0.length, matching: selected)
            }
            if !selected.isEmpty, let found = exact ?? PassageTools.locate(selected, in: source),
               let focus = page.selection(for: found) {
                focus.color = UIColor(rgb: 0xF7C14F, alpha: 0.62)
                selections.append(focus)
                if jump && input.zoom { view.go(to: focus) }
            }
            view.highlightedSelections = selections
        }
    }
}
