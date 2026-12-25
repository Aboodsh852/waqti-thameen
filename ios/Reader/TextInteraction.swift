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
    /// The page must not turn under a finger that is choosing words.
    var onSelecting: ((Bool) -> Void)?
    /// Takes the selection on to the next leaf, where there is one.
    var onContinue: (() -> Void)?
    var continues: (() -> Bool)?
    /// The selection of this leaf began on an earlier one.
    var carrying = false
    /// The selection came from a touch on a highlight. The next touch opens the tools, even where the highlight covers the middle of the page.
    private var byTouch = false
    private var clearedAt = Date.distantPast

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
        if byTouch || Date().timeIntervalSince(clearedAt) < 0.35 {
            byTouch = false
            clearedAt = .distantPast
            model.dropPick()
            model.center()
            return
        }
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
                    // A touch on a highlight chooses all of it: to change its colour, copy it or remove it.
                    let here = NSRange(location: rangeStart, length: view.attributedText.length)
                    if !model.chrome, point.x > view.bounds.width * 0.15, point.x < view.bounds.width * 0.85,
                       let ink = content.inks.values.first(where: { NSLocationInRange(index, $0) }) {
                        let part = NSIntersectionRange(ink, here)
                        view.becomeFirstResponder()
                        view.selectedRange = NSRange(location: part.location - rangeStart, length: part.length)
                        byTouch = true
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
        guard let model else { return }
        guard textView.selectedRange.length > 0 else {
            onSelecting?(false)
            carrying = false
            // the system clears the selection itself just before the touch is told to us
            if byTouch { byTouch = false; clearedAt = Date() }
            if model.holder === self {
                model.holder = nil
                model.carry = nil
                model.pick(nil)
            }
            selectionEnded?(textView)
            return
        }
        model.touch()
        if model.automatic { model.automatic = false }
        if carrying && textView.selectedRange.location > 0 { carrying = false }
        if !carrying { model.carry = nil }
        model.holder = self
        onSelecting?(true)
        model.unpick = { [weak self, weak textView] in
            guard let self, let textView else { return }
            textView.selectedRange = NSRange(location: 0, length: 0)
            self.textViewDidChangeSelection(textView)
        }
        model.goOn = onContinue
        model.pick(chosen, low: low(textView), far: far)
    }

    private var global: NSRange? {
        guard let view, view.selectedRange.length > 0 else { return nil }
        return NSRange(location: view.selectedRange.location + rangeStart, length: view.selectedRange.length)
    }

    var chosen: PassageSelection? {
        guard let content, let global else { return nil }
        if carrying, let carry = model?.carry { return carry.joined(content, end: NSMaxRange(global)) }
        return content.selection(global)
    }

    /// The selection ends in the last lines of the leaf, and the text goes on.
    private var far: Bool {
        guard let content, let global, let view, continues?() == true else { return false }
        let end = min(rangeStart + view.attributedText.length, content.bodyEnd)
        return NSMaxRange(global) <= end && end - NSMaxRange(global) < 90
    }

    private func low(_ view: UITextView) -> Bool {
        guard let end = view.selectedTextRange?.end, let window = view.window else { return false }
        return view.convert(view.caretRect(for: end), to: window).midY > window.bounds.height * 0.58
    }

    /// Leaves this leaf with the selection in hand.
    func leave() -> Bool {
        guard let model, let content, let global else { return false }
        model.carry = (carrying ? model.carry : nil)?.onward(content) ?? Carry(before: nil, content: content, start: global.location)
        model.holder = nil
        model.pick(nil)
        return true
    }

    /// Goes on with a selection from the leaf before, up to the end of the first sentence.
    func resume() {
        guard let view, let content, view.attributedText.length > 0, let run = content.positions.run(at: rangeStart),
              let body = content.leaves[run.page]?.paragraphs[safe: run.paragraph]?.text else { return }
        let sentence = PassageTools.scope(body, at: max(0, rangeStart - run.range.location), level: 1)
        let end = (NSMaxRange(sentence) + run.range.location - rangeStart).bounded(1...view.attributedText.length)
        carrying = true
        view.becomeFirstResponder()
        view.selectedRange = NSRange(location: 0, length: end)
        textViewDidChangeSelection(view)
    }

    func textView(_ textView: UITextView, editMenuForTextIn range: NSRange,
                  suggestedActions: [UIMenuElement]) -> UIMenu? {
        // The bar of colours has all that is done with a selection, so the system's own menu stays away.
        UIMenu(children: [])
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
