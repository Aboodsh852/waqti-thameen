package app.waqti.thameen

import android.graphics.Paint
import android.graphics.pdf.PdfDocument
import androidx.lifecycle.ViewModelProvider
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.uiautomator.*
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.time.LocalDate

/** On a real Android with a real graphics pipeline: the opening, a PDF circle book, page folding, and frame times. Runs on GitHub only. */
@RunWith(AndroidJUnit4::class)
class DeviceTest {
    private val ins = InstrumentationRegistry.getInstrumentation()
    private val d = UiDevice.getInstance(ins)
    private val failures = mutableListOf<String>()
    private var n = 0
    private fun sh(c: String) = d.executeShellCommand(c)
    private fun shot(name: String) { sh("screencap -p /sdcard/Download/w%02d-%s.png".format(java.util.Locale.ROOT, ++n, name)) }
    private fun tap(label: String, wait: Long = 9000): Boolean {
        val end = System.currentTimeMillis() + wait
        while (System.currentTimeMillis() < end) { val o = d.findObject(By.text(label)) ?: d.findObject(By.desc(label)); if (o != null) { o.click(); Thread.sleep(900); return true }; Thread.sleep(200) }
        failures += "missing $label"; shot("missing"); return false
    }
    private fun at(x: Float, y: Float) = "${(d.displayWidth * x).toInt()} ${(d.displayHeight * y).toInt()}"
    private fun fold(name: String) {
        sh("input motionevent DOWN ${at(.10f, .80f)}")
        for (k in 1..6) sh("input motionevent MOVE ${at(.10f + k * .085f, .80f - k * .01f)}")
        shot(name)
        sh("input motionevent UP ${at(.62f, .74f)}"); Thread.sleep(1200)
    }

    @Test fun walk() {
        Configurator.getInstance().waitForIdleTimeout = 0; Configurator.getInstance().waitForSelectorTimeout = 0
        sh("settings put system user_rotation 0")
        val today = LocalDate.now()
        fun circle(source: String) = obj("id" to "club-$source", "title" to "كتاب المجلس", "author" to "مؤلف", "pdf_id" to source, "joined" to true, "members" to 4, "points" to 0, "rank" to 1, "today" to today.toString(),
            "days" to org.json.JSONArray(listOf(obj("day" to today.toString(), "from" to 1, "to" to 3), obj("day" to today.plusDays(1).toString(), "from" to 4, "to" to 6))), "wards" to org.json.JSONArray(), "done" to org.json.JSONArray(), "board" to org.json.JSONArray())
        var now = circle("pdf-test")
        rehearsal = { p -> if (p.contains("://")) null else if (p == "majlis") now else throw ServiceError("network") }
        val scene = ActivityScenario.launch(MainActivity::class.java)
        Thread.sleep(700); shot("opening"); Thread.sleep(500); shot("opening"); Thread.sleep(400); shot("opening"); Thread.sleep(3500)
        lateinit var s: Library
        scene.onActivity { a ->
            s = ViewModelProvider(a)[Library::class.java]
            val f = Library::class.java.getDeclaredField("account\$delegate").apply { isAccessible = true }
            @Suppress("UNCHECKED_CAST") (f.get(s) as androidx.compose.runtime.MutableState<org.json.JSONObject?>).value = obj("id" to "test", "name" to "أحمد", "token" to "test")
            val pdf = PdfDocument(); val pen = Paint(Paint.ANTI_ALIAS_FLAG).apply { textSize = 15f; textAlign = Paint.Align.RIGHT }
            for (i in 1..6) { val p = pdf.startPage(PdfDocument.PageInfo.Builder(420, 620, i).create()); for (l in 1..22) p.canvas.drawText("الصفحة $i السطر $l: الوقت أنفس ما عنيت بحفظه وأراه أسهل ما عليك يضيع", 390f, 40f + l * 24, pen); pdf.finishPage(p) }
            s.file(Book("pdf-test", "", "")).outputStream().use { pdf.writeTo(it) }; pdf.close()
            s.set("hello", true); s.showCircle(now)
        }
        Thread.sleep(1500); shot("after-opening"); if (d.findObject(By.text("ابدأ")) != null) tap("ابدأ")
        tap("حسابي"); tap("مجلس القراءة"); Thread.sleep(1500); shot("council")
        if (tap("اقرأ الورد")) { Thread.sleep(3500); shot("pdf"); fold("pdf-fold"); shot("pdf-next"); sh("input tap ${at(.1f, .5f)}"); Thread.sleep(1300); shot("pdf-ward-end") }
        if (d.findObject(By.text("أتممت الورد")) == null) failures += "ward pill did not reach the end"
        scene.onActivity { it.onBackPressedDispatcher.onBackPressed() }; Thread.sleep(1500)
        if (d.findObject(By.text("تمّ")) != null) tap("تمّ")
        now = circle("sh-96882"); scene.onActivity { s.showCircle(now) }; Thread.sleep(900)
        if (tap("اقرأ الورد")) {
            Thread.sleep(6000); shot("leaf"); fold("leaf-fold"); shot("leaf-next")
            for (k in 1..5) { sh("input tap ${at(.1f, .5f)}"); Thread.sleep(1500) }
            sh("dumpsys gfxinfo app.waqti.thameen reset")
            for (k in 1..4) { sh("input swipe ${at(.1f, .75f)} ${at(.8f, .7f)} 450"); Thread.sleep(1100); sh("input swipe ${at(.9f, .75f)} ${at(.2f, .7f)} 450"); Thread.sleep(1100) }
            sh("dumpsys gfxinfo app.waqti.thameen").lineSequence().filter { l -> listOf("Total frames", "Janky", "percentile", "Slow").any { it in l } }.forEach { android.util.Log.i("WAQTI", it) }
            shot("leaf-later")
        }
        rehearsal = null
        assertTrue(failures.joinToString("\n"), failures.isEmpty())
    }
}
