package app.waqti.thameen

import org.junit.Assert.*
import org.junit.Test

class OpeningTest {
    @Test fun balanceAcrossSafeAreasAndRotation() {
        for (w in listOf(216, 296, 320, 375, 411, 580, 744, 852, 1024, 1366)) {
            for (h in listOf(181, 231, 312, 480, 540, 765, 810, 1130, 1280)) {
                for (j in 0..10) {
                    val frame = OpeningLayout(w.toFloat(), h.toFloat(), 1f, j / 10f)
                    assertTrue(frame.side > 0 && frame.top >= 0)
                    assertTrue(frame.shift + frame.side / 2 <= w / 2f)
                    assertTrue(frame.controlsWidth / 2 + frame.shift <= w / 2f)
                    assertTrue(frame.top + frame.height <= h)
                    if (j == 0 && frame.showCredit) assertTrue(frame.top + frame.height < h - frame.creditMargin - 32)
                    if (!frame.wide) assertTrue(frame.controlsTop > frame.top + frame.height)
                    if (frame.wide && j == 10) assertTrue(2 * frame.shift > (frame.side + frame.controlsWidth) / 2)
                }
            }
        }
    }

    /** every phone and tablet, and every moment of the drawing: the hourglass at first and the whole mark at last are never cut */
    @Test fun theOpeningKeepsTheWholeMarkInSight() {
        for ((w, h) in listOf(320 to 480, 320 to 568, 360 to 640, 280 to 653, 360 to 800, 412 to 915, 360 to 840, 673 to 841, 600 to 1024, 834 to 1194, 1280 to 800, 1024 to 768, 780 to 360, 915 to 412)) {
            for (moment in listOf(0f, 1.5f, 1.8f, 2.2f, 2.6f, 2.95f, 3.3f, 5f)) {
                val eye = OpeningEye(w * 3f, h * 3f, moment)
                val whole = moment >= 2.95f
                val at = "$w x $h at $moment"
                assertTrue("$at top", eye.py(40f) >= 0)
                assertTrue("$at bottom", eye.py(if (whole) 1520f else 770f) <= h * 3f)
                assertTrue("$at left", eye.px(if (whole) 75f else 375f) >= 0)
                assertTrue("$at right", eye.px(if (whole) 1190f else 830f) <= w * 3f)
            }
        }
    }
}
