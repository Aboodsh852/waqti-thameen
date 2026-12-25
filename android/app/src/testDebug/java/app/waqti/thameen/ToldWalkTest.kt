package app.waqti.thameen

import android.app.Application
import android.graphics.Bitmap
import android.graphics.Canvas
import android.os.Looper
import androidx.activity.compose.setContent
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.unit.*
import androidx.lifecycle.ViewModelProvider
import org.json.JSONObject
import org.junit.*
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.*
import java.io.File
import java.time.Duration

/** كل نوع من الأجوبة على شاشة طويلة، من جواب حقيقي محفوظ. لا نداء للشبكة. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class, qualifiers = "ar-rJO-ldrtl-w411dp-h2300dp-xhdpi")
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ToldWalkTest {
    init { rehearsal = { obj("none" to true) } }
    @get:Rule val c = createAndroidComposeRule<MainActivity>()
    @After fun done() { rehearsal = null }

    private val samples by lazy { JSONObject(javaClass.classLoader!!.getResource("answers.json")!!.readText()) }
    private fun advance(n: Int) = repeat(n) { c.mainClock.advanceTimeBy(96); shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(96)) }
    private fun show(name: String, dark: Boolean): Reply {
        val item = samples.getJSONObject(name); val r = Reply(item.getJSONObject("a")); val q = question(item.optString("q"), item.optString("mode").ifBlank { "ask" })
        val s = ViewModelProvider(c.activity)[Library::class.java]
        c.runOnUiThread { P.dark = dark; c.activity.setContent { CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl, LocalStore provides s, LocalNav provides remember { Nav() }) { MaterialTheme { Column(Modifier.fillMaxSize().background(P.bg).padding(horizontal = 18.dp, vertical = 14.dp)) { ShownForTest(q, r) } } } } }
        advance(12)
        val v = c.activity.window.decorView; val b = Bitmap.createBitmap(v.width, v.height, Bitmap.Config.ARGB_8888); v.draw(Canvas(b))
        File("build/reader-qa/told-$name${if (dark) "-dark" else ""}.png").apply { parentFile?.mkdirs() }.outputStream().use { b.compress(Bitmap.CompressFormat.PNG, 96, it) }; b.recycle(); return r
    }
    private fun says(t: String) = c.onAllNodes(hasText(t, substring = true), useUnmergedTree = true).fetchSemanticsNodes(false).isNotEmpty()

    @Test(timeout = 600000) fun everyKindOfAnswer() {
        c.mainClock.autoAdvance = false; val bad = StringBuilder()
        for (name in samples.keys()) { val r = show(name, false); if (!says("أبلغ عن خطأ")) bad.append(name).append(": the end of the answer is not on the screen\n"); r.points.forEach { p -> if (p.cites.isNotEmpty() && !says(p.cites[0].title.substringBefore(" - ").take(14))) bad.append(name).append(": a source is missing: ").append(p.kind).append('\n') } }
        for (name in listOf("quran", "heirsTwo", "saying", "pageWords")) show(name, true)
        Assert.assertEquals("", bad.toString())
    }
    @Test(timeout = 200000) fun anEstateIsToldInFull() {
        c.mainClock.autoAdvance = false; show("heirsTwo", false)
        for (t in listOf("الزوجة", "الجد أبي الأب", "٢٤٬٠٠٠", "من لا يرث هنا", "ابن العم الشقيق", "وفيها قول آخر")) Assert.assertTrue(t, says(t))
    }
    @Test fun nothingOpensWithoutAPlace() {
        val a = Reply(samples.getJSONObject("quran").getJSONObject("a")); val words = a.points.first { it.kind == "words" }.cites[0]
        Assert.assertFalse(words.opens); Assert.assertTrue(a.from!!.opens); Assert.assertEquals("QuranEnc.com", words.via)
        Assert.assertTrue(Reply(samples.getJSONObject("hadith").getJSONObject("a")).from!!.url.startsWith("https://"))
    }
    @Test(timeout = 200000) fun theTableOfHeirsIsSetByTouch() {
        c.mainClock.autoAdvance = false; var sent: JSONObject? = null; val s = ViewModelProvider(c.activity)[Library::class.java]
        c.runOnUiThread { P.dark = false; c.activity.setContent { CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl, LocalStore provides s, LocalNav provides remember { Nav() }) { MaterialTheme { EstateSheet({}) { sent = it } } } } }
        advance(16)
        fun tap(t: String) { c.onAllNodes(hasContentDescription(t), useUnmergedTree = true)[0].performTouchInput { click() }; advance(4) }
        tap("زد الزوج"); tap("زد الزوجة"); tap("زد ابن"); tap("زد ابن"); tap("زد بنت")
        val views = android.view.inspector.WindowInspector.getGlobalWindowViews().filter { it.width > 0 }; val b = Bitmap.createBitmap(views.maxOf { it.width }, views.maxOf { it.height }, Bitmap.Config.ARGB_8888); val canvas = Canvas(b); views.forEach { it.draw(canvas) }
        File("build/reader-qa/told-estate-table.png").apply { parentFile?.mkdirs() }.outputStream().use { b.compress(Bitmap.CompressFormat.PNG, 96, it) }; b.recycle()
        c.onAllNodes(hasText("اقسم التركة"), useUnmergedTree = true)[0].performTouchInput { click() }; advance(4)
        // a husband and a wife are never heirs of one estate: the last one set stays
        Assert.assertEquals("{\"wife\":1,\"son:1\":2,\"dau:1\":1}", sent?.getJSONObject("heirs").toString())
    }
    @Test fun theHeirsReachTheServerAsTheyWereSet() {
        val q = estateQuestion(mapOf("wife" to 1, "son:1" to 2, "dau:1" to 0), "٢٤٬٠٠٠٫٥", "دينار")
        Assert.assertEquals("heirs", q.getString("mode")); Assert.assertEquals(2, q.getJSONObject("heirs").length()); Assert.assertEquals(2, q.getJSONObject("heirs").getInt("son:1"))
        Assert.assertEquals(24000.5, q.getJSONObject("sum").getDouble("n"), .001); Assert.assertTrue(q.getString("q"), q.getString("q").contains("ابن (٢)"))
        Assert.assertEquals(0.0, plainNumber("—"), .0); Assert.assertFalse(estateQuestion(mapOf("wife" to 1), "", "دينار").has("sum"))
    }
}
