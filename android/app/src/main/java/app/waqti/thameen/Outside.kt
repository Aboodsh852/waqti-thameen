package app.waqti.thameen

import android.app.*
import android.appwidget.*
import android.content.*
import android.graphics.*
import android.graphics.drawable.Icon
import android.os.SystemClock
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
    private fun prefs(c: Context) = c.getSharedPreferences("bell", 0)
    fun time(c: Context) = prefs(c).getInt("at", -1)
    private fun pending(c: Context, action: String, code: Int) =
        PendingIntent.getBroadcast(c, code, Intent(c, BellReceiver::class.java).setAction(action), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    private fun alarms(c: Context) = c.getSystemService(AlarmManager::class.java)

    private fun channels(c: Context) = c.getSystemService(NotificationManager::class.java).also {
        it.createNotificationChannel(NotificationChannel(DAILY, "تذكير الوِرد", NotificationManager.IMPORTANCE_DEFAULT))
        it.createNotificationChannel(NotificationChannel(CLOCK, "ساعة القراءة", NotificationManager.IMPORTANCE_LOW))
        it.createNotificationChannel(NotificationChannel("end", "انتهاء الجلسة", NotificationManager.IMPORTANCE_HIGH))
    }
    private fun open(c: Context, to: String) = PendingIntent.getActivity(c, to.hashCode(), Intent(c, MainActivity::class.java).putExtra("open", to).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    private fun note(c: Context, channel: String) = Notification.Builder(c, channel).setSmallIcon(R.drawable.ic_glass).setColor(0xff207E86.toInt()).setAutoCancel(true)

    fun remind(c: Context, at: Int) {
        prefs(c).edit().putInt("at", at).apply()
        arm(c)
    }
    fun arm(c: Context) {
        val at = time(c)
        val p = pending(c, "daily", 1)
        alarms(c).cancel(p)
        if (at < 0) return
        val now = ZonedDateTime.now()
        var next = now.toLocalDate().atTime(at / 60, at % 60).atZone(now.zone)
        if (!next.isAfter(now)) next = next.plusDays(1)
        alarms(c).setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.toInstant().toEpochMilli(), p)
    }
    fun daily(c: Context) {
        arm(c)
        val w = c.getSharedPreferences("widget", 0)
        val today = LocalDate.now().toString() == w.getString("day", "")
        val done = if (today) w.getInt("min", 0) else 0
        val goal = w.getInt("goal", 20)
        if (done >= goal) return
        val book = w.getString("book", "").orEmpty()
        val streak = w.getInt("streak", 0)
        channels(c).notify(1, note(c, DAILY).setContentTitle(if (streak > 1) "تتابعك ${daysWord(streak)}، أكمله اليوم" else "حان وِردك")
            .setContentText(if (book.isNotBlank()) "بقي ${minutesWord(goal - done)} مع «$book»" else "${minutesWord(goal - done)} تكفي لتبدأ كتابًا").setContentIntent(open(c, "read")).build())
    }

    fun focus(c: Context, f: Focus) {
        val started = System.currentTimeMillis() - f.elapsed() * 1000L
        val b = note(c, CLOCK).setContentTitle("ساعة القراءة تعمل").setOngoing(true).setAutoCancel(false).setUsesChronometer(true).setContentIntent(open(c, "focus"))
        if (f.target > 0) b.setWhen(started + f.target * 60000L).setChronometerCountDown(true) else b.setWhen(started)
        channels(c).notify(2, b.build())
        val p = pending(c, "end", 2)
        alarms(c).cancel(p)
        val left = f.target * 60 - f.elapsed()
        if (f.target > 0 && left > 0) alarms(c).setAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, SystemClock.elapsedRealtime() + left * 1000L, p)
    }
    fun quiet(c: Context) {
        alarms(c).cancel(pending(c, "end", 2))
        channels(c).apply { cancel(2); cancel(3) }
    }
    fun end(c: Context) {
        channels(c).apply { cancel(2); notify(3, note(c, "end").setContentTitle("أتممت جلستك").setContentText("افتح الساعة لتسجّل الوقت، أو أكمل القراءة.").setContentIntent(open(c, "focus")).build()) }
    }
}

class BellReceiver : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) {
        when (i.action) {
            "daily" -> Bell.daily(c)
            "end" -> Bell.end(c)
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED -> Bell.arm(c)
        }
    }
}

// ================================================================ أداة الشاشة الرئيسية
class Widget : AppWidgetProvider() {
    override fun onUpdate(c: Context, m: AppWidgetManager, ids: IntArray) { draw(c, m, ids) }

    companion object {
        fun refresh(c: Context, s: Library) {
            c.getSharedPreferences("widget", 0).edit().putString("day", s.day.toString()).putInt("min", s.minutes).putInt("goal", s.goal).putInt("streak", s.streak)
                .putString("book", s.current?.title.orEmpty()).putInt("glass", s.chosenGlass.kind).putInt("sand",s.chosenGlass.sand).apply()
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

/** بطاقة اقتباس: النص بخط النسخ، ومصدره كاملًا تحته. يطول القياس مع النص. */
fun quoteCard(c: Context, text: String, title: String, line: String): Bitmap {
    val naskh = ResourcesCompat.getFont(c, R.font.taha)!!
    val bold = ResourcesCompat.getFont(c, R.font.kingdom)!!
    val plain = ResourcesCompat.getFont(c, R.font.plex)!!
    val t = if (text.length > 700) text.take(700).substringBeforeLast(' ') + "…" else text
    val size = when { t.length < 60 -> 82f; t.length < 140 -> 66f; t.length < 300 -> 54f; else -> 44f }
    val w = 1080
    val body = paper(t, naskh, size, android.graphics.Color.WHITE, w - 200, 1.3f)
    val name = paper(title, bold, 42f, P.honey.toArgb(), w - 200, 1.2f, 2)
    val under = paper(line, plain, 32f, 0xCCFFFFFF.toInt(), w - 200, 1.2f, 2)
    val h = maxOf(1350, body.height + name.height + under.height + 560)
    return ground(w, h) {
        val g = glassBitmap(glasses[0], .55f, 136, 220)
        drawBitmap(g, (w - 136) / 2f, 76f, null)
        var y = 330f + (h - 560 - body.height - name.height - under.height).coerceAtLeast(0) / 2f
        y = put(body, 100f, y) + 44
        drawRoundRect(w / 2f - 46, y, w / 2f + 46, y + 5, 3f, 3f, Paint().apply { color = P.gold.toArgb() })
        y = put(name, 100f, y + 34)
        put(under, 100f, y + 4)
        word(c, w, h)
    }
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

fun shareCard(c: Context, text: String, title: String, line: String) = send(c, quoteCard(c, text, title, line))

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
