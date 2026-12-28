package app.waqti.thameen

import android.app.Application
import android.graphics.Bitmap
import android.graphics.Canvas
import android.os.Looper
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.lifecycle.ViewModelProvider
import androidx.test.core.app.ActivityScenario
import androidx.test.core.app.ApplicationProvider
import org.json.JSONObject
import org.junit.*
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.*
import java.io.File
import java.time.Duration

/** «ركوة ومحبرة» as a reader finds it: the card at home, the page, its pictures, and facts that come from the server. No live calls. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class, qualifiers = "ar-rJO-ldrtl-w411dp-h891dp-xhdpi")
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class RakwaWalkTest {
    private var served: JSONObject? = null
    init { rehearsal = { path -> if (path == "rakwa") served ?: throw ServiceError("route") else obj("none" to true) } }
    @get:Rule val c = createEmptyComposeRule()
    private lateinit var activity: MainActivity
    private var scene: ActivityScenario<MainActivity>? = null
    @After fun done() { scene?.close(); rehearsal = null }

    private fun tick(times: Int = 1) = repeat(times) { c.mainClock.advanceTimeBy(48); shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(48)); Thread.sleep(6) }
    private fun shot(name: String) {
        val v = activity.window.decorView
        val b = Bitmap.createBitmap(v.width, v.height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(b)
        android.view.inspector.WindowInspector.getGlobalWindowViews().filter { it.width > 0 }.forEachIndexed { i, x -> if (i != 0) canvas.drawColor(0x66000000); x.draw(canvas) }
        File("build/reader-qa/$name.png").apply { parentFile?.mkdirs() }.outputStream().use { b.compress(Bitmap.CompressFormat.PNG, 96, it) }
        b.recycle()
    }
    private fun seen(text: String) = c.onAllNodes(hasText(text, true) or hasContentDescription(text, true), true).fetchSemanticsNodes(false).isNotEmpty()
    private fun tap(text: String) { c.onAllNodes(hasText(text) or hasContentDescription(text), true)[0].performTouchInput { click() }; tick(16) }
    /** performScrollTo waits for a clock that stands still here: a finger does it. */
    private fun look(text: String) { val h = activity.window.decorView.height; repeat(14) { if (c.onAllNodes(hasText(text), true).fetchSemanticsNodes(false).any { it.boundsInRoot.top > h * .1f && it.boundsInRoot.bottom < h * .82f && it.boundsInRoot.height > 0 }) return; drag(.70f, .46f) } }
    private fun drag(from: Float, to: Float) { c.onAllNodes(isRoot())[0].performTouchInput { swipe(Offset(width * .5f, height * from), Offset(width * .5f, height * to), 700) }; tick(16) }

    private fun open(name: String, dark: Boolean = false) {
        c.mainClock.autoAdvance = false
        ViewModelProvider.AndroidViewModelFactory::class.java.let { f -> f.declaredFields.single { java.lang.reflect.Modifier.isStatic(it.modifiers) && it.type == f }.apply { isAccessible = true }.set(null, null) }
        val app = ApplicationProvider.getApplicationContext<Application>()
        // the place is kept for the life of the app, and these cases share one: each begins as a first opening
        app.getSharedPreferences("rakwa", 0).edit().clear().commit()
        Rakwa::class.java.getDeclaredField("asked").apply { isAccessible = true }.setLong(Rakwa, 0)
        @Suppress("UNCHECKED_CAST") (Rakwa::class.java.getDeclaredField("place\$delegate").apply { isAccessible = true }.get(Rakwa) as androidx.compose.runtime.MutableState<Place?>).value = null
        app.getSharedPreferences("shelf-guest", 0).edit().clear().putString("data", obj("hello" to true, "goal" to 20, "theme" to if (dark) 2 else 1).toString()).commit()
        scene = ActivityScenario.launch(MainActivity::class.java).onActivity { activity = it }
        tick(110)
        tap("حسابي"); shot("$name-account")
        look("ركوة ومحبرة"); tap("ركوة ومحبرة"); tick(20)
        Assert.assertTrue("the page is open", seen("الطريق إليها"))
        shot("$name-page")
    }

    @Test(timeout = 540000) fun phone() {
        open("rakwa")
        repeat(5) { drag(.80f, .30f); shot("rakwa-page-${it + 2}") }
        for (t in listOf("المواعيد", "الموقع", "قارئ ركوة")) Assert.assertTrue(t, seen(t))
        repeat(7) { drag(.22f, .86f) }
        tap("قاعة الكتب في ركوة ومحبرة"); shot("rakwa-album"); Assert.assertTrue(seen("١ من ٨"))
        c.onAllNodes(isRoot())[0].performTouchInput { swipe(Offset(width * .2f, height * .5f), Offset(width * .85f, height * .5f), 200) }; tick(20); shot("rakwa-album-2"); Assert.assertTrue(seen("٢ من ٨"))
        activity.runOnUiThread { activity.onBackPressedDispatcher.onBackPressed() }; tick(16); Assert.assertFalse("back closes the pictures alone", seen("٢ من ٨")); Assert.assertTrue(seen("الطريق إليها"))
        activity.runOnUiThread { activity.onBackPressedDispatcher.onBackPressed() }; tick(16); tap("اليوم"); repeat(4) { drag(.82f, .22f) }; shot("rakwa-home")
    }

    @Test(timeout = 540000) fun night() { open("rakwa-night", true); repeat(3) { drag(.82f, .22f); shot("rakwa-night-${it + 2}") } }

    @Config(qualifiers = "ar-rJO-ldrtl-w320dp-h568dp-xhdpi")
    @Test(timeout = 540000) fun small() { open("rakwa-small"); repeat(5) { drag(.82f, .22f); shot("rakwa-small-${it + 2}") } }

    @Config(qualifiers = "ar-rJO-ldrtl-w834dp-h1194dp-mdpi")
    @Test(timeout = 540000) fun tablet() { open("rakwa-tablet"); repeat(2) { drag(.82f, .22f); shot("rakwa-tablet-${it + 2}") } }

    /** The manager's change reaches the reader without a new release. */
    @Test(timeout = 540000) fun factsFromTheServer() {
        val app = ApplicationProvider.getApplicationContext<Application>()
        served = JSONObject(app.assets.open("rakwa.json").bufferedReader().use { it.readText() }).put("v", 2).put("books", 7350).put("closed", "مغلق اليوم للصيانة")
        open("rakwa-served")
        Assert.assertTrue("the number of books", seen("٧٬٣٥٠")); Assert.assertTrue("closed for the day", seen("مغلق اليوم للصيانة"))
    }
}
