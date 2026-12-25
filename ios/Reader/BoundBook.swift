import SwiftUI
import UIKit

private struct PageID: Hashable {
    let page: Int
    let part: Int
}

private struct PreparedLeaf {
    let leaf: Leaf
    let content: TypesetPage
    let cuts: [NSRange]

    func part(for spot: Spot, preferMark: Bool) -> Int {
        let offset = preferMark ? content.mark?.location ?? content.positions.index(at: spot) : content.positions.index(at: spot)
        return cuts.firstIndex { NSLocationInRange(offset, $0) } ?? 0
    }
}

private struct PaperGeometry: Equatable {
    let size: CGSize
    let margin: CGFloat
    let frame: Bool
    var top: CGFloat { frame ? 44 : 19 }
    var foot: CGFloat { frame ? 37 : 25 }
    var area: CGSize {
        CGSize(width: max(42, size.width - margin * 2), height: max(54, size.height - top - foot))
    }
    var body: CGRect { CGRect(origin: CGPoint(x: margin, y: top), size: area) }
}

struct BoundBook: UIViewControllerRepresentable {
    let model: ReaderModel
    let store: Store
    let settings: TextSettings
    let size: CGSize
    let window: [Int: Leaf]
    let jump: Int
    let revision: Int
    let reduced: Bool

    func makeCoordinator() -> Coordinator { Coordinator(model: model, store: store) }

    func makeUIViewController(context: Context) -> UIPageViewController {
        let options: [UIPageViewController.OptionsKey: Any] = [
            .spineLocation: NSNumber(value: UIPageViewController.SpineLocation.max.rawValue)
        ]
        let pager = UIPageViewController(transitionStyle: reduced ? .scroll : .pageCurl,
                                         navigationOrientation: .horizontal, options: reduced ? nil : options)
        pager.view.semanticContentAttribute = .forceRightToLeft
        if !reduced { pager.isDoubleSided = false }
        pager.dataSource = context.coordinator
        pager.delegate = context.coordinator
        context.coordinator.pager = pager
        context.coordinator.apply(self)
        for gesture in pager.gestureRecognizers where gesture is UITapGestureRecognizer { gesture.isEnabled = false }
        return pager
    }

    func updateUIViewController(_ pager: UIPageViewController, context: Context) {
        context.coordinator.apply(self)
    }

    static func dismantleUIViewController(_ pager: UIPageViewController, coordinator: Coordinator) {
        pager.dataSource = nil
        pager.delegate = nil
        coordinator.invalidate()
    }

    @MainActor
    final class Coordinator: NSObject, UIPageViewControllerDataSource, UIPageViewControllerDelegate {
        let model: ReaderModel
        let store: Store
        weak var pager: UIPageViewController?
        private var leaves = [Int: PreparedLeaf]()
        private var lastSettings: TextSettings?
        private var layout: PaperGeometry?
        private var lastJump = -1
        private var revision = -1
        private var transitioning = false
        private var waiting: BoundBook?
        private var visible: PageID?

        init(model: ReaderModel, store: Store) {
            self.model = model
            self.store = store
        }

        func invalidate() { model.leafTurn = nil; waiting = nil }

        func apply(_ book: BoundBook) {
            guard let pager, book.size.width > 2 && book.size.height > 2 else { return }
            if transitioning { waiting = book; return }
            let margin = min(CGFloat(book.settings.paper.margin), book.size.width * 0.16)
            let measured = PaperGeometry(size: book.size, margin: margin, frame: book.settings.paper.frame)
            let changed = layout != measured || book.settings != lastSettings
            let seek = lastJump != book.jump
            if !changed && revision == book.revision && !seek && visible != nil { return }
            lastJump = book.jump
            revision = book.revision
            if changed {
                leaves.removeAll()
                layout = measured
                lastSettings = book.settings
            }
            leaves = leaves.filter { book.window[$0.key] == $0.value.leaf }
            for (n, leaf) in book.window where leaves[n] == nil {
                var settings = book.settings
                if n != model.page && !settings.mark.isEmpty {
                    settings = TextSettings(paper: settings.paper, title: settings.title, author: settings.author,
                                            quotes: settings.quotes, mark: "", match: settings.match, category: settings.category)
                }
                let composed = Typesetter.compose([leaf], settings: settings)
                let cuts = Typesetter.paginate(composed, area: measured.area)
                leaves[n] = PreparedLeaf(leaf: leaf, content: composed, cuts: cuts)
            }
            guard let selected = leaves[model.page] else { return }
            let part = selected.part(for: model.spot, preferMark: seek)
            let target = PageID(page: model.page, part: part)
            guard changed || seek || visible == nil || visible?.page != model.page else { return }
            guard let vc = controller(target) else { return }
            visible = target
            pager.view.backgroundColor = UIColor(rgb: book.settings.paper.style.background)
            pager.setViewControllers([vc], direction: .forward, animated: false)
            model.leafTurn = { [weak self] step in self?.turn(step) }
            if seek && selected.content.mark != nil {
                let request = book.jump
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.model.jump == request, self.visible == target else { return }
                    self.model.move(vc.location, store: self.store)
                }
            }
        }

        private func controller(_ id: PageID) -> BoundLeafController? {
            guard let page = leaves[id.page], page.cuts.indices.contains(id.part),
                  let layout, let lastSettings else { return nil }
            let child = BoundLeafController(key: id, page: page, layout: layout, style: lastSettings, model: model)
            child.edge = { [weak self] by in self?.turn(by) }
            child.selecting = { [weak self] on in
                for gesture in self?.pager?.gestureRecognizers ?? [] where gesture is UIPanGestureRecognizer { gesture.isEnabled = !on }
            }
            child.follows = { [weak self] in self?.neighbor(id, by: 1) != nil }
            child.carry = { [weak self, weak child] in if let child { self?.carry(from: child) } }
            return child
        }

        /// The selection goes on to the next leaf, which opens under it.
        private func carry(from child: BoundLeafController) {
            guard !transitioning, let pager, let target = neighbor(child.key, by: 1), let next = controller(target),
                  child.interaction?.leave() == true else { return }
            transitioning = true
            pager.setViewControllers([next], direction: .forward, animated: !UIAccessibility.isReduceMotionEnabled) { [weak self] _ in
                Task { @MainActor in
                    self?.finish(completed: true)
                    next.interaction?.resume()
                }
            }
        }

        private func neighbor(_ id: PageID, by: Int) -> PageID? {
            guard let page = leaves[id.page] else { return nil }
            if page.cuts.indices.contains(id.part + by) { return PageID(page: id.page, part: id.part + by) }
            guard let adjacent = leaves[id.page + by] else { return nil }
            return PageID(page: id.page + by, part: by == 1 ? 0 : max(0, adjacent.cuts.count - 1))
        }

        private func turn(_ step: Int) {
            guard !transitioning, let pager, let visible else { return }
            model.touch()
            guard let target = neighbor(visible, by: step), let next = controller(target) else {
                model.step(step, store: store)
                return
            }
            transitioning = true
            pager.setViewControllers([next], direction: step == 1 ? .forward : .reverse, animated: !UIAccessibility.isReduceMotionEnabled) { [weak self] _ in
                Task { @MainActor in self?.finish(completed: true) }
            }
        }

        private func finish(completed: Bool) {
            guard model.visible else { waiting = nil; transitioning = false; return }
            if completed && lastJump == model.jump, let leaf = pager?.viewControllers?.first as? BoundLeafController {
                visible = leaf.key
                model.touch()
                if lastSettings?.paper.sound == true { Sensory.shared.paper() }
                model.move(leaf.location, store: store)
            }
            transitioning = false
            if let queued = waiting { waiting = nil; apply(queued) }
        }

        func pageViewController(_ pageViewController: UIPageViewController,
                                viewControllerBefore viewController: UIViewController) -> UIViewController? {
            guard let page = viewController as? BoundLeafController, let id = neighbor(page.key, by: -1) else { return nil }
            return controller(id)
        }

        func pageViewController(_ pageViewController: UIPageViewController,
                                viewControllerAfter viewController: UIViewController) -> UIViewController? {
            guard let page = viewController as? BoundLeafController, let id = neighbor(page.key, by: 1) else { return nil }
            return controller(id)
        }

        func pageViewController(_ pageViewController: UIPageViewController, willTransitionTo pendingViewControllers: [UIViewController]) {
            transitioning = true
            model.touch()
        }

        func pageViewController(_ pageViewController: UIPageViewController, didFinishAnimating finished: Bool,
                                previousViewControllers: [UIViewController], transitionCompleted completed: Bool) {
            finish(completed: completed)
        }

        func pageViewController(_ pageViewController: UIPageViewController,
                                spineLocationFor orientation: UIInterfaceOrientation) -> UIPageViewController.SpineLocation {
            pageViewController.transitionStyle == .pageCurl ? .max : .none
        }
    }
}

@MainActor
private final class BoundLeafController: UIViewController {
    let key: PageID
    let page: PreparedLeaf
    let layout: PaperGeometry
    let style: TextSettings
    let model: ReaderModel
    let text = UITextView(usingTextLayoutManager: false)
    var edge: ((Int) -> Void)?
    var selecting: ((Bool) -> Void)?
    var follows: (() -> Bool)?
    var carry: (() -> Void)?
    private(set) var interaction: TextInteraction?
    private let header = UILabel()
    private let footer = UILabel()
    private let frame = UIView()

    var location: Spot {
        let range = page.cuts[key.part]
        return page.content.spot(range.location) ?? Spot(page: key.page)
    }

    init(key: PageID, page: PreparedLeaf, layout: PaperGeometry, style: TextSettings, model: ReaderModel) {
        self.key = key
        self.page = page
        self.layout = layout
        self.style = style
        self.model = model
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        let colors = style.paper.style
        view.backgroundColor = UIColor(rgb: colors.background)
        view.semanticContentAttribute = .forceRightToLeft
        frame.layer.borderColor = UIColor(rgb: 0xBA954E, alpha: 0.63).cgColor
        frame.layer.borderWidth = 0.7
        frame.isUserInteractionEnabled = false
        frame.isHidden = !layout.frame
        view.addSubview(frame)
        header.text = page.leaf.title.or(style.title)
        header.font = UIFont(name: "KFGQPCKSARegular-Bold", size: 15) ?? .boldSystemFont(ofSize: 15)
        header.textAlignment = .center
        header.textColor = UIColor(rgb: colors.lead)
        header.lineBreakMode = .byTruncatingTail
        header.isHidden = !layout.frame
        view.addSubview(header)
        let part = page.cuts.count > 1 ? "  ·  \(ar(key.part + 1)) / \(ar(page.cuts.count))" : ""
        footer.text = "◆   \(page.leaf.place)\(part)   ◆"
        footer.textAlignment = .center
        footer.textColor = UIColor(rgb: colors.muted)
        footer.font = UIFont(name: "IBMPlexSansArabic-Regular", size: 12) ?? .systemFont(ofSize: 12)
        view.addSubview(footer)
        let range = page.cuts[key.part]
        let agent = TextInteraction(text, model: model)
        agent.content = page.content
        agent.rangeStart = range.location
        agent.onEdge = { [weak self] by in self?.edge?(by) }
        agent.onSelecting = { [weak self] on in self?.selecting?(on) }
        agent.continues = { [weak self] in self?.follows?() ?? false }
        agent.onContinue = { [weak self] in self?.carry?() }
        interaction = agent
        text.tintColor = UIColor(rgb: colors.lead)
        text.attributedText = page.content.text.attributedSubstring(from: range)
        text.alwaysBounceVertical = false
        text.showsVerticalScrollIndicator = false
        view.addSubview(text)
        if text.attributedText.length == 0 {
            text.text = "صفحة خالية من النص"
            text.textColor = UIColor(rgb: colors.muted)
            text.textAlignment = .center
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let size = view.bounds.size
        let area = PaperGeometry(size: size, margin: layout.margin, frame: layout.frame)
        frame.frame = view.bounds.insetBy(dx: max(5, layout.margin * 0.43), dy: 9)
        header.frame = CGRect(x: layout.margin, y: 11, width: area.area.width, height: 28)
        footer.frame = CGRect(x: layout.margin, y: max(0, size.height - area.foot), width: area.area.width, height: 24)
        text.frame = area.body
        text.isScrollEnabled = text.sizeThatFits(CGSize(width: area.area.width, height: .greatestFiniteMagnitude)).height > area.area.height + 1
    }
}
