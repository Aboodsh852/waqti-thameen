package app.waqti.thameen

import android.Manifest
import android.app.*
import android.appwidget.*
import android.content.*
import android.content.pm.PackageManager
import android.graphics.*
import android.graphics.drawable.Icon
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.os.SystemClock
import android.provider.Settings
import android.text.*
import android.widget.RemoteViews
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.graphics.drawscope.CanvasDrawScope
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.unit.*
import androidx.core.content.FileProvider
import androidx.core.content.res.ResourcesCompat
import java.io.File
import java.time.*

// ================================================================ التذكير والإشعارات
object Bell {
    private const val DAILY = "daily"
    private const val CLOCK = "clock"
    const val END = "end"
    const val PERMIT = Manifest.permission.POST_NOTIFICATIONS
    /** شاشة الساعة أمام القارئ: يرى النهاية ويسمع جرسها. */
    var facing = false
    /** آخر ثانية حُسبت له في كتاب من كتب التطبيق، بساعة الجهاز الداخلية. */
    var reading = -10_000L
    private fun prefs(c: Context) = c.getSharedPreferences("bell", 0)
    fun time(c: Context) = prefs(c).getInt("at", -1)
    private fun pending(c: Context, action: String, code: Int) =
        PendingIntent.getBroadcast(c, code, Intent(c, BellReceiver::class.java).setAction(action), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    private fun alarms(c: Context) = c.getSystemService(AlarmManager::class.java)

    private fun channels(c: Context) = c.getSystemService(NotificationManager::class.java).also {
        it.createNotificationChannel(NotificationChannel(DAILY, "تذكير الوِرد", NotificationManager.IMPORTANCE_DEFAULT))
        it.createNotificationChannel(NotificationChannel(CLOCK, "ساعة القراءة", NotificationManager.IMPORTANCE_LOW))
        it.createNotificationChannel(NotificationChannel(END, "انتهاء الجلسة والاستراحة", NotificationManager.IMPORTANCE_HIGH))
    }
    private fun open(c: Context, to: String) = PendingIntent.getActivity(c, to.hashCode(), Intent(c, MainActivity::class.java).putExtra("open", to).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    /** الشاشة التي طلبها الإشعار. والعودة من التطبيقات الأخيرة تحمل الطلب القديم نفسه، فلا يُعاد. */
    fun door(i: Intent) = if ((i.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0) "" else i.getStringExtra("open").orEmpty()
    private fun note(c: Context, channel: String) = Notification.Builder(c, channel).setSmallIcon(R.drawable.ic_glass).setColor(0xff207E86.toInt()).setAutoCancel(true)

    // ---- ما يسمح به الهاتف، لا ما اختير في التطبيق
    private fun granted(c: Context) = Build.VERSION.SDK_INT < 33 || c.checkSelfPermission(PERMIT) == PackageManager.PERMISSION_GRANTED
    /** أيصل هذا النوع إلى القارئ؟ قد تُغلق إشعارات التطبيق كلها من إعدادات الهاتف، أو نوع منها وحده. */
    fun allowed(c: Context, channel: String = DAILY) = channels(c).let { it.areNotificationsEnabled() && granted(c) && it.getNotificationChannel(channel)?.importance != NotificationManager.IMPORTANCE_NONE }
    /** يبادر التطبيق بسؤال الإذن مرة واحدة. ومن طلب التذكير بنفسه [wanted] يُسأل ثانية إن كان رفض مرة. بعدهما لا يُظهر النظام السؤال، فلا يبقى إلا الإعدادات. */
    fun mayAsk(c: Context, wanted: Boolean = false) = !granted(c) && (!prefs(c).getBoolean("asked", false) || wanted && c.activity()?.shouldShowRequestPermissionRationale(PERMIT) == true)
    fun asked(c: Context) = prefs(c).edit().putBoolean("asked", true).apply()
    fun settings(c: Context) = visit(c, Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, c.packageName))
    /** المنبّه الدقيق حرّ قبل أندرويد ١٢، ثم صار بإذن لا يُمنح وحده منذ أندرويد ١٤. بلا الإذن يختار النظام لحظة بعد الموعد، وقد تبعد. */
    fun exact(c: Context) = Build.VERSION.SDK_INT < 31 || alarms(c).canScheduleExactAlarms()
    fun punctual(c: Context) = visit(c, Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:" + c.packageName)))
    /** هواتف توقف التطبيقات النائمة لتوفّر البطارية، فلا يرنّ فيها منبّه ما لم يُسمح للتطبيق بالعمل في الخلفية. */
    private val strict = setOf("xiaomi", "redmi", "poco", "huawei", "honor", "oppo", "realme", "oneplus", "vivo", "infinix", "tecno", "itel")
    fun stopped(c: Context) = Build.MANUFACTURER.lowercase() in strict && !c.getSystemService(PowerManager::class.java).isIgnoringBatteryOptimizations(c.packageName)
    fun page(c: Context) = visit(c, Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:" + c.packageName)))
    private fun visit(c: Context, page: Intent) {
        try { c.startActivity(page) } catch (_: Exception) { runCatching { c.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:" + c.packageName))) } }
    }
    /**
     * بلا إذن المنبّه الدقيق يقول أندرويد إن المنبّه قد يتأخر ساعة. فللموعد حينها منبّهان: هذا يرنّ ولو كان الهاتف في سباته العميق،
     * وأخوه لا يتأخر فوق عشر دقائق في غير ذلك. ومن سبق منهما أسكت أخاه، ولا يُقال الشيء مرتين.
     */
    private fun ring(c: Context, type: Int, at: Long, action: String, code: Int) {
        try { if (exact(c)) { alarms(c).setExactAndAllowWhileIdle(type, at, pending(c, action, code)); return } } catch (_: SecurityException) { }
        alarms(c).setAndAllowWhileIdle(type, at, pending(c, action, code))
        alarms(c).setWindow(type, at, 600_000, pending(c, action, code + 10))
    }
    private fun hush(c: Context, action: String, code: Int) { for (k in listOf(code, code + 10)) alarms(c).cancel(pending(c, action, k)) }

    // ---- تذكير كل يوم
    fun remind(c: Context, at: Int) {
        prefs(c).edit().putInt("at", at).apply()
        arm(c)
    }
    fun arm(c: Context, from: ZonedDateTime = ZonedDateTime.now()) {
        val at = time(c)
        hush(c, "daily", 1)
        if (at < 0) return
        val due = nextBell(from, at).toInstant().toEpochMilli()
        prefs(c).edit().putLong("due", due).apply()
        ring(c, AlarmManager.RTC_WAKEUP, due, "daily", 1)
    }
    fun daily(c: Context) {
        // سبقه أخوه وضبط الغد
        if (System.currentTimeMillis() < prefs(c).getLong("due", 0) - 60_000) return
        // من بعد دقيقة: لو رنّ المنبّه قبل موعده بلحظة لم يُضبط على الموعد نفسه مرة ثانية
        arm(c, ZonedDateTime.now().plusMinutes(1))
        // من يقرأ الآن، في كتاب أو بالساعة، لا يُذكَّر بالقراءة. وجلسة أُطفئ الهاتف في وسطها يقف عدّها عند مدتها ولا تبدو منسيّة أبدًا، فلا تُسكت التذكير بعدها
        if (SystemClock.elapsedRealtime() - reading < 2500 || session(c)?.let { it.counting() && !it.forgotten() || it.breakMillis() > 0 } == true) return
        tell(c)
    }
    /** يُرفع عند منتصف الليل: «اليوم» الذي فيه يكون قد مضى. */
    private fun tell(c: Context, again: Boolean = false) {
        val now = ZonedDateTime.now()
        val w = c.getSharedPreferences("widget", 0)
        val (title, line) = reminder(now.toLocalDate(), w.getString("day", "").orEmpty(), w.getInt("min", 0), w.getInt("goal", 20), w.getString("run", "").orEmpty(), w.getString("book", "").orEmpty()) ?: return channels(c).cancel(1)
        val midnight = now.toLocalDate().plusDays(1).atStartOfDay(now.zone)
        channels(c).notify(1, note(c, DAILY).setContentTitle(title).setContentText(line).setContentIntent(open(c, "read")).setOnlyAlertOnce(again).setTimeoutAfter(Duration.between(now, midnight).toMillis()).build())
    }
    /** تذكير باقٍ في شريط الإشعارات يتبع ما قُرئ بعده: يُصحَّح بلا صوت، ويُرفع إن تم الوِرد. */
    fun renew(c: Context) { if (channels(c).activeNotifications.any { it.id == 1 }) tell(c, true) }

    // ---- الساعة: العدّ، ثم النهاية
    /** يُكتب صاحب الساعة العاملة: المنبّه يأتي والتطبيق مغلق، ولكل حساب ساعته. */
    private fun session(c: Context) = prefs(c).getString("clock", null)?.let { Focus(c, it) }
    /** المنبّهات تضيع بإطفاء الهاتف وبالإيقاف القسري، وموعدها يتغير بتغيّر الساعة والمكان: تُضبط كلها من جديد. ونهاية مرّت في الغياب تُقال الآن. */
    fun wake(c: Context) {
        arm(c)
        val f = session(c) ?: return
        val left = f.due()
        if (left == null) { if (f.counting()) focus(c, f) } else if (left > 0) focus(c, f) else end(c)
    }
    /** إشعار العدّ وموعد النهاية، للجلسة وللاستراحة. عمر الإشعار ينتهي مع المدة ويبلّغ التطبيق حينها، فلا تتأخر النهاية ولو لم يُسمح بالمنبّه الدقيق. */
    fun focus(c: Context, f: Focus) {
        val left = f.due()
        prefs(c).edit().putString("clock", f.owner).putBoolean("told", left != null && left <= 0).apply()
        hush(c, END, 2)
        val b = note(c, CLOCK).setContentTitle(if (f.running) "ساعة القراءة تعمل" else "استراحة").setOngoing(true).setAutoCancel(false).setUsesChronometer(true).setContentIntent(open(c, "focus"))
        if (!f.running) b.setContentText("أرِح عينيك قليلًا")
        if (left != null && left > 0) {
            b.setWhen(System.currentTimeMillis() + left).setChronometerCountDown(true).setTimeoutAfter(left).setDeleteIntent(pending(c, END, 2))
            ring(c, AlarmManager.ELAPSED_REALTIME_WAKEUP, SystemClock.elapsedRealtime() + left, END, 2)
        } else b.setWhen(System.currentTimeMillis() - f.elapsedMillis())
        channels(c).apply { cancel(3); notify(2, b.build()) }
    }
    fun quiet(c: Context) {
        prefs(c).edit().remove("clock").remove("told").apply()
        hush(c, END, 2)
        channels(c).apply { cancel(2); cancel(3) }
    }
    /** يبلّغها المنبّه أو انقضاء إشعار العدّ، أيهما سبق، وتُقال مرة واحدة. ومن أزاح إشعار العدّ بيده لا يُقال له إنه أتمّ. */
    fun end(c: Context) {
        val f = session(c) ?: return
        val left = f.due() ?: return
        if (prefs(c).getBoolean("told", false)) return
        if (left > 1500) return ring(c, AlarmManager.ELAPSED_REALTIME_WAKEUP, SystemClock.elapsedRealtime() + left, END, 2)
        prefs(c).edit().putBoolean("told", true).apply()
        hush(c, END, 2)
        val (title, line) = ending(f.running, f.done, f.rounds)
        // من كان أمام الساعة سمع جرسها: يبقى له السطر بلا صوت ثانٍ. والهاتف الصامت لا جرس له، فيهتزّ بالإشعار
        val rung = facing && c.getSystemService(AudioManager::class.java).ringerMode == AudioManager.RINGER_MODE_NORMAL
        channels(c).apply { cancel(2); notify(3, note(c, if (rung) CLOCK else END).setContentTitle(title).setContentText(line).setContentIntent(open(c, "focus")).build()) }
    }
}

class BellReceiver : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) {
        when (i.action) {
            "daily" -> Bell.daily(c)
            Bell.END -> Bell.end(c)
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED, Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED,
            AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED -> Bell.wake(c)
        }
    }
}

/** أقرب موعد بعد [now] للدقيقة [at] من اليوم بساعة المكان. ما أسقطه تقديم الساعة يأتي بعدها في يومه وحده، وما كرّره تأخيرها يأتي مرة. */
fun nextBell(now: ZonedDateTime, at: Int): ZonedDateTime {
    fun on(d: LocalDate) = d.atTime(at / 60, at % 60).atZone(now.zone)
    return on(now.toLocalDate()).takeIf { it.isAfter(now) } ?: on(now.toLocalDate().plusDays(1))
}

/**
 * ما يقوله التذكير في [today] من آخر ما حُفظ في [day]، ولا شيء لمن أتمّ وِرده. دقائق يوم مضى لا تُحسب لليوم،
 * والتتابع كما سيراه القارئ لو فتح التطبيق الآن: [run] قيمته يوم الحفظ وفي اليومين بعده، ثم يكون قد انقطع.
 */
fun reminder(today: LocalDate, day: String, min: Int, goal: Int, run: String, book: String): Pair<String, String>? {
    val gone = runCatching { (today.toEpochDay() - LocalDate.parse(day).toEpochDay()).toInt() }.getOrDefault(-1)
    val done = if (gone == 0) min else 0
    val streak = run.split(",").getOrNull(gone)?.toIntOrNull() ?: 0
    if (done >= goal) return null
    val left = minutesWord(goal - done)
    return (if (done > 0) "أكمل وِردك اليوم" else if (streak > 1) "تتابعك ${daysWord(streak)}، أكمله اليوم" else "حان وِردك") to
        (if (book.isNotBlank()) "بقي $left مع «$book»" else if (done > 0) "بقي من وِردك $left" else "$left تكفي لتبدأ كتابًا")
}

/** ما يُقال حين ينتهي العدّ: جلسة تمّت، أو جولة منها تتبعها استراحة، أو الاستراحة نفسها. */
fun ending(reading: Boolean, done: Int, rounds: Int) = when {
    !reading -> "حان وقت العودة للكتاب" to "اقلب الساعة لتبدأ الجولة التالية."
    done + 1 < rounds -> "أتممت الجولة ${ar(done + 1)} من ${ar(rounds)}" to "افتح الساعة لتبدأ استراحتك، أو أكمل القراءة."
    else -> "أتممت جلستك" to "افتح الساعة لتسجّل الوقت، أو أكمل القراءة."
}

// ================================================================ أداة الشاشة الرئيسية
class Widget : AppWidgetProvider() {
    override fun onUpdate(c: Context, m: AppWidgetManager, ids: IntArray) { draw(c, m, ids) }

    companion object {
        /** ما تقرؤه الأداة والتذكير والتطبيق مغلق. والتتابع لليوم ولليومين بعده كما سيُرى فيهما بلا قراءة: يوم السماح قد يُبقيه وقد لا يكفي. */
        fun keep(c: Context, s: Library) = c.getSharedPreferences("widget", 0).edit().putString("day", s.day.toString()).putInt("min", s.minutes).putInt("goal", s.goal).putString("run", s.streaks.joinToString(","))
            .apply { if (s.ready) putString("book", s.current?.title.orEmpty()) }.putInt("glass", s.chosenGlass.kind).putInt("sand",s.chosenGlass.sand).apply()
        fun refresh(c: Context, s: Library) {
            keep(c, s)
            Bell.renew(c)
            val m = AppWidgetManager.getInstance(c) ?: return
            val ids = m.getAppWidgetIds(ComponentName(c, Widget::class.java))
            if (ids.isNotEmpty()) draw(c, m, ids)
        }

        private fun draw(c: Context, m: AppWidgetManager, ids: IntArray) {
            Art.open(c)
            val w = c.getSharedPreferences("widget", 0)
            val min = if (w.getString("day", "") == LocalDate.now().toString()) w.getInt("min", 0) else 0
            val goal = w.getInt("goal", 20)
            val v = RemoteViews(c.packageName, R.layout.widget)
            v.setImageViewBitmap(R.id.glass, glassBitmap(glasses[w.getInt("glass", 0).coerceIn(0, glasses.lastIndex)].copy(sand=w.getInt("sand",0).coerceIn(0,sands.lastIndex)), (min.toFloat() / goal).coerceIn(0f, 1f), 186, 300))
            v.setTextViewText(R.id.count, "${ar(min)} من ${minutesWord(goal)}")
            v.setTextViewText(R.id.book, w.getString("book", "").orEmpty().ifBlank { "اختر كتابك الأول" })
            val go = PendingIntent.getActivity(c, 9, Intent(c, MainActivity::class.java).putExtra("open", "read").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            v.setOnClickPendingIntent(R.id.root, go)
            m.updateAppWidget(ids, v)
        }
    }
}

fun glassBitmap(g: Glass, part: Float, w: Int, h: Int, glow: Float = -1f): Bitmap {
    val image = androidx.compose.ui.graphics.ImageBitmap(w, h)
    CanvasDrawScope().draw(Density(1f), LayoutDirection.Rtl, androidx.compose.ui.graphics.Canvas(image), androidx.compose.ui.geometry.Size(w.toFloat(), h.toFloat())) { hourglass(g, part, 0f, false, glow = glow, still = true) }
    return image.asAndroidBitmap()
}

// ================================================================ بطاقات المشاركة
private fun paper(text: String, font: Typeface, size: Float, colour: Int, width: Int, spacing: Float = 1.25f, lines: Int = 40): StaticLayout {
    val p = TextPaint(Paint.ANTI_ALIAS_FLAG).apply { typeface = font; textSize = size; color = colour }
    return StaticLayout.Builder.obtain(text, 0, text.length, p, width).setAlignment(Layout.Alignment.ALIGN_CENTER).setTextDirection(TextDirectionHeuristics.RTL)
        .setLineSpacing(0f, spacing).setMaxLines(lines).setEllipsize(TextUtils.TruncateAt.END).setIncludePad(true).build()
}

private fun Canvas.put(l: StaticLayout, x: Float, y: Float): Float { save(); translate(x, y); l.draw(this); restore(); return y + l.height }

private fun send(c: Context, b: Bitmap) {
    val dir = File(c.cacheDir, "cards").apply { mkdirs(); listFiles()?.forEach { it.delete() } }
    val f = File(dir, "waqti-${System.currentTimeMillis()}.png")
    f.outputStream().use { b.compress(Bitmap.CompressFormat.PNG, 100, it) }
    val uri = FileProvider.getUriForFile(c, c.packageName + ".cards", f)
    c.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("image/png").putExtra(Intent.EXTRA_STREAM, uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION).apply { clipData = ClipData.newRawUri("", uri) }, null))
}

private fun ground(w: Int, h: Int, draw: Canvas.() -> Unit): Bitmap {
    val b = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
    val c = Canvas(b)
    c.drawRect(0f, 0f, w.toFloat(), h.toFloat(), Paint().apply { shader = LinearGradient(0f, 0f, 0f, h.toFloat(), intArrayOf(0xff04343B.toInt(), 0xff0A4E56.toInt(), 0xff0F666F.toInt()), null, Shader.TileMode.CLAMP) })
    val r = java.util.Random(7)
    val dot = Paint(Paint.ANTI_ALIAS_FLAG)
    repeat(90) { dot.color = P.honey.copy(alpha = .08f + r.nextFloat() * .28f).toArgb(); c.drawCircle(r.nextFloat() * w, r.nextFloat() * h, 1.5f + r.nextFloat() * 3.5f, dot) }
    c.draw()
    return b
}

private fun Canvas.word(c: Context, w: Int, h: Int) {
    val d = c.getDrawable(R.drawable.wordmark) ?: return
    val ww = 170; val hh = ww * d.intrinsicHeight / d.intrinsicWidth
    d.setBounds((w - ww) / 2, h - hh - 56, (w + ww) / 2, h - 56); d.alpha = 225; d.draw(this)
}

/** شهادة إتمام المجلس: إطار مذهّب مزدوج، واسم القارئ وكتابه ونقاطه. */
fun diploma(c: Context, name: String, title: String, author: String, points: Int, days: Int): Bitmap {
    val bold = ResourcesCompat.getFont(c, R.font.kingdom)!!
    val plain = ResourcesCompat.getFont(c, R.font.plex)!!
    val w = 1080; val h = 1350; val white = android.graphics.Color.WHITE; val gold = P.honey.toArgb()
    return ground(w, h) {
        val pen = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE; color = P.gold.toArgb() }
        pen.strokeWidth = 6f; drawRoundRect(40f, 40f, w - 40f, h - 40f, 46f, 46f, pen); pen.strokeWidth = 2f; drawRoundRect(58f, 58f, w - 58f, h - 58f, 34f, 34f, pen)
        drawBitmap(glassBitmap(glasses[0], 1f, 236, 380), (w - 236) / 2f, 96f, null)
        var y = put(paper("شهادة إتمام", bold, 74f, gold, w - 200, 1.2f, 1), 100f, 490f)
        y = put(paper("تُمنح هذه الشهادة إلى", plain, 34f, 0xDDFFFFFF.toInt(), w - 200), 100f, y + 8)
        y = put(paper(name, bold, 68f, white, w - 200, 1.25f, 2), 100f, y + 22)
        y = put(paper("لإتمام قراءة كتاب", plain, 34f, 0xDDFFFFFF.toInt(), w - 200), 100f, y + 6)
        y = put(paper("«$title»", bold, 56f, gold, w - 200, 1.3f, 3), 100f, y + 8)
        y = put(paper(author, plain, 34f, 0xDDFFFFFF.toInt(), w - 200, 1.2f, 1), 100f, y + 4)
        put(paper("مع مجلس القراءة، في ${daysWord(days)}، و${pointsWord(points)}", plain, 36f, white, w - 200), 100f, y + 24)
        translate(0f, -38f); word(c, w, h)
    }
}
fun shareDiploma(c: Context, name: String, title: String, author: String, points: Int, days: Int) = send(c, diploma(c, name, title, author, points, days))

fun sendCard(c: Context, b: Bitmap) = send(c, b)

fun shareHarvest(c: Context, g: Glass, minutes: Int, pages: Int, streak: Int, book: String) {
    val bold = ResourcesCompat.getFont(c, R.font.kingdom)!!
    val plain = ResourcesCompat.getFont(c, R.font.plex)!!
    val w = 1080
    val h = 1350
    send(c, ground(w, h) {
        drawBitmap(glassBitmap(g, .7f, 422, 680), (w - 422) / 2f, 70f, null)
        var y = put(paper(hours(minutes), bold, 104f, android.graphics.Color.WHITE, w - 120, 1.1f, 1), 60f, 760f)
        y = put(paper(if (book.isBlank()) "من القراءة" else "مع «$book»", plain, 44f, P.honey.toArgb(), w - 160, 1.2f, 2), 80f, y)
        val facts = listOfNotNull(if (pages > 0) pagesWord(pages) else null, if (streak > 1) "تتابع ${daysWord(streak)}" else null).joinToString("، ")
        if (facts.isNotBlank()) put(paper(facts, plain, 40f, 0xE6FFFFFF.toInt(), w - 120), 60f, y + 24)
        word(c, w, h)
    })
}
