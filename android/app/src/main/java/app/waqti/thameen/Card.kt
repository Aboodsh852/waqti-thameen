package app.waqti.thameen

import android.content.Context
import android.graphics.*
import android.text.*
import android.text.style.MetricAffectingSpan
import androidx.compose.animation.Crossfade
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.core.content.res.ResourcesCompat
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

// ================================================================ بطاقات المقتطفات
/** خمسمئة منظر مرسوم في ملف واحد يقرؤه أندرويد وآيفون: سطر لكل منظر، لونا سمائه وحبره، ثم أشكاله. مصدره tools/cards. */
class Scene(row: String) {
    private val parts = row.split('\t')
    private val head = parts[0].split(' ')
    val sky = colour(head[0]); val low = colour(head[1]); val ink = colour(head[2]); val dark = head[3] == "1"
    val shapes get() = parts.size - 1

    /** يرسم الشريط: عرضه ١٠٨٠ وطوله ٢٦٠، وأعلاه عند الصفر. */
    fun draw(c: Canvas) {
        val pen = Paint(Paint.ANTI_ALIAS_FLAG)
        for (i in 1 until parts.size) {
            val s = parts[i]
            when (s[0]) {
                'f' -> { val (_, k, a, d) = s.split(' ', limit = 4); pen.style = Paint.Style.FILL; tint(pen, k, a); c.drawPath(trace(d), pen) }
                'l' -> { val (_, k, a, w, d) = s.split(' ', limit = 5); pen.style = Paint.Style.STROKE; pen.strokeCap = Paint.Cap.ROUND; pen.strokeJoin = Paint.Join.ROUND; tint(pen, k, a); pen.strokeWidth = w.toFloat(); c.drawPath(trace(d), pen) }
                else -> { val v = s.split(' '); pen.style = Paint.Style.FILL; tint(pen, v[1], v[2]); c.drawCircle(v[3].toFloat(), v[4].toFloat(), v[5].toFloat(), pen) }
            }
        }
    }

    companion object {
        private fun colour(hex: String) = (0xFF000000 or hex.toLong(16)).toInt()
        private fun tint(p: Paint, hex: String, a: String) { p.color = colour(hex); p.alpha = (a.toFloat() * 255).toInt() }

        /** مسار من الأوامر M وL وC وQ وZ وحدها. */
        fun trace(d: String): Path {
            val p = Path(); var at = 0; var order = 'M'; val v = FloatArray(6); var n = 0
            fun need() = when (order) { 'C' -> 6; 'Q' -> 4; else -> 2 }
            while (at < d.length) {
                val ch = d[at]
                when {
                    ch == 'Z' -> { p.close(); at++; n = 0 }
                    ch.isLetter() -> { order = ch; n = 0; at++ }
                    ch == ' ' -> at++
                    else -> {
                        val from = at; at++
                        while (at < d.length && (d[at].isDigit() || d[at] == '.')) at++
                        v[n++] = d.substring(from, at).toFloat()
                        if (n == need()) { when (order) { 'M' -> p.moveTo(v[0], v[1]); 'L' -> p.lineTo(v[0], v[1]); 'Q' -> p.quadTo(v[0], v[1], v[2], v[3]); else -> p.cubicTo(v[0], v[1], v[2], v[3], v[4], v[5]) }; n = 0 }
                    }
                }
            }
            return p
        }
    }
}

object Cards {
    const val COUNT = 500
    /** ١٨١ لا يقسم مع ٥٠٠ على شيء، فتمر المناظر كلها قبل أن يعود واحد منها، ولا يتجاور نوعان متشابهان. */
    private const val STEP = 181
    private var rows: List<String> = emptyList()

    /** ما يطلب القارئ بطاقته الآن، والواجهة تعرضه. */
    class Ask(val text: String, val title: String, val line: String)
    var asked by mutableStateOf<Ask?>(null)

    @Synchronized fun scene(c: Context, n: Int): Scene {
        if (rows.isEmpty()) rows = c.assets.open("scenes.txt").bufferedReader().use { it.readLines() }.filter { it.isNotBlank() }
        return Scene(rows[Math.floorMod(n, rows.size)])
    }

    fun deal(c: Context): Int {
        val p = c.getSharedPreferences("cards", 0)
        val start = p.getInt("start", -1).takeIf { it >= 0 } ?: (0 until COUNT).random()
        val k = p.getInt("k", 0)
        p.edit().putInt("start", start).putInt("k", (k + 1) % COUNT).apply()
        return (start + STEP * k) % COUNT
    }
}

private class Face(private val face: Typeface) : MetricAffectingSpan() {
    override fun updateMeasureState(p: TextPaint) { p.typeface = face }
    override fun updateDrawState(p: TextPaint) { p.typeface = face }
}
private val prayerSigns = Regex("[\\uFD40-\\uFD4F\\uFDCF\\uFDFB\\uFDFD-\\uFDFF]+")

/** البطاقة: مربع ١٠٨٠، والكلام في وسطه تمامًا، ولا يطول إلا مع نص طويل جدًا. الجمعية ورابطها في الزاوية اليمنى، والمبادرة في اليسرى. */
fun quoteCard(c: Context, text: String, title: String, line: String, n: Int = Cards.deal(c)): Bitmap {
    val scene = Cards.scene(c, n)
    val w = 1080; val strip = 260; val room = 364f
    val taha = ResourcesCompat.getFont(c, R.font.taha)!!; val bold = ResourcesCompat.getFont(c, R.font.kingdom)!!; val plain = ResourcesCompat.getFont(c, R.font.plex)!!; val naskh = ResourcesCompat.getFont(c, R.font.naskh)!!
    val said = (if (text.length > 700) text.take(700).substringBeforeLast(' ') + "…" else text).trim()
    val words = SpannableString(said).apply { prayerSigns.findAll(said).forEach { setSpan(Face(naskh), it.range.first, it.range.last + 1, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE) } }
    fun set(size: Float, width: Int) = StaticLayout.Builder.obtain(words, 0, words.length, TextPaint(Paint.ANTI_ALIAS_FLAG).apply { typeface = taha; textSize = size; color = scene.ink }, width)
        .setAlignment(Layout.Alignment.ALIGN_CENTER).setTextDirection(TextDirectionHeuristics.RTL).setIncludePad(false).setLineSpacing(size * 1.6f, 0f).build()

    var size = 80f; var body = set(size, w - 180)
    while (body.lineCount * size * 1.6f > room && size > 42f) { size -= 2f; body = set(size, w - 180) }
    // أضيق عرض يبقي عدد الأسطر كما هو، فتتقارب أطوالها
    var low = (w - 180) / 2; var high = w - 180
    while (high - low > 8) { val m = (low + high) / 2; if (set(size, m).lineCount > body.lineCount) low = m else high = m }
    body = set(size, high)

    val tall = body.lineCount * size * 1.6f
    val h = w + (tall - room).coerceAtLeast(0f).toInt()
    val ground = h - strip
    val b = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
    val k = Canvas(b)
    k.drawRect(0f, 0f, w.toFloat(), h.toFloat(), Paint().apply { shader = LinearGradient(0f, h * .45f, 0f, h.toFloat(), scene.sky, scene.low, Shader.TileMode.CLAMP) })
    k.save(); k.translate(0f, ground.toFloat()); scene.draw(k); k.restore()

    fun mark(id: Int, x: Float, y: Float, ww: Float, hh: Float, tint: Int?) {
        val d = c.getDrawable(id)?.mutate() ?: return
        d.setBounds(0, 0, ww.toInt(), hh.toInt()); if (tint != null) d.setTint(tint)
        k.save(); k.translate(x, y); d.draw(k); k.restore()
    }
    val pale = 0xFFF7F1DF.toInt().takeIf { scene.dark }
    mark(R.drawable.irtiqa, w - 70f - 162f, 60f, 162f, 88f, pale)
    k.drawText("alerteqaa.org", w - 70f - 81f, 190f, TextPaint(Paint.ANTI_ALIAS_FLAG).apply { typeface = plain; textSize = 23f; color = pale ?: 0xFF4A3E97.toInt(); textAlign = Paint.Align.CENTER })
    mark(R.drawable.ic_mark, 73f, 58f, 98f, 86f, pale)
    mark(R.drawable.wordmark, 70f, 147f, 104f, 58f, pale ?: 0xFF17808C.toInt())

    val foot = if (title.isBlank() && line.isBlank()) 0f else 128f
    val first = h / 2f - (tall + foot) / 2 + size * 1.06f
    k.save(); k.translate((w - high) / 2f, first - body.getLineBaseline(0)); body.draw(k); k.restore()
    val end = first + (body.lineCount - 1) * size * 1.6f + size * .5f
    fun under(t: String, face: Typeface, s: Float, y: Float, a: Int) {
        if (t.isBlank()) return
        val p = TextPaint(Paint.ANTI_ALIAS_FLAG).apply { typeface = face; textSize = s; color = scene.ink; alpha = a; textAlign = Paint.Align.CENTER }
        val one = TextUtils.ellipsize(t.replace('\n', ' '), p, w - 180f, TextUtils.TruncateAt.END).toString()
        k.drawText(one, w / 2f, y, p)
    }
    if (foot > 0) k.drawRoundRect(w / 2f - 32, end + 16, w / 2f + 32, end + 19, 1.5f, 1.5f, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0xFFC9A45C.toInt() })
    under(title, bold, 37f, end + 70, 255)
    under(line, plain, 27f, end + 112, 194)
    return b
}

/** يفتح البطاقة أمام القارئ: يراها، ويبدّل منظرها، ثم يشاركها. */
fun shareCard(text: String, title: String, line: String) { Cards.asked = Cards.Ask(text, title, line) }

@Composable
fun CardSheet(a: Cards.Ask) {
    val ctx = LocalContext.current
    var n by remember(a) { mutableIntStateOf(Cards.deal(ctx)) }
    var made by remember(a) { mutableStateOf<Bitmap?>(null) }
    LaunchedEffect(a, n) { made = withContext(Dispatchers.Default) { quoteCard(ctx, a.text, a.title, a.line, n) } }
    Sheet("بطاقة", { Cards.asked = null }) {
        val shape = RoundedCornerShape(22.dp)
        Box(fill.aspectRatio(made?.let { it.width / it.height.toFloat() } ?: 1f).clip(shape).background(P.soft)) {
            Crossfade(made, label = "card") { b -> if (b != null) Image(b.asImageBitmap(), "بطاقة المقتطف: ${a.text}", Modifier.fillMaxSize(), contentScale = ContentScale.Fit) }
        }
        Row(fill, Arrangement.spacedBy(10.dp)) {
            Big("منظر آخر", I.Refresh, Modifier.weight(1f), 1) { n = Cards.deal(ctx) }
            Big("شارك", I.Share, Modifier.weight(1f), enabled = made != null) { made?.let { sendCard(ctx, it) } }
        }
    }
}
