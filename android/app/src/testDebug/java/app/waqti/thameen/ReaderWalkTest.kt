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

    @Test fun sessionSurvivesReopenAndPause() {
        c.mainClock.autoAdvance = false
        c.runOnUiThread {
            val ctx = c.activity.applicationContext
            android.provider.Settings.Global.putInt(ctx.contentResolver, android.provider.Settings.Global.BOOT_COUNT, 3)
            val f = Focus(ctx)
            f.reset()
            f.aim(15)
            f.start()
            org.robolectric.shadows.ShadowSystemClock.advanceBy(Duration.ofSeconds(44))
            val reopened = Focus(ctx)
            Assert.assertEquals(44, reopened.elapsed())
            reopened.pause()
            org.robolectric.shadows.ShadowSystemClock.advanceBy(Duration.ofSeconds(7))
            Assert.assertEquals(44, reopened.elapsed())
            reopened.start()
            org.robolectric.shadows.ShadowSystemClock.advanceBy(Duration.ofSeconds(16))
            Assert.assertEquals(60, reopened.elapsed())
            reopened.breathe()
            Assert.assertEquals(300, reopened.resting())
            org.robolectric.shadows.ShadowSystemClock.advanceBy(Duration.ofSeconds(300))
            Assert.assertEquals(0, reopened.resting())
            reopened.reset()
            Assert.assertEquals(0, Focus(ctx).elapsed())
        }
    }

    /** الوقت لا يزيده ضبط الساعة ولا نسيانها ولا منتصف الليل. */
    @Test fun timeIsCountedHonestly() {
        c.runOnUiThread {
            val ctx = c.activity.applicationContext; val g = android.provider.Settings.Global.BOOT_COUNT; val put = { n: Int -> android.provider.Settings.Global.putInt(ctx.contentResolver, g, n) }
            put(5); val f = Focus(ctx, "honest"); f.reset(); f.aim(15); f.start(); Assert.assertFalse(f.forgotten())
            // أُطفئ الهاتف وقُدّمت ساعته يومًا: لا يُحسب إلا ما حُدد
            ctx.getSharedPreferences("focus-honest", 0).edit().putLong("from", System.currentTimeMillis() - 86_400_000L).commit(); put(6)
            Assert.assertEquals(900, Focus(ctx, "honest").elapsed())
            put(5); org.robolectric.shadows.ShadowSystemClock.advanceBy(Duration.ofMinutes(26)); Assert.assertTrue(f.forgotten()); Assert.assertEquals(15, f.allowed()); f.erase()
            val s = Library(c.activity.application); val eve = java.time.LocalDate.now().minusDays(1); val was = s.minutesOn(eve); val now = s.minutes
            s.passed = { now + 10 }; Assert.assertEquals(10 to 20, s.shares(30)); s.log(30, null, false)
            Assert.assertEquals(now + 10, s.minutes); Assert.assertEquals(was + 20, s.minutesOn(eve))
        }
    }

    /** موضع المقبض الأسفل من لونه في الصورة. */
    private fun grip(): androidx.compose.ui.geometry.Offset {
        val v = c.activity.window.decorView
        val b = Bitmap.createBitmap(v.width, v.height, Bitmap.Config.ARGB_8888); v.draw(Canvas(b))
        val dots = ArrayList<Pair<Int, Int>>()
        for (y in 0 until b.height) for (x in 0 until b.width) if (b.getPixel(x, y) == 0xff1A8F92.toInt()) dots.add(x to y)
        b.recycle()
        Assert.assertTrue("no grips", dots.size > 60)
        val low = dots.maxOf { it.second }
        val ball = dots.filter { it.second > low - 20 }
        return androidx.compose.ui.geometry.Offset(ball.map { it.first }.average().toFloat(), ball.map { it.second }.average().toFloat())
    }

    /** ضغطة مطوّلة فسحب يحدّد ما شئت، والمقبض يزيده، واللون يحفظه، واللمس عليه يعيده، ثم يُزال. */
    private fun select(s: Library, name: String) {
        val before = s.quotes
        val page = c.onAllNodes(isRoot())[0]
        var from = androidx.compose.ui.geometry.Offset.Zero
        page.performTouchInput { from = percentOffset(.5f, .42f); down(from) }
        advance(8)
        page.performTouchInput { moveTo(percentOffset(.45f, .45f)); moveTo(percentOffset(.35f, .52f)) }
        advance(3); shot("picking-$name")
        Assert.assertTrue(nodes("ظلّل بالذهبي").fetchSemanticsNodes(false).isEmpty()) // الشريط لا يظهر حتى تُرفع الإصبع
        page.performTouchInput { up() }
        advance(6); waitFor("ظلّل بالذهبي"); shot("picked-$name")
        tap("ظلّل بالفيروزي"); advance(4)
        val one = s.quotes.first()
        Assert.assertTrue(one.optString("x"), one.optString("x").count { it == ' ' } >= 3)
        Assert.assertEquals(1, one.optInt("c"))
        shot("inked-$name")
        // اللمس على المظلَّل يحدّده، ثم يُسحب مقبضه فيزيد
        page.performTouchInput { click(from) }; advance(6); waitFor("أزل")
        val g = grip()
        page.performTouchInput { down(g); moveTo(g + androidx.compose.ui.geometry.Offset(-20f, 30f)); moveTo(g + androidx.compose.ui.geometry.Offset(-60f, 130f)) }
        advance(3); page.performTouchInput { up() }; advance(6); shot("longer-$name")
        tap("ظلّل بالأخضر"); advance(4)
        val two = s.quotes.first()
        Assert.assertTrue(two.optString("x").length > one.optString("x").length)
        Assert.assertEquals(two.optString("x").count { it == '\n' } > 0, two.has("anchors"))
        Assert.assertTrue(s.quotes.none { it.optString("i") == one.optString("i") }) // ذاب الأول في الأطول
        Assert.assertEquals(two.optString("x"), shards(two).joinToString("\n") { it.optString("x") })
        page.performTouchInput { click(from) }; advance(6)
        tap("ألغِ التحديد")
        page.performTouchInput { click(from) }; advance(6); waitFor("ألغِ التحديد")
        page.performTouchInput { click(from) }; advance(10); waitFor("أغلق الكتاب")
        Assert.assertTrue(nodes("ألغِ التحديد").fetchSemanticsNodes(false).isEmpty())
        page.performTouchInput { click(from) }; advance(12)
        Assert.assertTrue(nodes("أغلق الكتاب").fetchSemanticsNodes(false).isEmpty())
        c.runOnUiThread { s.set("quotes", org.json.JSONArray(before)) }; advance(4)
    }

    /** لونان يلتقيان: يُرى الأحدث وحده، ولا يختلطان. */
    @Test fun coloursDoNotMix() {
        fun q(from: Int, to: Int, c: Int) = obj("x" to "", "s" to from, "e" to to, "c" to c)
        Assert.assertEquals(listOf((0..3) to 0, (4..8) to 2, (9..11) to 0), layers(listOf(q(4, 9, 2), q(0, 12, 0)), "كلام في السطر كله"))
        Assert.assertTrue(layers(emptyList(), "نص").isEmpty())
    }

    /** لون التظليل يبلغ آخر السطر الممدود، ويقف عند الحرف الذي اختاره القارئ. */
    @Test fun inkReachesTheEndOfASpreadLine() {
        val words = "ومن حسن القراءة أن تقف عند جملة واحدة وتسأل نفسك أين رأيت هذا المعنى من قبل وبأي لفظ كنت ستكتبه لو كان القلم في يدك"
        lateinit var m: androidx.compose.ui.text.TextMeasurer
        c.runOnUiThread { m = androidx.compose.ui.text.TextMeasurer(androidx.compose.ui.text.font.createFontFamilyResolver(c.activity), androidx.compose.ui.unit.Density(2f), androidx.compose.ui.unit.LayoutDirection.Rtl) }
        val style = androidx.compose.ui.text.TextStyle(fontSize = androidx.compose.ui.unit.TextUnit(20f, androidx.compose.ui.unit.TextUnitType.Sp), textAlign = androidx.compose.ui.text.style.TextAlign.Justify, textDirection = androidx.compose.ui.text.style.TextDirection.Rtl)
        val l = m.measure(words, style, constraints = androidx.compose.ui.unit.Constraints.fixedWidth(700))
        Assert.assertTrue(l.lineCount >= 3)
        val whole = inkPath(l, 0 until l.getLineEnd(0, true)).getBounds()
        Assert.assertEquals(0f, whole.left, .5f); Assert.assertEquals(700f, whole.right, .5f)
        val part = inkPath(l, 4 until l.getLineEnd(1, true)).getBounds()
        Assert.assertEquals(700f, part.right, .5f); Assert.assertEquals(l.getLineBottom(1), part.bottom, .5f)
        val word = inkPath(l, 4..6).getBounds()
        Assert.assertTrue(word.right < 700f && word.width > 5f && word.width < 200f)
        Assert.assertTrue(inkPath(l, 0 until words.length).getBounds().bottom >= l.getLineBottom(l.lineCount - 1) - 1)
    }

    @Test(timeout = 780000) fun readLocalBook() {
        c.mainClock.autoAdvance = false
        val book = Book("txt-reading-test", "على مهل مع الكتب", "وقتي ثمين")
        val content = javaClass.getResourceAsStream("/reading-sample.txt")!!.bufferedReader().use { it.readText() }
        val pages = split(content)
        lateinit var s: Library
        c.runOnUiThread {
            s = ViewModelProvider(c.activity)[Library::class.java]
            s.set("readingSky",0); s.set("met",1)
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
        repeat(40) { i ->
            advance(1)
            shot("film/%03d".format(java.util.Locale.ROOT, i))
            if (i == 5) shot("opening-turn")
            if (i == 11) shot("opening-gold")
            if (i == 15) shot("opening")
        }
        advance(44)
        repeat(2) { if (nodes("تخطَّ").fetchSemanticsNodes(false).isNotEmpty()) { tap("تخطَّ"); advance(24) } } // the introduction, then the two questions
        if (nodes("ابدأ").fetchSemanticsNodes(false).isNotEmpty()) { shot("welcome"); tap("ابدأ") }
        advance(28)
        waitFor("دفتر الكتاب")
        shot("home")
        tap("ساعة القراءة")
        waitFor("خيارات الجلسة")
        shot("focus")
        tap("ابدأ")
        advance(20)
        shot("running")
        tap("توقّف")
        shot("paused")
        tap("أكمل")
        advance(150)
        shot("calm")
        c.onAllNodes(isRoot())[0].performTouchInput { click(center) }
        advance()
        tap("ملء الشاشة"); advance(64); shot("whole")
        Assert.assertTrue(nodes("توقّف").fetchSemanticsNodes(false).isEmpty())
        c.onAllNodes(isRoot())[0].performTouchInput { click(center) }; advance(); shot("whole-tools")
        tap("اخرج من ملء الشاشة")
        tap("توقّف")
        tap("رجوع")
        advance()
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
        select(s, "leaf")
        c.runOnUiThread { s.set("mode", 2) }; advance(24)
        select(s, "scroll")
        c.runOnUiThread { s.set("mode", 0) }; advance(24)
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
        tap("النتيجة التالية")
        shot("second")
        Assert.assertTrue(c.onAllNodes(hasText("الموضع ٢ من", substring = true), useUnmergedTree = true).fetchSemanticsNodes(false).isNotEmpty())
        tap("العودة إلى موضع القراءة")
        advance()
        shot("returned")
        tools()
        tap("أغلق الكتاب")
        advance(36)
        c.runOnUiThread {
            Assert.assertEquals(3, s.quotes.size)
            Assert.assertTrue(s.asks.isEmpty())
            Assert.assertEquals(s.asksCap, s.asksLeft)
            s.harvest = null
        }
        advance()
        tap("المكتبة")
        waitFor("افتح ملفًا")
        shot("library")
    }
}
