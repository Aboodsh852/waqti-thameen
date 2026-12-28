package app.waqti.thameen

import android.app.Application
import android.graphics.Bitmap
import android.graphics.Canvas
import android.os.Looper
import androidx.compose.runtime.snapshots.Snapshot
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.lifecycle.ViewModelProvider
import androidx.test.core.app.ActivityScenario
import androidx.test.core.app.ApplicationProvider
import org.json.JSONArray
import org.json.JSONObject
import org.junit.*
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.*
import java.io.File
import java.time.Duration
import java.time.LocalDate

/** The screens that the stores show, on a phone and on the two sizes of tablets that Google asks for. tools/store/make.mjs frames them. No live calls. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class, qualifiers = "ar-rJO-ldrtl-w411dp-h891dp-xxhdpi")
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class StoreWalkTest {
    init { rehearsal = { path -> if (path == "rakwa") throw ServiceError("route") else obj("none" to true) } }
    @get:Rule val c = createEmptyComposeRule()
    private lateinit var activity: MainActivity
    private lateinit var s: Library
    private var scene: ActivityScenario<MainActivity>? = null
    @After fun done() { scene?.close(); rehearsal = null }

    private fun tick(times: Int = 1) = repeat(times) { Snapshot.sendApplyNotifications(); c.mainClock.advanceTimeBy(48); shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(48)); Thread.sleep(6) }
    private fun shot(name: String) {
        val v = activity.window.decorView
        val b = Bitmap.createBitmap(v.width, v.height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(b)
        android.view.inspector.WindowInspector.getGlobalWindowViews().filter { it.width > 0 }.forEachIndexed { i, x -> if (i != 0) canvas.drawColor(0x66000000); x.draw(canvas) }
        File("build/reader-qa/$name.png").apply { parentFile?.mkdirs() }.outputStream().use { b.compress(Bitmap.CompressFormat.PNG, 96, it) }
        b.recycle()
    }
    private fun seen(text: String) = c.onAllNodes(hasText(text, true) or hasContentDescription(text, true), true).fetchSemanticsNodes(false).isNotEmpty()
    private fun wait(text: String) { repeat(400) { if (seen(text)) return; tick() }; error("Missing $text") }
    private fun tap(text: String) { wait(text); c.onAllNodes(hasText(text) or hasContentDescription(text), true)[0].performTouchInput { click() }; tick(16) }
    private fun drag(from: Float, to: Float) { c.onAllNodes(isRoot())[0].performTouchInput { swipe(Offset(width * .5f, height * from), Offset(width * .5f, height * to), 700) }; tick(16) }
    private fun ui(act: () -> Unit) { activity.runOnUiThread(act); tick(16) }


    private fun open(shelf: JSONObject) {
        c.mainClock.autoAdvance = false
        ViewModelProvider.AndroidViewModelFactory::class.java.let { f -> f.declaredFields.single { java.lang.reflect.Modifier.isStatic(it.modifiers) && it.type == f }.apply { isAccessible = true }.set(null, null) }
        ApplicationProvider.getApplicationContext<Application>().getSharedPreferences("shelf-guest", 0).edit().clear().putString("data", shelf.toString()).commit()
        scene = ActivityScenario.launch(MainActivity::class.java).onActivity { activity = it; s = ViewModelProvider(it)[Library::class.java] }
        tick(110)
        for (i in 1..200) { if (s.ready) break; tick() }
        Assert.assertTrue("the library is open", s.ready); tick(24)
    }

    private fun back() { ui { activity.onBackPressedDispatcher.onBackPressed() }; tick(10) }
    /** Down the page until the text may be touched. */
    private fun look(text: String) { val h = activity.window.decorView.height; for (i in 1..10) { if (c.onAllNodes(hasText(text), true).fetchSemanticsNodes(false).any { it.boundsInRoot.top > h * .08f && it.boundsInRoot.bottom < h * .82f }) return; drag(.7f, .45f) } }

    /** A reader of some weeks: what he reads, how long, and what he likes. */
    private fun reader() = obj("hello" to true, "goal" to 20, "glass" to 5, "taste-likes" to "2,3", "taste-reader" to 2, "taste-asked" to true, "last" to "sh-12028", "recent" to "sh-12028,sh-9820,sh-96882,sh-26537",
        "pos-sh-12028" to 214, "total-sh-12028" to 560, "pos-sh-9820" to 120, "total-sh-9820" to 459, "pos-sh-96882" to 123, "total-sh-96882" to 124, "done-sh-96882" to true, "pos-sh-26537" to 60, "total-sh-26537" to 321,
        "custom" to JSONArray(listOf("sh-12028" to "صيد الخاطر", "sh-9820" to "الرحيق المختوم", "sh-96882" to "قيمة الزمن عند العلماء", "sh-26537" to "كليلة ودمنة").map { obj("id" to it.first, "title" to it.second) })).apply {
        listOf(12, 25, 34, 18, 22, 27, 31, 20, 24, 0, 28, 21).forEachIndexed { ago, m -> put("min-" + LocalDate.now().minusDays(ago.toLong()), m) }
    }

    private fun walk(name: String) {
        open(reader()); shot("$name-home")
        drag(.80f, .42f); shot("$name-home-2"); drag(.42f, .88f)
        tap("المكتبة"); tick(20); shot("$name-library")
        tap("حسابي"); tick(8); look("ركوة ومحبرة"); tap("ركوة ومحبرة"); tick(24); shot("$name-rakwa"); back()
        ui { s.set("taste-likes", "2,3,4") }; tap("اليوم"); tick(10); tap("غيّر ميولك"); tick(24); shot("$name-likes"); back()
        tap("ساعة القراءة"); tick(40); shot("$name-clock"); back()
        // a real answer that was kept, as the reader sees it
        val item = JSONObject(javaClass.classLoader!!.getResource("answers.json")!!.readText()).getJSONObject("hadith"); val q = question(item.optString("q"), item.optString("mode").ifBlank { "ask" })
        ui { s.keepAsk(requestId(q), q, item.getJSONObject("a")) }
        tap("حسابي"); tick(8); look("أسئلتي"); tap("أسئلتي"); tick(20); tap(item.optString("q")); tick(40); shot("$name-answer")
    }

    @Test(timeout = 600000) fun phone() = walk("s")

    @Config(qualifiers = "ar-rJO-ldrtl-w600dp-h960dp-xhdpi")
    @Test(timeout = 600000) fun smallTablet() = walk("t7")

    @Config(qualifiers = "ar-rJO-ldrtl-w800dp-h1280dp-xhdpi")
    @Test(timeout = 600000) fun largeTablet() = walk("t10")

    /** Nothing read yet: the books offered from his answers. */
    @Test(timeout = 600000) fun newReader() { open(obj("hello" to true, "goal" to 20, "glass" to 5, "taste-likes" to "2,4", "taste-reader" to 1, "taste-span" to 1)); shot("s-offers") }
}
