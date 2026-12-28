package app.waqti.thameen

import android.app.Application
import android.graphics.Bitmap
import android.graphics.Canvas
import android.os.Looper
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.lifecycle.ViewModelProvider
import org.junit.*
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.*
import java.io.File
import java.time.Duration

/** No live calls. Check both the small screen and the landscape arrangement with actual Compose. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class, qualifiers = "ar-rJO-ldrtl-w411dp-h891dp-xhdpi")
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ClockWalkTest {
    init { rehearsal = { obj("none" to true) } }
    @get:Rule val c = createAndroidComposeRule<MainActivity>()
    @After fun done() { rehearsal = null }

    private fun advance(n: Int = 16) = repeat(n) {
        c.mainClock.advanceTimeBy(96)
        shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(96))
        Thread.sleep(8)
    }
    private fun nodes(s: String) = c.onAllNodes(hasText(s) or hasContentDescription(s), useUnmergedTree = true)
    private fun waitFor(s: String) {
        repeat(50) {
            if (nodes(s).fetchSemanticsNodes(false).isNotEmpty()) return
            advance(2)
        }
        error("Missing $s")
    }
    private fun tap(s: String) {
        waitFor(s)
        nodes(s)[0].performTouchInput { click() }
        advance(11)
    }
    private fun shot(s: String) {
        val v = c.activity.window.decorView
        val b = Bitmap.createBitmap(v.width, v.height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(b)
        android.view.inspector.WindowInspector.getGlobalWindowViews().filter { it.width > 0 }.forEachIndexed { i, view ->
            if (i != 0) canvas.drawColor(0x66000000)
            view.draw(canvas)
        }
        File("build/reader-qa/$s.png").apply { parentFile?.mkdirs() }.outputStream().use { b.compress(Bitmap.CompressFormat.PNG, 96, it) }
        b.recycle()
    }

    private fun launch(minutes: Int): Library {
        c.mainClock.autoAdvance = false
        lateinit var s: Library
        c.runOnUiThread {
            s = ViewModelProvider(c.activity)[Library::class.java]
            // Each simulated configuration has the same guest shelf. Seed it explicitly.
            s.set("readingSky",0)
            s.set("glass",5)
            s.set("readingSand",0)
            for (i in 1L..6L) s.set("min-" + s.day.minusDays(i), 0)
            s.set("min-" + s.day, minutes)
            s.set("goal",20)
        }
        advance(70)
        repeat(2) { if (nodes("تخطَّ").fetchSemanticsNodes(false).isNotEmpty()) { tap("تخطَّ"); advance(24) } } // the introduction, then the two questions
        if (nodes("ابدأ").fetchSemanticsNodes(false).isNotEmpty()) { shot("welcome-" + minutes); tap("ابدأ") }
        advance(23)
        waitFor("ساعة القراءة")
        return s
    }

    @Test(timeout = 690000) fun inspectWithoutSpendingOrResetting() {
        val s=launch(9)
        tap("ساعة القراءة")
        waitFor("الساعات والرمل")
        shot("quiet26")
        tap("الساعات والرمل")
        waitFor("الرمل")
        advance(12)
        shot("studio26")
        tap("الرمل")
        tap("غبار النجوم")
        waitFor("العودة إلى اختياري")
        shot("sand-locked26")
        Assert.assertEquals(0,s.chosenGlass.sand)
        c.runOnUiThread { Assert.assertFalse(s.dressClock(4,3)) }
        tap("الرمل المضيء")
        advance(12)
        shot("sand26")
        tap("اعتمد المظهر")
        advance()
        Assert.assertEquals(1,s.chosenGlass.sand)
        Assert.assertEquals(5,s.chosenGlass.kind)
        shot("luminous26")
        tap("اقلب الساعة لبدء القراءة")
        advance(23)
        waitFor("توقّف")
        org.robolectric.shadows.ShadowSystemClock.advanceBy(Duration.ofSeconds(610))
        advance()
        shot("thread26")
        tap("الساعات والرمل")
        tap("مدار القمر")
        tap("اعتمد المظهر")
        advance()
        Assert.assertEquals(4,s.chosenGlass.kind)
        Assert.assertEquals(1,s.chosenGlass.sand)
        waitFor("توقّف")
        shot("moon26")
        tap("أنهِ الجلسة")
        advance(25)
        waitFor("تمّ")
        Assert.assertTrue(s.allMinutes in 19..21)
        // ما كان مفتوحًا بالسلّم القديم بقي، والجديد لا يُفتح بعشر دقائق
        Assert.assertTrue(s.owns("g4") && s.owns("s1") && !s.owns("s2") && !s.owns("g1"))
        shot("reward26")
    }

    @Test(timeout = 690000) fun quickSessionAndSky() {
        val s=launch(17)
        c.runOnUiThread { s.set("min-" + s.day.minusDays(1),70) }
        advance()
        shot("quick-home")
        tap("جلسة ٣ د")
        waitFor("ضُبطت المدة")
        shot("quick")
        tap("سماء القراءة")
        tap("أضواء الشمال")
        advance()
        shot("locked")
        Assert.assertEquals(0,s.sky)
        tap("فجر الوادي")
        Assert.assertEquals(1,s.sky)
        tap("العودة للساعة")
        advance()
        waitFor("ابدأ")
        shot("dawn")
        tap("اقلب الساعة لبدء القراءة")
        advance(23)
        waitFor("توقّف")
        org.robolectric.shadows.ShadowSystemClock.advanceBy(Duration.ofSeconds(177))
        advance(17)
        tap("أنهِ الجلسة")
        advance(28)
        waitFor("استخدمها")
        shot("reward")
        tap("استخدمها")
        Assert.assertEquals(3,s.sky)
        tap("تمّ")
        advance(18)
        shot("northern-home")
        Assert.assertEquals(20,s.minutes)
        Assert.assertEquals(90,s.allMinutes)
        tap("ساعة القراءة")
        waitFor("تحديد مدة الجلسة")
        shot("northern")
        tap("تحديد مدة الجلسة")
        advance()
        shot("duration")
        c.onAllNodes(hasSetTextAction())[0].performTextReplacement("١١")
        tap("ضبط المدة")
        advance()
        waitFor(clock(660))
        tap("سماء القراءة")
        tap("شفق الرّمّان")
        Assert.assertEquals(2,s.sky)
        tap("العودة للساعة")
        advance()
        shot("pomegranate")
    }

    @Config(qualifiers = "ar-rJO-ldrtl-w320dp-h568dp-xhdpi")
    @Test(timeout = 420000) fun compact() {
        launch(6)
        shot("compact-home")
        tap("ساعة القراءة")
        waitFor("خيارات الجلسة")
        shot("compact-clock")
        nodes("ابدأ")[0].assertIsDisplayed()
        tap("ابدأ")
        advance(22)
        waitFor("توقّف")
        shot("compact-run")
    }

    @Config(qualifiers = "ar-rJO-ldrtl-w780dp-h360dp-land-xhdpi")
    @Test(timeout = 420000) fun wide() {
        val s=launch(36)
        c.runOnUiThread { s.set("readingSky",2) }
        advance()
        shot("wide-home")
        tap("ساعة القراءة")
        waitFor("خيارات الجلسة")
        shot("wide-clock")
        nodes("ابدأ")[0].assertIsDisplayed()
        tap("ابدأ")
        advance(22)
        waitFor("توقّف")
        shot("wide-run")
    }
}
