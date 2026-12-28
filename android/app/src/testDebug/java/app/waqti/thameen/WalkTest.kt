package app.waqti.thameen

import android.app.Application
import android.graphics.Bitmap
import android.graphics.Canvas
import android.os.Looper
import android.view.View
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File
import java.time.Duration
import java.time.LocalDate

/**
 * Opens the real activity with no device, uses it as a reader would (against the live Shamela site),
 * and saves a picture of every step to build/walk/. Runs on GitHub, never on the laptop.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class, qualifiers = "ar-rJO-ldrtl-w411dp-h891dp-xhdpi")
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class WalkTest {
    @get:Rule val c = createAndroidComposeRule<MainActivity>()
    private val failures = mutableListOf<String>()
    private var n = 0

    private val began = System.currentTimeMillis()
    private fun log(s: String) = File("build/walk/log.txt").apply { parentFile?.mkdirs() }.appendText("${(System.currentTimeMillis() - began) / 1000}s $s\n")
    private fun tick(ms: Long = 64) {
        c.mainClock.advanceTimeBy(ms)
        shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(ms))
        Thread.sleep(4)
    }
    private fun rest(times: Int = 24) = repeat(times) { tick() }
    private fun nodes(label: String, part: Boolean = false) =
        c.onAllNodes((hasText(label, part) or hasContentDescription(label, part)), useUnmergedTree = true)
    private fun seen(label: String, part: Boolean = true) = nodes(label, part).fetchSemanticsNodes(false).isNotEmpty()
    private fun wait(label: String, seconds: Int = 40): Boolean {
        log("wait $label")
        val end = System.currentTimeMillis() + seconds * 1000
        while (!seen(label)) { tick(); if (System.currentTimeMillis() > end) { failures += "waiting for $label"; shot("waiting"); return false } }
        rest(12)
        return true
    }
    private fun tap(label: String, part: Boolean = false, last: Boolean = false, settle: Int = 26) {
        log("tap $label")
        try {
            val all = nodes(label, part)
            val count = all.fetchSemanticsNodes(false).size
            if (count == 0) { failures += "missing $label"; shot("missing"); return }
            val node = all[if (last) count - 1 else 0]
            node.performTouchInput { click() }
            rest(settle)
        } catch (e: Throwable) { failures += "tap $label: ${e.message?.take(160)}" }
    }
    /** سحب عادي حتى يظهر العنصر في وسط الشاشة: نزولًا ثم صعودًا. */
    private fun look(label: String) {
        log("look $label")
        val h = c.activity.window.decorView.height
        fun inside() = nodes(label, true).fetchSemanticsNodes(false).any { it.boundsInRoot.top > h * .12f && it.boundsInRoot.bottom < h * .80f && it.boundsInRoot.height > 0 }
        repeat(26) { if (inside()) return; drag(.5f, .72f, .5f, .38f) }
        repeat(28) { if (inside()) return; drag(.5f, .38f, .5f, .72f) }
        failures += "never found $label"; shot("lost")
    }
    private fun settle() { repeat(90) { tick(); Thread.sleep(40) } }
    private fun waitPage() { val end = System.currentTimeMillis() + 40000; while (seen("تُجلب الصفحة") || seen("نفتح الكتاب")) { tick(); Thread.sleep(20); if (System.currentTimeMillis() > end) { failures += "page never came"; break } }; rest(30) }
    private fun root() = c.onAllNodes(isRoot())[0]
    private fun drag(fx: Float, fy: Float, tx: Float, ty: Float) { root().performTouchInput { swipe(Offset(width * fx, height * fy), Offset(width * tx, height * ty), 220) }; rest(26) }
    private fun touch(x: Float, y: Float) { root().performTouchInput { click(Offset(width * x, height * y)) }; rest(20) }
    private fun back() {
        log("back")
        c.runOnUiThread {
            val w = android.view.inspector.WindowInspector.getGlobalWindowViews()
            if (w.size > 1) for (a in 0..1) w.last().dispatchKeyEvent(android.view.KeyEvent(a, android.view.KeyEvent.KEYCODE_BACK))
            else c.activity.onBackPressedDispatcher.onBackPressed()
        }
        rest(40)
    }
    private fun shot(name: String) {
        log("shot $name")
        val views = android.view.inspector.WindowInspector.getGlobalWindowViews()
        val w = c.activity.window.decorView.width
        val h = c.activity.window.decorView.height
        val image = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(image)
        views.filter { it.visibility == View.VISIBLE && it.width > 0 }.forEachIndexed { i, v -> if (i > 0) canvas.drawColor(0x66000000); v.draw(canvas) }
        val f = File("build/walk/%02d-%s.png".format(java.util.Locale.ROOT, ++n, name))
        f.parentFile?.mkdirs()
        f.outputStream().use { image.compress(Bitmap.CompressFormat.PNG, 90, it) }
    }
    /** الصورة كما يرسمها معالج الرسوم، لا لوحة البرمجيات: تمرّ بألواح الصفحات المحفوظة. */
    private fun gpu(name: String) {
        try {
            System.setProperty("robolectric.pixelCopyRenderMode", "hardware")
            val v = c.activity.window.decorView; val w = v.width; val h = v.height
            val reader = android.media.ImageReader.newInstance(w, h, android.graphics.PixelFormat.RGBA_8888, 2)
            val node = android.graphics.RenderNode("page").apply { setPosition(0, 0, w, h) }
            val canvas = node.beginRecording(); log("gpu canvas " + canvas.isHardwareAccelerated); v.draw(canvas); node.endRecording()
            val k = android.graphics.HardwareRenderer().apply { setSurface(reader.surface); setContentRoot(node); start() }
            log("gpu sync " + k.createRenderRequest().setWaitForPresent(true).syncAndDraw())
            val image = reader.acquireNextImage()
            val b = Bitmap.createBitmap(image.planes[0].rowStride / 4, h, Bitmap.Config.ARGB_8888).apply { copyPixelsFromBuffer(image.planes[0].buffer) }
            File("build/walk/%02d-%s.png".format(java.util.Locale.ROOT, ++n, name)).outputStream().use { b.compress(Bitmap.CompressFormat.PNG, 90, it) }
            k.destroy()
        } catch (e: Throwable) { log("gpu failed: $e " + e.stackTrace.take(6)) }
    }
    private fun store(): Library { var s: Library? = null; c.activityRule.scenario.onActivity { s = androidx.lifecycle.ViewModelProvider(it)[Library::class.java] }; return s!! }

    private fun saved(name: String) = org.json.JSONObject(javaClass.getResourceAsStream("/$name")!!.bufferedReader().readText())
    private fun ui(block: (Library) -> Unit) { val s = store(); c.runOnUiThread { block(s) } }

    @Test(timeout = 1500000) fun reader() {
        c.mainClock.autoAdvance = false
        for (k in 1..96) { tick(48); Thread.sleep(20); if (k % 12 == 0) shot("opening-$k") }; rest(60)
        wait("نقرأ الكتاب معًا"); shot("intro-initiative"); tap("التالي"); rest(30); wait("مقهى ومكتبة في إربد"); shot("intro-place"); tap("التالي"); rest(30)
        wait("ماذا تحب أن تقرأ؟"); shot("intro-likes"); tap("التالي"); rest(30); wait("أي قارئ أنت؟"); shot("intro-reader"); tap("التالي"); rest(30)
        wait("كم من الوقت تريد أن تقرأ"); shot("welcome"); tap("ابدأ"); rest(30); shot("today-new"); drag(.5f, .8f, .5f, .2f); shot("today-new-2"); drag(.5f, .2f, .5f, .9f)
        tap("المكتبة"); wait("كتابًا"); rest(); shot("library"); drag(.5f, .8f, .5f, .2f); shot("library-2"); drag(.5f, .8f, .5f, .2f); shot("library-3")
        look("الرقائق والآداب"); tap("الرقائق والآداب", true); rest(40); shot("hall"); tap("عرض القائمة"); rest(); shot("hall-list"); tap("قصير"); rest(40); tap("رتّب الكتب", true); rest(40); tap("الأقصر أولًا"); rest(40); shot("hall-short"); back()
        repeat(4) { drag(.5f, .3f, .5f, .95f) }; tap("اختر لي كتابًا", true); rest(50); shot("choose"); tap("اقترح غيره"); rest(50); tap("الحديث الشريف"); tap("متوسط"); rest(50); shot("choose-2"); if (listOf("مكارم الأخلاق", "الرحلة في طلب الحديث", "شرف أصحاب الحديث", "محاسبة النفس", "عمدة الأحكام", "نزهة النظر").none { seen(it) }) failures += "the book is not of the chosen field and length"; if (!seen("بوِردك تختمه في")) failures += "no days at the goal"; back()
        repeat(4) { drag(.5f, .3f, .5f, .95f) }; tap("كتاب أو مؤلف أو عبارة"); rest()
        c.onAllNodes(hasSetTextAction())[0].performTextInput("صيد الخاطرر"); rest(50); shot("search-near"); if (!seen("أقربها إليه")) failures += "no nearest title"; tap("مسح"); rest(); c.onAllNodes(hasSetTextAction())[0].performTextInput("صيد الخاطر"); rest(); shot("search-title")
        tap("داخل النصوص"); wait("ابن الجوزي", 45); rest(); shot("search-text"); back()

        look("قيمة الوقت"); tap("قيمة الوقت"); rest(); shot("path"); tap("قيمة الزمن عند العلماء"); wait("زمن القراءة", 45); rest(); shot("book")
        tap("عن الكتاب"); rest(); shot("book-about"); drag(.5f, .3f, .5f, .9f)
        tap("اقرأ", settle = 10); shot("cover-opening"); rest(70); waitPage(); shot("first-look"); if (seen("ابدأ القراءة")) tap("ابدأ القراءة") else failures += "no first look"; rest(30); shot("leaf-first")
        root().performTouchInput { down(Offset(width * .12f, height * .80f)) }; rest(2)
        for (k in 1..9) { root().performTouchInput { moveTo(Offset(width * (.12f + k * .055f), height * (.80f - k * .006f))) }; tick(32) }
        shot("leaf-curl"); gpu("gpu-curl")
        for (k in 1..4) { root().performTouchInput { moveTo(Offset(width * (.61f + k * .06f), height * .74f)) }; tick(32) }
        root().performTouchInput { up() }; rest(40)
        repeat(14) { touch(.1f, .5f); rest(26) }
        repeat(4) { tick(16000); touch(.1f, .5f); rest(26) }
        shot("leaf-page"); gpu("gpu-page"); if (seen("هذه آخر صفحة")) failures += "turning stopped early"
        touch(.5f, .5f); rest(); shot("reader-tools")
        tap("المظهر"); rest(); shot("reader-look"); tap("ليل"); tap("الخط"); tap("شهرزاد"); rest(); back(); rest(30); shot("leaf-night")
        ui { it.set("paper", 1); it.set("type", 0) }; rest(40)
        if (!seen("أغلق الكتاب")) touch(.5f, .5f)
        tap("الفهرس"); rest(); shot("reader-contents"); back()
        if (!seen("أغلق الكتاب")) touch(.5f, .5f)
        tap("بحث"); rest(); tap("كامل الكتاب عبر الإنترنت"); rest(); runCatching { c.onAllNodes(hasSetTextAction())[0].performTextInput("الوقت") }.onFailure { failures += "no search field" }; rest(6); tap("ابحث", last = true); wait("ص ", 30); rest(); shot("reader-search"); back()
        if (seen("أغلق الكتاب")) touch(.5f, .5f)
        root().performTouchInput { longClick(Offset(width * .6f, height * .34f), 900) }; rest(30); shot("picked"); if (seen("معنى وبحث")) { tap("معنى وبحث"); rest(30) }; shot("word")
        if (seen("المعاجم")) { tap("المعاجم"); rest(); settle(); shot("word-lexicon"); tap("الجملة"); rest(); shot("sentence"); tap("لون ٢") } else failures += "no passage sheet"
        rest(30); shot("highlighted")

        // السؤال من داخل الصفحة: الجواب المحفوظ من الخادم نفسه
        val book = Shamela.book(96882)!!
        val at = store().int("pos-" + book.id)
        ui { s -> s.set("askCorner", 1); for ((m, f) in listOf("compare" to "compare.json", "quiz" to "quiz.json")) { val q = question("", m, b = book, page = at); s.keepAsk(q.toString(), q, saved(f)) } }
        rest(); tap("اسأل عن هذه الصفحة"); rest(); shot("ask-sheet"); tap("قارن بكتب أخرى"); rest(40); shot("ask-compare"); tap("أدوات أخرى"); rest(); tap("اختبر فهمي"); rest(40); shot("ask-quiz")
        runCatching { c.onAllNodes(hasText("ترتيب الأعمال من الأفضل إلى الأفضل"), true)[0].performTouchInput { click() } }; rest(30); shot("ask-quiz-right"); back(); rest(30)
        tick(30000)
        ui { it.set("ruler", 1); it.set("warm", 45) }; rest(); shot("ruler-warm"); ui { it.set("ruler", 0); it.set("warm", 0); it.set("mode", 2) }; rest(50); shot("flow"); ui { it.set("mode", 0) }; rest(50)
        // وسط الصفحة مظلَّل: اللمسة الأولى تحدّده، والثانية تفتح الأدوات
        repeat(2) { if (!seen("أغلق الكتاب")) { touch(.5f, .5f); rest(16) } }
        tap("أغلق الكتاب"); rest(60); shot("harvest"); tap("تمّ"); rest(40); shot("book-started")
        tap("خطة ختم"); rest(); shot("plan"); tap("ابدأ الخطة"); rest(50); tap("إلى رف"); rest(); runCatching { c.onAllNodes(hasSetTextAction())[0].performTextInput("كتب العمر") }; rest(6); tap("أنشئ الرف", part = true); rest(); shot("rack"); back(); back(); back()

        // اسأل: سؤال حيّ من الشاملة، ثم جواب الخادم المحفوظ
        tap("اسأل"); rest(40); shot("ask"); tap("معنى كلمة"); rest(30); shot("ask-start"); if (!seen("ما معنى كلمة مغبون؟")) failures += "no examples of the kind"; tap("معنى كلمة"); rest(); drag(.5f, .8f, .5f, .3f); shot("ask-2"); drag(.5f, .3f, .5f, .9f)
        runCatching { c.onAllNodes(hasSetTextAction())[0].performTextInput("شرف الزمان") }.onFailure { failures += "no ask field" }; rest(30); shot("ask-typing")
        tap("اسأل الكتب: شرف الزمان"); rest(10); shot("ask-waiting")
        val end = System.currentTimeMillis() + 100000; var pictured = false
        while (!seen("والاقتباسات مطابقة لنصها") && !seen("هذه مواضع تتصل بسؤالك") && !seen("افتح الكتاب") && System.currentTimeMillis() < end) { tick(); Thread.sleep(16); if (!pictured && seen("وجدنا هذا")) { rest(14); shot("ask-arriving"); pictured = true } }
        rest(30); shot("ask-live"); log("live " + if (seen("والاقتباسات مطابقة لنصها")) "answer" else if (seen("هذه مواضع تتصل بسؤالك")) "passages" else "nothing"); if (!seen("افتح")) failures += "no live answer"
        val door = if (seen("افتح الكتاب")) "افتح الكتاب" else "افتح"; look(door); tap(door); rest(70); waitPage(); shot("arrived"); if (!seen("أغلق الكتاب")) touch(.5f, .5f); tap("أغلق الكتاب"); rest(60); if (seen("شارك الحصاد")) tap("تمّ"); back()
        ui { s -> val q = question("ما حكم صيام الست من شوال؟ وهل خالف فيه أحد؟"); s.keepAsk(q.toString(), q, saved("answer.json")) }
        rest(); if (seen("مسح", false)) tap("مسح"); look("ما حكم صيام الست"); tap("ما حكم صيام الست", true); rest(50); shot("answer"); drag(.5f, .8f, .5f, .2f); shot("answer-2"); drag(.5f, .8f, .5f, .2f); shot("answer-3"); back()
        // جواب من نصوص الكتب: المؤكد، ثم القريب في الليل
        ui { s -> val q = question("أنا مرضع وخفت على ولدي فأفطرت أياما من رمضان، ماذا علي؟"); s.keepAsk(q.toString(), q, saved("found.json")) }
        rest(); if (seen("مسح", false)) tap("مسح"); look("أنا مرضع وخفت"); tap("أنا مرضع وخفت", true); rest(50); if (seen("جواب مسألتك") || !seen("للاستئناس")) failures += "legacy fatwa outside its section"; shot("found"); drag(.5f, .8f, .5f, .2f); shot("found-2"); drag(.5f, .8f, .5f, .2f); shot("found-3"); /* the last line of the page: already in sight, and never in the middle */ tap("أبلغ عن خطأ في هذا الجواب"); rest(30); shot("flag-answer"); if (!seen("ليس جواب سؤالي")) failures += "an answer cannot be reported"; back(); back()
        ui { s -> val q = question("مرضع في السفر أفطرت خوفا على رضيعها، هل تطعم؟"); s.keepAsk(q.toString(), q, saved("found.json").put("level", "near")); s.set("theme", 2) }
        rest(); if (seen("مسح", false)) tap("مسح"); look("مرضع في السفر"); tap("مرضع في السفر", true); rest(50); shot("found-near"); back(); ui { it.set("theme", 1) }; rest()

        // صحيح البخاري: تراجم الرواة
        ui { it.position(Shamela.book(1681)!!, 24, 11208) }; rest(); tap("اليوم"); rest(40); tap("أكمل"); rest(80); waitPage(); shot("bukhari")
        for (y in listOf(.13f, .17f, .21f, .25f)) { if (seen("ترجمة الراوي")) break; for (x in listOf(.5f, .35f, .65f)) { touch(x, y); rest(10); if (seen("أغلق الكتاب")) touch(.5f, .6f); if (seen("ترجمة الراوي")) break } }
        if (seen("ترجمة الراوي")) { settle(); shot("narrator"); back() } else failures += "no narrator"
        if (!seen("أغلق الكتاب")) touch(.5f, .75f)
        tap("أغلق الكتاب"); rest(60); if (seen("شارك الحصاد")) tap("تمّ")

        // شهران من القراءة لرؤية الرحلة ممتلئة
        ui { s ->
            (1L..70L).forEach { d -> if (d % 9 != 5L) { s.set("min-" + LocalDate.now().minusDays(d), (8 + d * 7 % 34).toInt()); s.set("pg-" + LocalDate.now().minusDays(d), (3 + d % 12).toInt()) } }
            listOf(24 to 320, 32 to 210, 3 to 140, 18 to 90).forEach { (k, v) -> s.set("cat-$k", v) }
            listOf(3, 5, 6, 8, 15).forEach { s.set("cen-$it", 60) }
            s.set("min-" + LocalDate.now(), 14); s.set("goals", 31)
            s.position(Shamela.book(96882)!!, 16, 50)
        }
        rest(60); settle(); shot("today"); drag(.5f, .8f, .5f, .25f); shot("today-2"); drag(.5f, .8f, .5f, .2f); shot("today-3"); drag(.5f, .8f, .5f, .2f); shot("today-4")
        tap("المكتبة"); rest(40); shot("library-used")
        tap("الساعة"); rest(40); shot("focus"); tap("أي كتاب تقرأ؟"); rest(); shot("focus-book"); back(); tap("خيارات الجلسة"); rest(); shot("focus-more"); back()
        // الإصبع يدير الساعة حول عنقها، والرمل ينهار داخلها
        fun around(deg: Double) = Offset(c.activity.window.decorView.width * (.5f + .36f * kotlin.math.cos(Math.toRadians(deg)).toFloat()), c.activity.window.decorView.height * .32f + c.activity.window.decorView.width * .36f * kotlin.math.sin(Math.toRadians(deg)).toFloat())
        root().performTouchInput { down(around(0.0)) }; rest(2)
        for (d in 4..52 step 4) { root().performTouchInput { moveTo(around(d.toDouble())) }; tick(24) }
        rest(6); shot("focus-turning"); for (d in 56..148 step 4) { root().performTouchInput { moveTo(around(d.toDouble())) }; tick(24) }; rest(4); shot("focus-turning-2")
        root().performTouchInput { up() }; rest(60); if (!seen("توقّف")) tap("ابدأ"); rest(60); Thread.sleep(1500); rest(6); shot("focus-running"); tap("رجوع"); rest(30); shot("dock-running")
        tap("حسابي"); rest(40); shot("account"); look("وِردي اليومي"); tap("وِردي اليومي", true); rest(40); shot("goal"); back(); look("احفظ نسخة احتياطية"); shot("account-2"); drag(.5f, .2f, .5f, .9f); drag(.5f, .2f, .5f, .9f); tap("ادخل أو أنشئ حسابًا"); rest(40); tap("حساب جديد"); rest(40); shot("register"); if (!seen("توافق على شروط الاستخدام")) failures += "no terms at registration"; back()

         drag(.5f, .2f, .5f, .9f); drag(.5f, .2f, .5f, .9f)
        tap("رحلتي وأوسمتي"); rest(50); shot("journey"); drag(.5f, .8f, .5f, .2f); shot("journey-2"); drag(.5f, .3f, .5f, .95f); drag(.5f, .3f, .5f, .95f); tap("الأوسمة"); rest(40); shot("journey-3"); tap("خزانتي"); rest(40); shot("journey-4"); repeat(3) { drag(.25f, .44f, .85f, .44f) }; tap("ساعة الذهب", true); rest(50); shot("road"); if (!seen("الطريق إلى «ساعة الذهب»")) failures += "no road to the gold glass"; back(); back()
        tap("مجلس القراءة"); rest(50); shot("council-guest"); back()
        // مقتطفات من كتابين ولونين: الترشيح، والحذف الذي يُستعاد
        ui { s -> s.set("quotes", org.json.JSONArray(listOf(
            obj("i" to "a", "b" to "sh-96882", "t" to "قيمة الزمن عند العلماء", "a" to "عبد الفتاح أبو غدة", "n" to "ص ٥٨", "x" to "والوقت أنفس ما عنيت بحفظه، وأراه أسهل ما عليك يضيع", "c" to 0, "d" to s.day.toString()),
            obj("i" to "b", "b" to "sh-12028", "t" to "صيد الخاطر", "a" to "ابن الجوزي", "n" to "ص ٣٣", "x" to "ينبغي للإنسان أن يعرف شرف زمانه، وقدر وقته", "c" to 1, "k" to "أبدأ بها يومي", "d" to s.day.toString()),
            obj("i" to "c", "b" to "sh-12028", "t" to "صيد الخاطر", "a" to "ابن الجوزي", "n" to "ص ٤٠", "x" to "من تفكر في عواقب الدنيا أخذ الحذر", "c" to 0, "d" to s.day.toString())))) }
        drag(.5f, .3f, .5f, .9f); look("مقتطفاتي"); tap("مقتطفاتي"); rest(50); shot("quotes"); tap("صيد الخاطر  ٢"); rest(40); if (seen("والوقت أنفس")) failures += "the other book is still there"; tap("لون ٢"); rest(40); shot("quotes-one")
        tap("ينبغي للإنسان", true); rest(50); tap("احذف المقتطف"); rest(30); if (store().quotes.size != 2) failures += "not deleted"; shot("undo"); tap("تراجع"); rest(30); if (store().quotes.map { it.optString("i") } != listOf("a", "b", "c")) failures += "not brought back"; back()
        ui { it.set("theme", 2) }; rest(); shot("account-dark"); tap("اليوم"); rest(40); shot("today-dark"); tap("المكتبة"); rest(40); shot("library-dark"); tap("اسأل"); rest(40); shot("ask-dark"); ui { it.set("theme", 1) }
        ui { it.harvest = Harvest(Shamela.book(96882), 1560, 14, 3100, 26, true) }; rest(50); shot("harvest-goal")

        // البطاقات والأداة الخارجية
        c.runOnUiThread {
            val a = c.activity
            fun keep(b: Bitmap, name: String) = File("build/walk/%02d-%s.png".format(java.util.Locale.ROOT, ++n, name)).outputStream().use { b.compress(Bitmap.CompressFormat.PNG, 90, it) }
            keep(quoteCard(a, "الوقتُ أنفسُ ما عُنيتَ بحفظه وأراه أسهلَ ما عليك يضيعُ", "قيمة الزمن عند العلماء", "عبد الفتاح أبو غدة، ص ٥٨", 45), "card")
            keep(quoteCard(a, "العلم يهتف بالعمل، فإن أجابه وإلا ارتحل.", "اقتضاء العلم العمل", "الخطيب البغدادي، ص ٣٦", 28), "card-short")
            keep(quoteCard(a, List(9) { "ينبغي للإنسان أن يعرف شرف زمانه، وقدر وقته، فلا يضيع منه لحظة في غير قربة." }.joinToString(" "), "صيد الخاطر", "ابن الجوزي، ص ٣٣", 357), "card-long")
            // المناظر كلها تُقرأ وتُرسم، ولا يعود منظر قبل أن تمر كلها
            val all = Bitmap.createBitmap(20 * 162, 25 * 54, Bitmap.Config.ARGB_8888); val sheet = Canvas(all)
            for (i in 0 until Cards.COUNT) { val one = Cards.scene(a, i); assertTrue("scene $i", one.shapes > 1); sheet.save(); sheet.translate(i % 20 * 162f, i / 20 * 54f); sheet.scale(.15f, .15f); sheet.clipRect(0f, 0f, 1080f, 260f); sheet.drawColor(one.sky); one.draw(sheet); sheet.restore() }
            keep(all, "scenes"); assertTrue(List(Cards.COUNT) { Cards.deal(a) }.toSet().size == Cards.COUNT)
            for ((i, f) in listOf(0f, .3f, .7f, 1f).withIndex()) keep(glassBitmap(glasses[i], f, 560, 900).let { g -> Bitmap.createBitmap(560, 900, Bitmap.Config.ARGB_8888).also { o -> Canvas(o).apply { drawColor(0xff0A555E.toInt()); drawBitmap(g, 0f, 0f, null) } } }, "glass-$i")
        }
        File("build/walk/missing.txt").writeText(failures.joinToString("\n"))
        assertTrue(failures.joinToString("\n"), failures.isEmpty())
    }

    /** المجلس كما يعيشه عضو ثم مدير، بخادم تمثيلي داخل الاختبار. */
    @Test(timeout = 1260000) fun majlis() {
        n = 100
        c.mainClock.autoAdvance = false
        val today = LocalDate.now()
        val people = listOf("سلمى", "عمر", "أنت", "هدى", "مالك")
        var source = "sh-96882"; var done = 3; var answered = false; var settled = false; var wrote = false; var points = 47
        fun days(start: LocalDate) = org.json.JSONArray((0 until 10).map { obj("day" to start.plusDays(it.toLong()).toString(), "from" to 5 + it * 4, "to" to 8 + it * 4) })
        fun circle() = obj("id" to "club-test", "title" to "قيمة الزمن عند العلماء", "author" to "عبد الفتاح أبو غدة", "pdf_id" to source, "prompt" to "نقرأ على مهل، ونكتب فائدة واحدة على الأقل كل يوم.", "days" to days(today.minusDays(3)),
            "today" to today.toString(), "joined" to true, "members" to 23, "points" to points, "rank" to 3, "wards" to org.json.JSONArray((0..3).map { obj("part" to it, "n" to 21 - it * 4) }),
            "done" to org.json.JSONArray((0 until done).map { i -> obj("part" to i, "choice" to (if (i < 2 || answered && i == 3) 1 else org.json.JSONObject.NULL), "wrote" to if (i == 0 || wrote && i == 3) 1 else 0) }),
            "board" to org.json.JSONArray(people.mapIndexed { i, x -> obj("name" to x, "me" to (if (i == 2) 1 else 0), "points" to 96 - i * 17, "wards" to 4 - i / 2) }))
        fun question(told: Boolean) = obj("question" to "بمَ شبّه المؤلف الوقت في أول هذا الورد؟", "options" to org.json.JSONArray(listOf("بالنهر الجاري", "برأس المال الذي ينقص كل لحظة", "بالظل الزائل", "بالسيف القاطع"))).apply { if (told) { put("correct", 1); put("choice", 1); put("quote", "الوقت رأس مال العبد، وكل نفَس من أنفاسه جوهرة لا عوض لها") } }
        fun benefit(id: String, name: String, body: String, thanks: Int, vararg replies: org.json.JSONObject) = obj("id" to id, "name" to name, "body" to body, "mine" to 0, "thanks" to thanks, "thanked" to 0, "replies" to org.json.JSONArray(replies.toList()))
        fun ward() = obj("question" to question(answered), "pending" to false, "items" to org.json.JSONArray(listOf(
            benefit("b1", "سلمى", "وقفت عند قوله إن الوقت رأس مال لا يُستردّ. أحصيت ساعات يومي فوجدت ثلاثًا تذهب في الهاتف بلا نيّة.", 6, obj("id" to "r1", "name" to "مالك", "body" to "وأنا مثلك، جرّبت أن أترك الهاتف خارج الغرفة.", "mine" to 0)),
            benefit("b2", "عمر", "هل المقصود بالوقت هنا العمر كله، أم ساعات الفراغ وحدها؟", 1))))
        rehearsal = { path ->
            when {
                path.contains("://") -> null
                path.startsWith("majlis/ward") -> ward()
                path.startsWith("majlis/done") -> { done++; points += 15; obj("gained" to 15) }
                path.startsWith("majlis/answer") -> { answered = true; points += 10; obj("question" to question(true), "gained" to 10) }
                path.startsWith("majlis/benefit") -> { wrote = true; points += 5; obj("gained" to 5) }
                path == "majlis" -> circle()
                path == "role" -> obj("admin" to true)
                path == "blocks" -> obj("items" to org.json.JSONArray(listOf(obj("id" to "r9", "name" to "زائر"))))
                path == "block" || path == "unblock" -> obj("ok" to true)
                path == "admin/answer" -> { settled = true; obj("ok" to true) }
                path == "admin" -> obj("asks" to obj("days" to org.json.JSONArray((0L..6L).map { obj("day" to today.minusDays(it).toString(), "count" to (31 - it * 3).toInt(), "readers" to 9) }), "sure" to 96, "books" to 44, "none" to 9, "failed" to 5, "spent" to 38, "cents" to 126,
                    "flagged" to org.json.JSONArray(if (settled) emptyList<Any>() else listOf(obj("id" to "a1", "q" to "ما أفضل أوقات الحفظ عند المتقدمين؟", "lead" to "أجود الأوقات الأسحار ثم أنصاف النهار.", "reasons" to "wrong,matter", "flags" to 2)))),
                    "today" to today.toString(), "metrics" to obj("members" to 41, "today" to 12, "active" to 27, "fresh" to 6, "minutes" to 8420, "completed" to 19, "books" to 133, "answers" to 14, "posts" to 22, "reports" to 1), "quiz" to org.json.JSONArray((0L..6L).map { obj("day" to today.minusDays(it).toString(), "count" to (14 - it).toInt()) }), "plans" to org.json.JSONArray(), "reports" to org.json.JSONArray(), "posts" to org.json.JSONArray())
                path.startsWith("admin/majlis?") -> circle().put("wards", org.json.JSONArray((0..3).map { obj("part" to it, "done" to 21 - it * 4, "answered" to 18 - it * 4, "correct" to 13 - it * 3) })).put("questions", org.json.JSONArray((0..4).map { question(true).put("part", it) }))
                    .put("flags", org.json.JSONArray(listOf(obj("id" to "b9", "name" to "زائر", "body" to "إعلان لا صلة له بالكتاب"))))
                else -> throw ServiceError("network")
            }
        }
        ui { s ->
            val f = Library::class.java.getDeclaredField("account\$delegate").apply { isAccessible = true }
            @Suppress("UNCHECKED_CAST") (f.get(s) as androidx.compose.runtime.MutableState<org.json.JSONObject?>).value = obj("id" to "test", "name" to "أحمد", "token" to "test")
            s.set("hello", true); s.admin = true; s.showCircle(circle())
        }
        rest(90); repeat(2) { if (seen("تخطَّ")) { tap("تخطَّ"); rest(40) } }; if (seen("كم من الوقت تريد أن تقرأ")) { tap("ابدأ"); rest(40) }
        wait("اليوم"); settle(); drag(.5f, .8f, .5f, .45f); shot("m-today"); look("مجلس القراءة"); tap("مجلس القراءة"); rest(40); settle(); drag(.5f, .3f, .5f, .9f); shot("m-council"); drag(.5f, .8f, .5f, .25f); shot("m-council-2"); drag(.5f, .8f, .5f, .2f); shot("m-council-3")
        drag(.5f, .2f, .5f, .9f); drag(.5f, .2f, .5f, .9f); tap("كيف تُحسب النقاط؟"); rest(30); shot("m-points"); back()
        look("اقرأ الورد"); tap("اقرأ الورد"); rest(70); waitPage()
        if (seen("المس الوسط")) { if (seen("بقي ٤ صفحات") || seen("بقي ٣ صفحات")) failures += "the ward button covers the first look"; tap("ابدأ القراءة"); rest(50) }
        shot("m-reading")
        val end = System.currentTimeMillis() + 60000
        while (!seen("أتممت الورد") && System.currentTimeMillis() < end) { touch(.1f, .5f); rest(26) }
        shot("m-ward-end"); tap("أتممت الورد", settle = 10); shot("m-gained"); rest(60); if (seen("شارك الحصاد")) tap("تمّ"); rest(40); wait("سؤال الورد"); shot("m-ward")
        tap("برأس المال الذي ينقص كل لحظة"); rest(60); shot("m-answered"); drag(.5f, .75f, .5f, .35f); shot("m-benefits"); drag(.5f, .8f, .5f, .3f); shot("m-benefits-2"); tap("أبلغ"); rest(30); shot("m-flag"); if (!seen("احظر")) failures += "a writer cannot be blocked"; tap("تراجع"); rest(30)
        runCatching { c.onAllNodes(hasSetTextAction())[0].performTextInput("سأجعل أول ساعة من يومي للقراءة قبل أي شاشة") }.onFailure { failures += "no benefit field" }; rest(20); look("انشرها في المجلس"); tap("انشرها في المجلس"); rest(60); shot("m-posted"); back(); rest(30)
        repeat(5) { drag(.5f, .8f, .5f, .2f) }; tap("إدارة هذا المجلس"); rest(40); shot("m-desk"); drag(.5f, .8f, .5f, .3f); shot("m-desk-2"); drag(.5f, .3f, .5f, .9f); tap("الورد الأول"); rest(30); shot("m-question"); back(); back(); rest(20); back(); rest(20)
        tap("حسابي"); rest(40); look("إدارة المبادرة"); tap("إدارة المبادرة"); rest(40); shot("m-admin"); drag(.5f, .8f, .5f, .2f); shot("m-admin-2"); drag(.5f, .8f, .5f, .2f); shot("m-admin-3"); repeat(3) { drag(.5f, .2f, .5f, .9f) }
        tap("البلاغات"); rest(20); if (!seen("ما أفضل أوقات الحفظ عند المتقدمين؟")) failures += "no reported answer"; shot("m-admin-flags"); tap("أزله"); rest(20); tap("أكّد"); rest(30); if (seen("ما أفضل أوقات الحفظ عند المتقدمين؟")) failures += "the reported answer stayed"
        tap("مجلس جديد"); rest(30); shot("m-new"); tap("كتاب ورقي"); rest(10)
        for ((i, v) in listOf("أدب الطلب", "الشوكاني", "1", "180").withIndex()) runCatching { c.onAllNodes(hasSetTextAction())[i].performTextReplacement(v) }.onFailure { failures += "new majlis field $i" }
        rest(20); drag(.5f, .8f, .5f, .3f); shot("m-new-2"); tap("اعقد المجلس"); rest(30); shot("m-new-sure"); back()
        ui { it.showCircle(circle().put("done", org.json.JSONArray((0 until 10).map { i -> obj("part" to i, "choice" to 1, "wrote" to 1) })).put("days", days(today.minusDays(9))).put("points", 214).put("rank", 1)) }
        c.runOnUiThread { File("build/walk/${++n}-diploma.png").outputStream().use { diploma(c.activity, "أحمد العلي", "قيمة الزمن عند العلماء", "عبد الفتاح أبو غدة", 214, 10).compress(Bitmap.CompressFormat.PNG, 90, it) } }
        // كتاب مرفوع بصيغة PDF
        try {
            val pdf = android.graphics.pdf.PdfDocument(); val pen = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply { textSize = 15f; textAlign = android.graphics.Paint.Align.RIGHT }
            for (i in 1..24) { val q = pdf.startPage(android.graphics.pdf.PdfDocument.PageInfo.Builder(420, 620, i).create()); for (l in 1..22) q.canvas.drawText("الصفحة $i السطر $l: الوقت أنفس ما عنيت بحفظه", 390f, 40f + l * 24, pen); pdf.finishPage(q) }
            ui { s -> s.file(Book("pdf-test", "", "")).outputStream().use { pdf.writeTo(it) } }
            log("pdf bytes " + store().file(Book("pdf-test", "", "")).length())
            source = "pdf-test"; done = 3
            back(); back(); tap("حسابي"); rest(20); tap("مجلس القراءة"); rest(40); tap("اقرأ الورد"); rest(60); settle(); shot("pdf-page"); log("pdf seen " + seen("صفحة ١٧"))
            root().performTouchInput { down(Offset(width * .12f, height * .80f)) }; rest(2)
            for (k in 1..9) { root().performTouchInput { moveTo(Offset(width * (.12f + k * .055f), height * (.80f - k * .006f))) }; tick(32) }
            shot("pdf-curl"); root().performTouchInput { up() }; rest(30)
        } catch (e: Throwable) { log("pdf failed: $e " + e.stackTrace.take(5)) }
        rehearsal = null
        File("build/walk/missing-majlis.txt").writeText(failures.joinToString("\n"))
        assertTrue(failures.joinToString("\n"), failures.isEmpty())
    }
}
