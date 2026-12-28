package app.waqti.thameen

import android.app.Application
import android.graphics.Bitmap
import android.graphics.Canvas
import android.os.Looper
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.lifecycle.ViewModelProvider
import org.junit.*
import org.json.JSONArray
import org.json.JSONObject
import kotlinx.coroutines.*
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
class StudyWalkTest {
    private var calls = 0
    init { rehearsal = { path -> if (path == "ask") calls++; obj("none" to true) } }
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
            for (i in 1L..6L) s.set("min-" + s.day.minusDays(i), 0)
            s.set("min-" + s.day, minutes)
            s.set("goal",20)
        }
        advance(70)
        repeat(2) { if (nodes("تخطَّ").fetchSemanticsNodes(false).isNotEmpty()) { tap("تخطَّ"); advance(24) } } // the introduction, then the two questions
        if (nodes("ابدأ").fetchSemanticsNodes(false).isNotEmpty()) tap("ابدأ")
        advance(23)
        waitFor("ساعة القراءة")
        return s
    }

    private val query = "ما فائدة دفتر القراءة؟"
    private val evidence = "وللقارئ دفتر صغير يكتب فيه ما أدهشه من الكتاب."
    private fun sample(): JSONObject {
        val cite = obj("b" to 81,"p" to 3,"quote" to evidence,"title" to "على مهل مع الكتب","author" to "وقتي ثمين","at" to "ص ٣","n" to 1)
        val point = obj("text" to "يستعمل القارئ الدفتر لحفظ ما أعجبه.", "cites" to JSONArray().put(cite))
        return obj("stats" to obj("books" to 2,"pages" to 6),"points" to JSONArray().put(point),"lead" to "دوّن ما أدهشك واترك مكانًا لسؤال.")
    }

    @Test fun studyArchivesAreSeparateAndLegacyIsOptIn() {
        c.mainClock.autoAdvance = false
        val context=c.activity.applicationContext
        val a=AnswerArchive(context,"reader1")
        val b=AnswerArchive(context,"reader2")
        val old=File(context.filesDir,"asks.json")
        val q=question(query)
        val item=obj("q" to q,"r" to sample())
        val before=AnswerArchive(context,"guest")
        val pref=context.getSharedPreferences("study.migration",0)
        pref.edit().remove("holder").commit()
        old.writeText(JSONArray().put(item).toString())
        try {
            Assert.assertTrue(before.legacyAvailable())
            Assert.assertTrue(a.load().isEmpty())
            Assert.assertTrue(b.load().isEmpty())
            Assert.assertFalse(a.legacyAvailable())
            Assert.assertTrue(before.importOld().any { it.optString("i")==requestId(q) })
            Assert.assertFalse(old.exists())
            a.save(listOf(item))
            Assert.assertEquals(query,a.load().first().getJSONObject("q").getString("q"))
            Assert.assertTrue(b.load().isEmpty())
            a.erase()
            Assert.assertTrue(a.load().isEmpty())
            Assert.assertTrue(before.load().isNotEmpty())
        } finally { before.erase(); a.erase(); b.erase(); pref.edit().clear().commit() }
    }

    @Test(timeout = 630000) fun findLocalEvidenceWithoutAsking() {
        val s = launch(18)
        val q=question(query)
        val book=Book("txt-local","على مهل مع الكتب","وقتي ثمين")
        c.runOnUiThread {
            s.file(book).writeText(javaClass.getResourceAsStream("/reading-sample.txt")!!.bufferedReader().use { it.readText() })
            s.position(book,0,1)
            s.addQuote(book,0,2,"ص ١","في دفتر القراءة أكتب كل يوم سطرًا وأحفظ فيه سؤالي.",1)
            s.keepAsk(requestId(q),q,sample())
            s.asksLeft = 0
            s.set("readingSky",1)
        }
        tap("اسأل")
        advance()
        shot("study")
        c.onAllNodes(hasSetTextAction())[0].performTextInput("دفتر القراءة")
        advance(22)
        waitFor("من تظليلاتك")
        waitFor("جواب محفوظ")
        shot("recall")
        c.onAllNodes(hasSetTextAction())[0].performTextReplacement(query)
        advance(18)
        waitFor("الجواب نفسه محفوظ")
        shot("match")
        tap("الجواب نفسه محفوظ")
        waitFor(evidence)
        shot("evidence")
        Assert.assertEquals(0,calls)
        Assert.assertEquals(0,s.asksLeft)
        c.runOnUiThread { s.forgetAsks() }
        advance()
        Assert.assertTrue(s.asks.isEmpty())
    }

    @Test fun cancelledMissesAndClockDataDoNotCrossProfiles() {
        c.mainClock.autoAdvance=false
        val context=c.activity.applicationContext
        c.runOnUiThread {
            val a=Focus(context,"reader1")
            val b=Focus(context,"reader2")
            a.reset(); b.reset()
            a.read(Book("own-local","الكتاب","المؤلف"))
            a.aim(11); a.start()
            Assert.assertFalse(b.begun)
            Assert.assertTrue(b.book.isEmpty())
            Assert.assertTrue(Focus(context,"reader1").running)
            a.erase()
            Assert.assertFalse(Focus(context,"reader1").begun)
        }
    }

    @Test(timeout = 375000) fun noChargeOnCachedOrRepeatedEmptyQueries() {
        val s=launch(9)
        val query=question("عبارة لا نص لها")
        val actions = CoroutineScope(SupervisorJob()+Dispatchers.Main)
        val job = actions.async {
            s.forgetAsks()
            s.asksLeft=s.asksCap
            val personal = question("", "explain", b = Book("txt-test", "مذكّرتي", ""), page = 8,
                own = "تجربة ".repeat(1400) + " 🌄 آخر فقرة", pick = "آخر فقرة")
            Assert.assertTrue(personal.getString("text").endsWith("آخر فقرة"))
            Assert.assertTrue(personal.getString("text").length <= 6800)
            val blocked = runCatching { s.askOnce(personal) {} }.exceptionOrNull()
            Assert.assertEquals("localConsent", (blocked as? ServiceError)?.code)
            Assert.assertEquals(0,calls)
            s.askOnce(query) {}
            s.askOnce(query) {}
            Assert.assertEquals(1,calls)
            s.askOnce(query, retry=true) {}
            Assert.assertEquals(2,calls)
            s.keepAsk(requestId(query),query,sample())
            s.asksLeft=0
            Assert.assertEquals(evidence,Reply(s.askOnce(query) {}).points.single().cites.single().quote)
            Assert.assertEquals(2,calls)
            s.forgetAsks()
            Assert.assertNull(s.answerTo(requestId(query)))
            s.asksLeft = s.asksCap
            s.askOnce(personal, localApproved = true) {}
            Assert.assertEquals(3,calls)
        }
        advance(22)
        Assert.assertTrue(job.isCompleted)
        runBlocking { job.await() }
        actions.cancel()
    }
}
