package app.waqti.thameen

import kotlin.math.min

/** Geometry in the safe area, in dp. A single mark moves from the title to the goal picker. */
internal class OpeningLayout(w: Float, h: Float, fontScale: Float, setup: Float) {
    val wide = w >= 540f && w > h * 1.12f
    private val progress = setup.coerceIn(0f, 1f)
    private val first = minOf(266f, w * .56f, h * .355f)
    private val margin = min(54f, h * .054f)
    private val extra = (fontScale - 1f).coerceIn(0f, 1.2f) * 166f
    private val controls = 257f + extra
    private val last = if (wide) minOf(244f, w * .33f, h * .51f)
        else minOf(234f, w * .51f, ((h - controls - 56f) / 1.52f).coerceAtLeast(104f), h * .37f)
    val side = first + (last - first) * progress
    val word = side * .77f
    val gap = side * .075f
    val height = side + gap + word * 582f / 1050f
    val shift = if (wide) min(236f, w * .234f) * progress else 0f
    private val firstTop = h * .458f - first * .751f
    private val spacing = min(34f, h * .036f)
    private val lastTop = if (wide) (h - last * 1.502f) * .5f
        else ((h - last * 1.502f - spacing - controls) * .5f).coerceAtLeast(10f)
    val top = firstTop + (lastTop - firstTop) * progress
    val controlsTop = if (wide) ((h - controls) * .5f).coerceAtLeast(8f) else top + height + spacing
    val controlsWidth = min(402f, if (wide) w * .414f else (w - 48f).coerceAtLeast(0f))
    val creditMargin = margin
    val showCredit = h >= 226f && w >= 215f
}
