import Foundation

/// The dial takes the space left after the actual button and caption heights have been measured.
/// None of those measurements depend on the dial's diameter.
struct ClockLayout: Equatable {
    let wide: Bool
    let compact: Bool
    let gap: CGFloat
    let inset: CGFloat
    let diameter: CGFloat
    let numeralSize: CGFloat
    let middleHeight: CGFloat
    let innerHeight: CGFloat
    let columnWidth: CGFloat

    init(size: CGSize, accessible: Bool, calm: Bool, full: Bool = false, header: CGFloat, caption: CGFloat, controls: CGFloat) {
        let width = max(0, size.width)
        let height = max(0, size.height)
        wide = !calm && !accessible && width >= 570 && width > height
        compact = height < 735
        gap = compact ? 6 : 10
        inset = compact ? 7 : 12
        innerHeight = max(0, height - 2 * inset)
        columnWidth = wide ? max(0, (min(width, 1000) - 14) / 2) : min(width, full ? 720 : 530)
        let top = calm ? 0 : max(0, header) + gap
        let bottom = calm || wide ? 0 : max(0, controls) + gap
        middleHeight = max(0, innerHeight - top - bottom)
        let room = middleHeight - max(0, caption) - gap - 2
        let minimum: CGFloat = wide || height < 590 ? 100 : 140
        diameter = max(0, min(wide ? 370 : full ? 640 : 405, columnWidth * 0.94, max(minimum, room)))
        let preferred = min(columnWidth * 0.155, height * (wide ? 0.104 : 0.073))
        numeralSize = full ? min(96, max(34, preferred * 1.4)) : min(59, max(28, preferred))
    }
}
