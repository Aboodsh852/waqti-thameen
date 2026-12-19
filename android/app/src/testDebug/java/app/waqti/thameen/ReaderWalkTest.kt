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

/** The whole path is exercised on a local book. No questions or test accounts on a live server. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class, qualifiers = "ar-rJO-ldrtl-w411dp-h891dp-xhdpi")
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ReaderWalkTest {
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

    @Test(timeout = 260000) fun readLocalBook() {
        c.mainClock.autoAdvance = false
        val book = Book("txt-reading-test", "على مهل مع الكتب", "وقتي ثمين")
        val content = javaClass.getResourceAsStream("/reading-sample.txt")!!.bufferedReader().use { it.readText() }
        val pages = split(content)
        lateinit var s: Library
        c.runOnUiThread {
            s = ViewModelProvider(c.activity)[Library::class.java]
            for (i in 0L..5L) s.set("min-" + s.day.minusDays(i), 12 + i.toInt())
            s.set("rustle", 0)
            s.file(book).writeText(content)
            s.position(book, 0, pages.size)
            s.note(book,"سأختار جملة واحدة في نهاية كلّ جلسة، وأكتب إلى جانبها سؤالًا أعود إليه غدًا.")
            s.toggleMark(book,1)
            val para = pages.first().lines()
            listOf(1, 3, 6).forEachIndexed { i, j ->
                s.addQuote(book,0,j,"ص ١",para[j],i,0,para[j].length)
            }
        }
        advance(84)
        if (nodes("ابدأ").fetchSemanticsNodes(false).isNotEmpty()) tap("ابدأ")
        advance(28)
        waitFor("دفتر الكتاب")
        shot("home")
        tap("دفتر الكتاب")
        waitFor("فواصلي")
        advance()
        shot("notebook")
        tap("فيروزي")
        c.onAllNodes(hasSetTextAction())[0].performTextInput("الصفحة")
        advance()
        c.runOnUiThread { c.activity.onBackPressedDispatcher.onBackPressed() }
        advance(24)
        tap("أكمل")
        advance(30)
        shot("paper")
        fun tools() {
            c.onAllNodes(isRoot())[0].performTouchInput { click(center) }
            advance()
            waitFor("تكبير الخط")
        }
        tools()
        shot("tools")
        tap("تكبير الخط")
        Assert.assertEquals(22, s.int("size"))
        tap("تصغير الخط")
        tap("ليلي")
        Assert.assertEquals(3, s.int("paper"))
        tap("ليلي")
        Assert.assertEquals(1, s.int("paper"))
        tap("ضع فاصلًا")
        Assert.assertEquals(listOf(0,1),s.markers(book))
        tap("المظهر")
        waitFor("مسائي")
        shot("appearance")
        tap("مسائي")
        tap("احفظ مظهري")
        tap("كلاسيكي")
        tap("مظهري")
        Assert.assertEquals(3, s.int("paper"))
        tap("الخط")
        shot("type")
        tap("متابعة القراءة")
        advance()
        shot("night")
        tools()
        tap("بحث")
        waitFor("بحث في الكتاب")
        c.onAllNodes(hasSetTextAction())[0].performTextInput("الكتاب")
        advance(26)
        shot("search")
        waitFor("صفحة ${ar(1)}")
        tap("صفحة ${ar(1)}")
        advance()
        shot("jump")
        tools()
        tap("أغلق الكتاب")
        advance(36)
        c.runOnUiThread {
            Assert.assertEquals(3, s.quotes.size)
            Assert.assertTrue(s.asks.isEmpty())
            Assert.assertEquals(4, s.asksLeft)
            s.harvest = null
        }
        advance()
        tap("المكتبة")
        waitFor("افتح ملفًا")
        shot("library")
    }
}
