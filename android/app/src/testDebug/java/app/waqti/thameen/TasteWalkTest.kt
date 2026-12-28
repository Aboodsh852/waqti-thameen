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
import org.json.JSONObject
import org.junit.*
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.*
import java.io.File
import java.time.Duration

/** The two questions after signing in or from the home page, and the books that the home page offers from their answers. No live calls. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class, qualifiers = "ar-rJO-ldrtl-w411dp-h891dp-xhdpi")
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class TasteWalkTest {
    /** The shelf of the account on the server. */
    private var served: JSONObject? = null
    init { rehearsal = { path -> if (path == "rakwa") throw ServiceError("route") else served?.takeIf { path == "shelf" }?.let { JSONObject(it.toString()) } ?: obj("none" to true) } }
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

    private fun open(vararg data: Pair<String, Any>) {
        c.mainClock.autoAdvance = false
        ViewModelProvider.AndroidViewModelFactory::class.java.let { f -> f.declaredFields.single { java.lang.reflect.Modifier.isStatic(it.modifiers) && it.type == f }.apply { isAccessible = true }.set(null, null) }
        val app = ApplicationProvider.getApplicationContext<Application>()
        app.getSharedPreferences("shelf-guest", 0).edit().clear().putString("data", obj("hello" to true, "goal" to 20, *data).toString()).commit()
        scene = ActivityScenario.launch(MainActivity::class.java).onActivity { activity = it; s = ViewModelProvider(it)[Library::class.java] }
        tick(110)
        for (i in 1..200) { if (s.ready) break; tick() }
        Assert.assertTrue("the library is open", s.ready); tick(20)
    }
    private val reading = arrayOf<Pair<String, Any>>("last" to "sh-12028", "recent" to "sh-12028", "pos-sh-12028" to 40, "total-sh-12028" to 560, "min-2026-01-01" to 30)

    /** He answered in the first opening: his books take the place of the fixed ones. */
    @Test(timeout = 540000) fun newReader() {
        open("taste-likes" to "2,4", "taste-reader" to 1, "taste-span" to 1)
        shot("taste-new"); drag(.80f, .30f); shot("taste-new-2")
        for (t in listOf("كتب تناسبك", "اخترناها من السيرة والتاريخ، والأدب واللغة", "كتاب أول نقترحه", "أو اسلك مسارًا")) Assert.assertTrue(t, seen(t))
        Assert.assertFalse(seen("من أين تبدأ؟"))
    }

    /** He reads already and was never asked: an invitation, then his books in its place, and they stay his to change. */
    @Test(timeout = 540000) fun readerAsksForThem() {
        open(*reading)
        wait("حيث توقّفت"); Assert.assertTrue("the invitation", seen("ماذا تحب أن تقرأ؟")); shot("taste-invited")
        tap("ماذا تحب أن تقرأ؟"); tick(20); wait("اختر ما شئت")
        tap("تزكية النفس"); tap("الحديث"); shot("taste-likes"); tap("التالي"); tick(20)
        tap("أقرأ بين حين وآخر"); tap("يصحبني أسابيع"); shot("taste-reader"); tap("اقترح لي كتبًا"); tick(20)
        Assert.assertEquals(listOf(setOf(1, 3), 2, 2), s.taste.let { listOf(it.likes, it.reader, it.span) })
        wait("كتب تناسبك"); Assert.assertTrue(seen("اخترناها من الحديث، وتزكية النفس")); shot("taste-home")
        Assert.assertFalse("the book he reads is not offered to him", seen("خواطر في النفس والعلم والحياة"))
        tap("غيّر ميولك"); tick(20); wait("أغلق"); tap("أغلق"); tick(20)
        Assert.assertEquals("closing changes nothing", setOf(1, 3), s.taste.likes)
        ui { s.set("theme", 2) }; tick(12); shot("taste-home-dark")
        tap("حسابي"); tick(10); drag(.8f, .4f); Assert.assertTrue(seen("ميولي في القراءة")); Assert.assertTrue(seen("مجالان"))
    }

    /** After signing in: whoever was never asked is asked once, and what was said before signing in goes with him. */
    @Test(timeout = 540000) fun afterSigningIn() {
        open(*reading)
        ui { s.welcome(Taste()) }; tick(20); wait("ماذا تحب أن تقرأ؟"); wait("تخطَّ")
        tap("تخطَّ"); tick(20); Assert.assertFalse(s.taste.told); Assert.assertTrue(s.flag("taste-asked"))
        ui { s.welcome(Taste()) }; tick(20); Assert.assertFalse("he is asked once", seen("اختر ما شئت"))
        ui { s.set("taste-asked", false); s.welcome(Taste(setOf(5), 3, 0)) }; tick(20)
        Assert.assertFalse(seen("اختر ما شئت")); Assert.assertEquals(setOf(5), s.taste.likes); Assert.assertEquals(3, s.taste.reader)
    }

    private fun field(name: String) = Library::class.java.getDeclaredField(name).apply { isAccessible = true }
    @Suppress("UNCHECKED_CAST") private fun state(name: String) = field("$name\$delegate").get(s) as androidx.compose.runtime.MutableState<Any?>
    /** The phone's key store is not in this simulation, so the account is put in its place by hand; what follows is the app's own first synchronisation. */
    private fun signIn(version: Int, shelf: String, first: Boolean = true) {
        served = obj("version" to version, "data" to JSONObject(shelf))
        if (first) activity.getSharedPreferences("shelf-test", 0).edit().clear().putBoolean("adopt", true).commit()
        ui {
            state("account").value = obj("id" to "test", "name" to "أحمد", "token" to "test")
            state("data").value = JSONObject()
            field("version").setInt(s, 0); field("changed").setBoolean(s, false); field("fresh").setBoolean(s, false)
            s.runTask { s.sync() }
        }
        tick(30)
    }
    private fun left() = JSONObject(activity.getSharedPreferences("shelf-guest", 0).getString("data", "{}")!!)

    /** He read without an account and made one: his reading is there, and none of it stays behind to be counted again. */
    @Test(timeout = 540000) fun aNewAccountReceivesHisReading() {
        open(*reading)
        java.io.File(activity.filesDir, "guest").mkdirs(); java.io.File(activity.filesDir, "guest/txt-1").writeText("كتابي"); java.io.File(activity.filesDir, "test/txt-1").delete()
        signIn(0, "{}")
        Assert.assertEquals(30, s.allMinutes); Assert.assertEquals("sh-12028", s.current?.id); Assert.assertEquals(40, s.int("pos-sh-12028"))
        Assert.assertFalse("nothing is left to the guest", hasReading(left())); Assert.assertTrue(left().optBoolean("hello"))
        Assert.assertEquals("his own books follow him", "كتابي", java.io.File(activity.filesDir, "test/txt-1").readText())
        wait("ماذا تحب أن تقرأ؟"); tap("تخطَّ"); tick(20); wait("حيث توقّفت"); shot("arrival-new")
    }

    /** His account has reading already: he is asked, and the two add up. */
    @Test(timeout = 540000) fun anAccountWithReadingIsAsked() {
        open(*reading, "custom" to org.json.JSONArray(listOf(obj("id" to "sh-12028", "title" to "صيد الخاطر"))))
        val old = """{"hello":true,"goal":25,"min-2026-12-20":50,"taste-likes":"3","custom":[{"id":"sh-212","title":"الفوائد"}]}"""
        signIn(4, old); wait("قراءتك قبل الدخول"); shot("arrival-asked")
        Assert.assertEquals("nothing is added before he agrees", 50, s.allMinutes)
        tap("اتركها منفصلة"); tick(20); Assert.assertEquals(50, s.allMinutes); Assert.assertTrue(hasReading(left()))
        signIn(4, old, first = false); Assert.assertFalse("he is not asked twice about the same", seen("قراءتك قبل الدخول"))
        signIn(4, old); wait("قراءتك قبل الدخول"); tap("أضفها إلى حسابي"); tick(20)
        Assert.assertEquals(80, s.allMinutes); Assert.assertEquals(25, s.goal); Assert.assertEquals(2, s.data.getJSONArray("custom").length()); Assert.assertEquals(setOf(3), s.taste.likes)
        Assert.assertFalse(hasReading(left())); Assert.assertFalse("he told his tastes before", seen("اختر ما شئت"))
    }

    @Config(qualifiers = "ar-rJO-ldrtl-w320dp-h568dp-xhdpi")
    @Test(timeout = 540000) fun small() {
        open(*reading, "taste-likes" to "0,1,2,3,4,5,6,7", "taste-reader" to 3)
        drag(.80f, .30f); shot("taste-small-home"); Assert.assertTrue(seen("اخترناها من كل المجالات"))
        ui { s.curious = true }; tick(20); wait("ماذا تحب أن تقرأ؟"); shot("taste-small-likes"); tap("التالي"); tick(20); shot("taste-small-reader")
    }
}
