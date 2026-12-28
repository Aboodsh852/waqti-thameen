package app.waqti.thameen

import android.app.Application
import android.graphics.Bitmap
import android.graphics.Canvas
import android.os.Looper
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import org.json.JSONArray
import org.junit.*
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.*
import java.io.File
import java.io.IOException
import java.time.Duration
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/** قارئ جديد واتصال يُقطع ثم يبطؤ ثم يعود. الشبكة تمثيلية ونصوصها مكتوبة للاختبار. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class, qualifiers = "ar-rJO-ldrtl-w411dp-h891dp-xhdpi")
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class SlowWalkTest {
    init { rehearsal = { obj("none" to true) }; Shamela.wire = { throw IOException("cut") } }
    @get:Rule val c = createAndroidComposeRule<MainActivity>()
    @After fun done() { rehearsal = null; Shamela.wire = null }

    private fun advance(n: Int = 16) = repeat(n) { c.mainClock.advanceTimeBy(96); shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(96)); Thread.sleep(6) }
    private fun nodes(s: String) = c.onAllNodes(hasText(s, substring = true) or hasContentDescription(s, substring = true), useUnmergedTree = true)
    private fun seen(s: String) = nodes(s).fetchSemanticsNodes(false).isNotEmpty()
    private fun wait(s: String, turns: Int = 220) { repeat(turns) { if (seen(s)) return; advance(2) }; shot("slow-missing"); error("لم يظهر: $s") }
    private fun tap(s: String) { wait(s); nodes(s)[0].performTouchInput { click() }; advance(12) }
    private fun next() { c.onRoot().performTouchInput { click(Offset(width * .1f, height * .55f)) }; advance(14) }
    private fun shot(s: String) {
        val v = c.activity.window.decorView; val b = Bitmap.createBitmap(v.width, v.height, Bitmap.Config.ARGB_8888); val canvas = Canvas(b)
        android.view.inspector.WindowInspector.getGlobalWindowViews().filter { it.width > 0 }.forEachIndexed { i, x -> if (i != 0) canvas.drawColor(0x66000000); x.draw(canvas) }
        File("build/reader-qa/$s.png").apply { parentFile?.mkdirs() }.outputStream().use { b.compress(Bitmap.CompressFormat.PNG, 96, it) }; b.recycle()
    }
    private fun page(n: Int) = obj("nass" to "هذه صفحة تجريبية رقمها $n، كُتبت للاختبار وليست من كتاب.\rنقرأ على مهل، ونعود إلى السطر حين يغيب المعنى.\rوإن انقطع الاتصال بقي ما قرأناه محفوظًا على الهاتف.", "part" to "1", "pageNum" to n, "title" to "صفحة للاختبار").toString()

    @Test(timeout = 900000) fun newReaderOnALostLine() {
        c.mainClock.autoAdvance = false
        val dir = File(c.activity.filesDir, "shamela/96882").apply { mkdirs() }
        File(dir, "card.json").writeText(obj("pages" to 12, "about" to "بطاقة تجريبية", "toc" to JSONArray(listOf(obj("p" to 1, "t" to "المقدمة", "b" to 0), obj("p" to 4, "t" to "باب للاختبار", "b" to 0))), "vols" to JSONArray()).toString())
        File(dir, "1.json").writeText(page(1))
        advance(60); tap("تخطَّ"); advance(12); wait("ماذا تحب أن تقرأ؟"); tap("تخطَّ"); advance(12); wait("كم من الوقت تريد أن تقرأ"); c.onAllNodes(hasText("ابدأ"), useUnmergedTree = true)[0].performTouchInput { click() }; advance(40)
        wait("كتاب أول نقترحه"); shot("slow-today")
        tap("ابدأ القراءة"); wait("المس الوسط"); advance(14); shot("slow-first-look"); tap("ابدأ القراءة"); advance(10)
        Assert.assertFalse("التلميح مرة واحدة", seen("المس الوسط")); wait("رقمها 1"); shot("slow-page-one")

        next(); wait("لا يصل الإنترنت الآن"); advance(8); shot("slow-lost"); Assert.assertFalse(seen("هذه آخر صفحة"))
        Shamela.wire = { page(it.substringAfterLast('/').toInt()) }
        wait("رقمها 2", 400); shot("slow-back") // عاد وحده، بلا لمس

        val gate = CountDownLatch(1); File(dir, "9.json").delete()
        Shamela.wire = { gate.await(60, TimeUnit.SECONDS); page(it.substringAfterLast('/').toInt()) }
        var n = 2; while (n < 12 && File(dir, "${n + 1}.json").isFile) { next(); advance(20); n++ }
        if (n < 12) { next(); wait("تُجلب الصفحة"); shot("slow-waiting"); wait("الاتصال بطيء", 300); shot("slow-long") }
        gate.countDown(); wait("رقمها ${n + 1}", 300)

        c.runOnUiThread { c.activity.onBackPressedDispatcher.onBackPressed() }; advance(40); if (seen("تمّ")) tap("تمّ")
        wait("حيث توقّفت"); shot("slow-home"); tap("عن الكتاب"); wait("القراءة بلا إنترنت"); shot("slow-book")
    }
}
