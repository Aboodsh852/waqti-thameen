import UIKit

@MainActor
final class TextInteraction: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate {
    private weak var model: ReaderModel?
    private weak var view: UITextView?
    var content: TypesetPage?
    var rangeStart = 0
    var onScroll: ((UITextView) -> Void)?
    var onRelease: ((UITextView) -> Void)?
    var selectionEnded: ((UITextView) -> Void)?
    var onEdge: ((Int) -> Void)?

    init(_ view: UITextView, model: ReaderModel) {
        self.model = model
        self.view = view
        super.init()
        view.isEditable = false
        view.isSelectable = true
        view.isOpaque = false
        view.backgroundColor = .clear
        view.semanticContentAttribute = .forceRightToLeft
        view.textContainer.lineFragmentPadding = 0
        view.textContainerInset = .zero
        view.contentInsetAdjustmentBehavior = .never
        view.linkTextAttributes = [:]
        view.delegate = self
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped(_:)))
        tap.cancelsTouchesInView = false
        tap.delegate = self
        view.addGestureRecognizer(tap)
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        !(otherGestureRecognizer is UIPanGestureRecognizer)
    }

    @objc private func tapped(_ recognizer: UITapGestureRecognizer) {
        guard let model, let view, recognizer.state == .ended else { return }
        model.touch()
        if view.selectedRange.length > 0 { return }
        let point = recognizer.location(in: view)
        let local = CGPoint(x: point.x - view.textContainerInset.left, y: point.y - view.textContainerInset.top)
        let manager = view.layoutManager
        if let content, manager.numberOfGlyphs > 0 {
            let glyph = manager.glyphIndex(for: local, in: view.textContainer, fractionOfDistanceThroughGlyph: nil)
            if glyph < manager.numberOfGlyphs {
                let bounds = manager.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: view.textContainer)
                let index = rangeStart + manager.characterIndexForGlyph(at: glyph)
                if bounds.insetBy(dx: -6, dy: -5).contains(local), let spot = content.spot(index),
                   let leaf = content.leaves[spot.page], let p = leaf.paragraphs[safe: spot.paragraph] {
                    if let note = PassageTools.footnote(in: leaf, paragraph: spot.paragraph, offset: spot.offset) {
                        model.panel = .foot(note)
                        return
                    }
                    if let link = p.styles.first(where: { $0.kind.hasPrefix("n") && NSLocationInRange(spot.offset, $0.range) }),
                       let id = Int(link.kind.dropFirst()) {
                        model.panel = .narrator(id)
                        return
                    }
                }
            }
        }
        if !model.chrome, let onEdge, point.x < view.bounds.width * 0.15 { onEdge(1) }
        else if !model.chrome, let onEdge, point.x > view.bounds.width * 0.85 { onEdge(-1) }
        else { model.center() }
    }

    func textViewDidChangeSelection(_ textView: UITextView) {
        if textView.selectedRange.length > 0 {
            model?.touch()
            if model?.automatic == true { model?.automatic = false }
        } else {
            selectionEnded?(textView)
        }
    }

    func textView(_ textView: UITextView, editMenuForTextIn range: NSRange,
                  suggestedActions: [UIMenuElement]) -> UIMenu? {
        guard range.location != NSNotFound, range.length > 0, let content else { return nil }
        let global = NSRange(location: range.location + rangeStart, length: range.length)
        guard let selection = content.selection(global), !selection.text.isEmpty else { return nil }
        let quote = UIAction(title: "اقتبس", image: UIImage(systemName: "highlighter")) { [weak self] _ in
            self?.select(selection)
        }
        let more = UIAction(title: "معنى وبحث", image: UIImage(systemName: "text.magnifyingglass")) { [weak self] _ in
            var word = selection
            word.startWithWord = true
            self?.select(word)
        }
        return UIMenu(children: [quote, more] + suggestedActions)
    }

    private func select(_ selection: PassageSelection) {
        view?.resignFirstResponder()
        model?.touch()
        model?.panel = .selected(selection)
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        model?.touch()
        if model?.automatic == true { model?.automatic = false }
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard let view else { return }
        if scrollView.isDragging { model?.touch() }
        onScroll?(view)
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { if let view { onRelease?(view) } }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate, let view { onRelease?(view) }
    }

    static func character(atTop view: UITextView) -> Int {
        let point = CGPoint(x: max(1, view.bounds.width - view.textContainerInset.right - 6),
                            y: max(0, view.contentOffset.y - view.textContainerInset.top + 12))
        let manager = view.layoutManager
        guard manager.numberOfGlyphs > 0 else { return 0 }
        let glyph = manager.glyphIndex(for: point, in: view.textContainer, fractionOfDistanceThroughGlyph: nil)
        guard glyph < manager.numberOfGlyphs else { return max(0, view.attributedText.length - 1) }
        var range = NSRange()
        _ = manager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: &range)
        return manager.characterRange(forGlyphRange: range, actualGlyphRange: nil).location
    }

    static func line(at index: Int, view: UITextView) -> CGFloat {
        let manager = view.layoutManager
        manager.ensureLayout(for: view.textContainer)
        guard view.attributedText.length > 0 else { return 0 }
        let character = index.bounded(0...(view.attributedText.length - 1))
        let glyph = manager.glyphIndexForCharacter(at: character)
        guard glyph < manager.numberOfGlyphs else { return 0 }
        return manager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil).minY
    }
}
