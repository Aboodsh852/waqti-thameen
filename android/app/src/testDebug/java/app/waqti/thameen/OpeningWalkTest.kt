package app.waqti.thameen

import android.app.Application
import android.graphics.Bitmap
import android.graphics.Canvas
import android.os.Looper
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.lifecycle.ViewModelProvider
import androidx.test.core.app.ActivityScenario
import androidx.test.core.app.ApplicationProvider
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
class OpeningWalkTest {
    init { rehearsal = { obj("none" to true) } }
    @get:Rule val c = createEmptyComposeRule()
    private lateinit var activity: MainActivity
    private var scene: ActivityScenario<MainActivity>? = null
    @After fun done() { scene?.close(); rehearsal = null }

    private fun tick(ms: Long = 48) {
        c.mainClock.advanceTimeBy(ms)
        shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(ms))
        Thread.sleep(6)
    }
    private fun shot(s: String) {
        val v = activity.window.decorView
        val b = Bitmap.createBitmap(v.width, v.height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(b)
        android.view.inspector.WindowInspector.getGlobalWindowViews().filter { it.width > 0 }.forEachIndexed { i, view ->
            if (i != 0) canvas.drawColor(0x66000000)
            view.draw(canvas)
        }
        File("build/reader-qa/$s.png").apply { parentFile?.mkdirs() }.outputStream().use { b.compress(Bitmap.CompressFormat.PNG, 96, it) }
        b.recycle()
    }

    // The shelf is written before the activity starts, so every case is a real cold start.
    private fun launch(returning: Boolean = false) {
        c.mainClock.autoAdvance = false
        // The view model factory is a static singleton that keeps the first case's Application, and with it that case's shelf.
        val factory = ViewModelProvider.AndroidViewModelFactory::class.java
        factory.declaredFields.single { java.lang.reflect.Modifier.isStatic(it.modifiers) && it.type == factory }.apply { isAccessible = true }.set(null, null)
        val app = ApplicationProvider.getApplicationContext<Application>()
        val shelf = obj("hello" to returning, "goal" to if (returning) 35 else 20, "readingSky" to 0, "glass" to 5, "readingSand" to 0)
        app.getSharedPreferences("shelf-guest", 0).edit().clear().putString("data", shelf.toString()).commit()
        scene = ActivityScenario.launch(MainActivity::class.java).onActivity { activity = it }
    }

    private fun walk(name: String, record: Boolean = false, skip: Boolean = false) {
        launch()
        val title = c.onNodeWithContentDescription("وقتي ثمين")
        val goal = c.onNodeWithContentDescription("هدف القراءة اليومي بالدقائق")
        if (skip) {
            // a finger on the screen changes nothing: the film is seen whole
            tick(480)
            title.performTouchInput { down(center); up() }
            repeat(25) { tick(96) }
            title.assertExists()
            repeat(20) { tick(96) }
        } else {
            val film = record && System.getenv("WAQTI_CAPTURE_OPENING") == "1"
            val interval = if (film) 32 else 96
            repeat(4800 / interval) { i ->
                tick(interval.toLong())
                if (film)
                    shot("opening-film/%03d".format(java.util.Locale.ROOT, i))
                if (i == 480 / interval) shot(name + "-turn")
                if (i == 1440 / interval) {
                    title.assertExists()
                    shot(name)
                }
            }
        }
        title.assertDoesNotExist()
        // the initiative, then the place it began in, then the goal
        c.onNodeWithText("نقرأ الكتاب معًا").assertExists()
        shot(name + "-initiative")
        c.onNodeWithText("التالي").assertIsDisplayed().performClick()
        repeat(16) { tick() }
        c.onNodeWithContentDescription("ركوة ومحبرة").assertExists()
        shot(name + "-place")
        c.onNodeWithText("التالي").assertIsDisplayed().performClick()
        repeat(16) { tick() }
        // two questions: what he likes, and what kind of reader he is
        c.onNodeWithText("ماذا تحب أن تقرأ؟").assertExists()
        for (t in listOf("السيرة والتاريخ", "الأدب واللغة", "الفقه", "الفقه")) { c.onNode(hasText(t) and isToggleable()).performScrollTo().performClick(); repeat(6) { tick() } }
        c.onNode(hasText("الأدب واللغة") and isToggleable()).assertIsOn()
        c.onNode(hasText("الفقه") and isToggleable()).assertIsOff()
        shot(name + "-likes")
        c.onNodeWithText("التالي").assertIsDisplayed().performClick()
        repeat(16) { tick() }
        for (t in listOf("أبدأ الآن", "يُختم في أيام")) { c.onNode(hasText(t) and hasClickAction()).performScrollTo().performClick(); repeat(6) { tick() } }
        c.onNode(hasText("أبدأ الآن") and hasClickAction()).assertIsSelected()
        shot(name + "-reader")
        c.onNodeWithText("التالي").assertIsDisplayed().performClick()
        repeat(16) { tick() }
        c.onNodeWithText("التالي").assertDoesNotExist()
        shot(name + "-goal")
        goal.assertIsDisplayed()
        goal.performSemanticsAction(androidx.compose.ui.semantics.SemanticsActions.SetProgress) { it(35f) }
        tick(500)
        c.onNodeWithText("ابدأ").performScrollTo().performClick()
        tick(600)
        scene!!.onActivity {
            val store = ViewModelProvider(activity)[Library::class.java]
            Assert.assertEquals(35, store.goal)
            Assert.assertEquals(listOf(setOf(2, 4), 1, 1), store.taste.let { listOf(it.likes, it.reader, it.span) })
            Assert.assertTrue(store.flag("hello"))
        }
    }

    @Test(timeout = 360000)
    fun sameDayReturnsToTodayWithoutPromptingAgain() {
        launch(returning = true)
        tick(96)
        val title = c.onNodeWithTag("opening") // the first page carries the name too
        title.assertExists()
        repeat(30) { tick(96) }
        title.assertExists()
        repeat(18) { tick(96) }
        title.assertDoesNotExist()
        c.onNodeWithContentDescription("هدف القراءة اليومي بالدقائق").assertDoesNotExist()
        scene!!.onActivity {
            val store = ViewModelProvider(activity)[Library::class.java]
            Assert.assertEquals(35, store.goal)
        }
    }

    @Test(timeout = 540000) fun phone() = walk("title-phone", record = true)

    @Test(timeout = 360000)
    @Config(qualifiers = "ar-rJO-ldrtl-w320dp-h568dp-xhdpi")
    fun compact() = walk("title-small")

    @Test(timeout = 360000)
    @Config(qualifiers = "ar-rJO-ldrtl-w780dp-h360dp-land-xhdpi")
    fun landscape() = walk("title-land")

    @Test(timeout = 360000)
    @Config(qualifiers = "ar-rJO-ldrtl-w834dp-h1194dp-mdpi")
    fun tablet() = walk("title-tablet")

    @Test(timeout = 360000) fun aTouchNeverCutsItShort() = walk("title-skip", skip = true)
}
