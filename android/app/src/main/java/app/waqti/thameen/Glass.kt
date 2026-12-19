package app.waqti.thameen

import android.content.Context
import android.content.res.AssetManager
import android.graphics.BitmapFactory
import android.util.LruCache
import androidx.compose.animation.core.*
import androidx.compose.foundation.Canvas
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.*
import androidx.compose.ui.unit.*
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import kotlin.math.*

/** ساعات الخزانة: مجسّم واحد بأربعة معادن، تُفتح بما جمعته من حبّات الوقت. */
class Glass(val name: String, val need: Int, val kind: Int)

val glasses = listOf(Glass("ساعة الفيروز", 0, 0), Glass("ساعة العاج", 300, 1), Glass("ساعة الفضة", 1500, 2), Glass("ساعة الذهب", 5000, 3))

fun unlocked(grains: Int) = glasses.indexOfLast { grains >= it.need }.coerceAtLeast(0)

@Composable
fun myGlass(): Glass {
    val s = lib
    val top = unlocked(s.grains)
    return glasses[s.int("glass", 0).coerceIn(0, top)]
}

/**
 * صور الساعة، وقد صُوّرت بتتبّع الضوء (tools/glass). تُفتح الصورة بالقياس الذي تُعرض به لا أكبر،
 * وما يأتي لاحقًا يُفتح في الخلفية قبل أن يُحتاج إليه.
 */
object Art {
    private const val TALL = 1240
    @Volatile private var files: AssetManager? = null
    private val pool by lazy { Executors.newFixedThreadPool(2) { Thread(it, "glass").apply { isDaemon = true } } }
    private val early by lazy { Executors.newSingleThreadExecutor { Thread(it, "glass early").apply { isDaemon = true; priority = Thread.MIN_PRIORITY + 1 } } }
    private val kept = object : LruCache<String, ImageBitmap>(52 * 1024) { override fun sizeOf(key: String, value: ImageBitmap) = (value.width * value.height / 256).coerceAtLeast(1) }
    private val asked = ConcurrentHashMap.newKeySet<String>()
    private val news = mutableIntStateOf(0)

    fun open(c: Context) { if (files == null) files = c.applicationContext.assets }
    fun shrink(high: Float): Int { var s = 1; while (s < 8 && TALL / (s * 2) >= high * .86f) s *= 2; return s }
    private fun read(name: String, s: Int): ImageBitmap {
        val o = BitmapFactory.Options().apply { inSampleSize = s; inScaled = false }
        return files!!.open("glass/$name.webp").use { BitmapFactory.decodeStream(it, null, o)!! }.asImageBitmap().also { it.prepareToDraw(); kept.put("$name/$s", it) }
    }
    /** الصورة الآن، ولو فُتحت في مكانها. */
    fun now(name: String, s: Int): ImageBitmap = kept.get("$name/$s") ?: read(name, s)
    /** الصورة إن حضرت. وإلا طُلبت، ويُعاد الرسم حين تصل. */
    fun soon(name: String, s: Int): ImageBitmap? {
        news.intValue
        val key = "$name/$s"
        kept.get(key)?.let { return it }
        if (asked.add(key)) pool.execute { runCatching { if (kept.get(key) == null) read(name, s) }; asked.remove(key); news.intValue++ }
        return null
    }
    /** أقرب صورة حاضرة إلى [k]، على ألا تبعد عنه أكثر من [far]: لحظة قريبة تُغتفر، ولحظة أخرى كذب. */
    fun near(name: (Int) -> String, k: Int, last: Int, s: Int, far: Int): ImageBitmap? {
        for (d in 1..far) for (i in intArrayOf(k - d, k + d)) if (i in 0..last) kept.get(name(i) + "/$s")?.let { return it }
        return null
    }
    /** تُجهَّز قبل أول رسمة حتى لا يتعثر الفتح. */
    fun warm(g: Glass, high: Float) { early.execute { runCatching { val s = shrink(high); now("m${g.kind}_back", s); now("m${g.kind}_front", s); now(Sand.name(Sand.LAST), s); now(Sand.name(0), s); for (k in 1..9 step 2) now(Turn.name(g, k), s); if (s < 4) { now("fall", s); now("land", s) } } } }
}

/** نقوش حبيبية تُولَّد مرة واحدة: للقماش والورق. */
object Grain {
    private fun make(side: Int, seed: Int, dot: (java.util.Random) -> Int) = IntArray(side * side).let { px -> val r = java.util.Random(seed.toLong()); for (i in px.indices) px[i] = dot(r); brush(px, side) }
    private fun brush(px: IntArray, side: Int) = ShaderBrush(ImageShader(android.graphics.Bitmap.createBitmap(px, side, side, android.graphics.Bitmap.Config.ARGB_8888).asImageBitmap(), TileMode.Repeated, TileMode.Repeated))
    private fun shade(a: Int, white: Boolean) = (a shl 24) or if (white) 0xFFFFFF else 0
    /** نسيج قماش التجليد. */
    val weave by lazy { brush(IntArray(16) { i -> val x = i % 4; val y = i / 4; shade(if ((x + y) % 2 == 0) 15 else 9, (x + y * 2) % 4 < 2) }, 4) }
    /** ألياف الورق: خيوط قصيرة منحنية لا تكاد تُرى. */
    val fibre by lazy {
        val n = 360; val b = android.graphics.Bitmap.createBitmap(n, n, android.graphics.Bitmap.Config.ARGB_8888); val v = android.graphics.Canvas(b); val r = java.util.Random(21)
        val pen = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply { style = android.graphics.Paint.Style.STROKE }
        repeat(150) {
            val x = r.nextFloat() * n; val y = r.nextFloat() * n; val a = r.nextFloat() * 6.28f; val l = 8 + r.nextFloat() * 26; val q = (r.nextFloat() - .5f) * 14
            pen.strokeWidth = .6f + r.nextFloat() * .8f; pen.color = if (r.nextInt(3) == 0) (16 shl 24) or 0x5A3A10 else if (r.nextInt(2) == 0) (34 shl 24) or 0xFFFFFF else (9 shl 24)
            v.drawPath(android.graphics.Path().apply { moveTo(x, y); quadTo(x + cos(a) * l / 2 - sin(a) * q, y + sin(a) * l / 2 + cos(a) * q, x + cos(a) * l, y + sin(a) * l) }, pen)
        }
        ShaderBrush(ImageShader(b.asImageBitmap(), TileMode.Repeated, TileMode.Repeated))
    }
    val paper by lazy { make(151, 9) { r -> val v = r.nextInt(100); if (v < 16) shade(3 + r.nextInt(8), false) else if (v < 26) shade(8 + r.nextInt(18), true) else 0 } }
}

/** عين المصوّر: كيف تقع نقطة على محور الساعة في الصورة. الأعداد نفسها في tools/glass/shape.py. */
private object Eye {
    const val ASP = .62f
    const val VIEW = 3.12f
    const val ROOM = 3.36f          // مجال صور القلب، أوسع ليتّسع للدوران
    private const val D = 13f
    private const val AIM = -.070f
    private val ce = cos(11 * PI / 180).toFloat()
    private val se = sin(11 * PI / 180).toFloat()
    /** الموضع من أعلى الصورة، نسبةً إلى ارتفاعها. */
    fun y(z: Float) = .5f - ce * (z - AIM) * D / ((D - se * (z - AIM)) * VIEW)
    /** طول وحدة المجسّم هناك، نسبةً إلى ارتفاع الصورة. */
    fun unit(z: Float) = D / ((D - se * (z - AIM)) * VIEW)
}

/** لحظات الرمل المصوَّرة: ٤٩ لحظة من الامتلاء إلى الفراغ، وموضع السفح والفوهة في كل لحظة. */
private object Sand {
    const val LAST = 48
    fun name(k: Int) = "b%02d".format(java.util.Locale.ROOT, k)
    private val peak = floatArrayOf(-.985f, -.933f, -.915f, -.900f, -.887f, -.874f, -.861f, -.847f, -.834f, -.820f, -.806f, -.793f, -.779f, -.765f, -.749f, -.734f, -.718f, -.701f, -.685f, -.668f, -.652f, -.635f, -.619f, -.603f, -.587f, -.572f, -.557f, -.542f, -.529f, -.515f, -.503f, -.491f, -.480f, -.469f, -.460f, -.451f, -.443f, -.437f, -.430f, -.425f, -.421f, -.417f, -.414f, -.411f, -.409f, -.407f, -.406f, -.405f, -.404f)
    private val pit = floatArrayOf(.755f, .682f, .663f, .647f, .633f, .620f, .606f, .592f, .579f, .565f, .551f, .537f, .523f, .510f, .496f, .483f, .470f, .457f, .445f, .432f, .419f, .406f, .393f, .379f, .366f, .352f, .338f, .325f, .311f, .298f, .284f, .271f, .259f, .247f, .235f, .223f, .213f, .202f, .192f, .183f, .174f, .166f, .158f, .151f, .144f, .136f, .126f, .110f, .060f)
    private val wide = floatArrayOf(.000f, .087f, .118f, .143f, .166f, .188f, .210f, .233f, .255f, .278f, .301f, .323f, .346f, .368f, .390f, .411f, .432f, .453f, .474f, .494f, .496f, .496f, .496f, .495f, .494f, .492f, .490f, .486f, .482f, .477f, .471f, .464f, .456f, .447f, .437f, .425f, .412f, .398f, .383f, .367f, .349f, .329f, .307f, .283f, .253f, .214f, .166f, .107f, .023f)
    private fun at(a: FloatArray, u: Float): Float { val i = u.toInt().coerceIn(0, LAST - 1); return a[i] + (a[i + 1] - a[i]) * (u - i) }
    fun peak(u: Float) = at(peak, u)
    fun pit(u: Float) = at(pit, u)
    fun wide(u: Float) = at(wide, u)
    /** أي لحظة تقابل ما نزل من الرمل: اللحظات متقاربة في البداية والنهاية حيث يتغيّر الرمل أسرع. */
    // Invert the renderer's easing once, then interpolate adjacent samples per frame.
    private val moments by lazy {
        val w = 2 * PI.toFloat()
        FloatArray(1025) { i ->
            var lo = 0f; var hi = 1f
            repeat(22) {
                val u = (lo + hi) / 2
                if (u - sin(w * u) / w * .86f < i / 1024f) lo = u else hi = u
            }
            if (i == 0) 0f else if (i == 1024) LAST.toFloat() else (lo + hi) * .5f * LAST
        }
    }
    fun moment(f: Float): Float {
        val pos = f.coerceIn(0f,1f) * 1024
        val i = pos.toInt().coerceAtMost(1023)
        return moments[i] + (moments[i+1] - moments[i]) * (pos-i)
    }
}

/** صور القلب: كل ست درجات صورة، والرمل ينزلق داخلها. */
private object Turn {
    const val LAST = 30
    fun name(g: Glass, k: Int) = "t${g.kind}_%02d".format(java.util.Locale.ROOT, k)
}

/** أول الخيط وآخره: حين يبدأ الرمل ينزل رأسه، وحين يقف يلحق ذيله. [head] و[tail] من ٠ إلى ١ زمنَ سقوط. */
class Fall(val head: () -> Float, val tail: () -> Float)

@Composable
fun rememberFall(on: Boolean): Fall {
    val head = remember { Animatable(if (on) 1f else 0f) }
    val tail = remember { Animatable(if (on) 0f else 1f) }
    LaunchedEffect(on) {
        if (on) { if (head.value >= 1f && tail.value <= 0f) return@LaunchedEffect; tail.snapTo(0f); head.snapTo(0f); head.animateTo(1f, tween(620, easing = LinearEasing)) }
        else if (head.value > 0f) { tail.animateTo(1f, tween(620, easing = LinearEasing)); head.snapTo(0f) }
    }
    return remember { Fall({ head.value }, { tail.value }) }
}

private fun DrawScope.image(b: ImageBitmap, x: Float, y: Float, w: Float, h: Float, alpha: Float = 1f, blend: BlendMode = BlendMode.SrcOver) =
    withTransform({ translate(x, y); scale(w / b.width, h / b.height, Offset.Zero) }) { drawImage(b, alpha = alpha, filterQuality = FilterQuality.Medium, blendMode = blend) }
/** قطعة من لوح صور: العمود والصف، وجزء من ارتفاعها. */
private fun DrawScope.piece(b: ImageBitmap, cols: Int, rows: Int, i: Int, dst: Rect, from: Float = 0f, to: Float = 1f, alpha: Float = 1f) {
    val w = b.width / cols; val h = b.height / rows
    val y0 = (h * from).roundToInt().coerceIn(0, h - 1); val y1 = (h * to).roundToInt().coerceIn(y0 + 1, h)
    clipRect(dst.left, dst.top, dst.right, dst.bottom) {
        withTransform({ translate(dst.left, dst.top); scale(dst.width / w, dst.height / (y1 - y0), Offset.Zero) }) {
            drawImage(b, IntOffset(i % cols * w, i / cols * h + y0), IntSize(w, y1 - y0), IntOffset.Zero, IntSize(w, y1 - y0), alpha, filterQuality = FilterQuality.Medium)
        }
    }
}

private fun DrawScope.ground(high: Float, glow: Float, rest: Float = 1f) {
    val c = center
    if (glow > 0f) drawCircle(Brush.radialGradient(0f to Color(0xffFFE296).copy(.26f * glow), .45f to Color(0xffFFD682).copy(.07f * glow), 1f to Color.Transparent, center = c, radius = high * .62f), high * .62f, c)
    if (glow >= 0f && rest > 0f) {
        val p = Offset(c.x, c.y + (Eye.y(-1.30f) - .5f) * high)
        val r = high * .325f
        scale(1f, .27f, p) { drawCircle(Brush.radialGradient(0f to Color(0xff001216).copy(.62f * rest), .70f to Color(0xff001216).copy(.34f * rest), 1f to Color.Transparent, center = p, radius = r), r, p) }
    }
}

/**
 * الساعة الرملية. [fallen] ما نزل من الرمل (٠ إلى ١)، و[time] ثوانٍ لحركة الحبّات، و[lean] ميل الجاذبية بالراديان.
 * الذهب والزجاج والرمل صور فوتوغرافية لمجسّم واحد، والخيط والحبّات المتدحرجة محاكاة لسقوطها. [glow] سالبة: بلا هالة ولا ظل.
 * [still]: تُرسم مرة واحدة خارج الشاشة، فتُفتح صورها في مكانها.
 */
fun DrawScope.hourglass(g: Glass, fallen: Float, time: Float, flowing: Boolean, lean: Float = 0f, glow: Float = 1f, fall: Fall? = null, still: Boolean = false) {
    val high = minOf(size.height, size.width / Eye.ASP)
    if (high < 8f) return
    val s = Art.shrink(high)
    val wide = high * Eye.ASP
    val left = (size.width - wide) / 2
    val top = (size.height - high) / 2
    val x = size.width / 2
    val u = Sand.moment(fallen)
    ground(high, glow)
    image(Art.now("m${g.kind}_back", s), left, top, wide, high)

    // ---- الزجاج ورمله: اللحظتان المحيطتان ممزوجتان
    val k = u.toInt().coerceAtMost(Sand.LAST)
    val mix = u - k
    val box = Rect(left + 170f / 769 * wide, top + 156f / 1240 * high, left + 600f / 769 * wide, top + 1030f / 1240 * high)
    fun moment(i: Int) = if (still) Art.now(Sand.name(i), s) else Art.soon(Sand.name(i), s)
    val a = moment(k) ?: Art.near(Sand::name, k, Sand.LAST, s, 2) ?: Art.now(Sand.name(k), s)
    val b = if (k < Sand.LAST && mix > .03f && high > 150f) moment(k + 1) else null
    if (b == null || mix < .03f) image(a, box.left, box.top, box.width, box.height)
    else drawIntoCanvas { c ->
        c.saveLayer(box, Paint())
        image(a, box.left, box.top, box.width, box.height, 1 - mix); image(b, box.left, box.top, box.width, box.height, mix, BlendMode.Plus)
        c.restore()
    }

    // ---- ما يتحرك
    val head = fall?.head?.invoke() ?: if (flowing) 1f else 0f
    val tail = fall?.tail?.invoke() ?: if (flowing) 0f else 1f
    if (head > 0f && tail < 1f && fallen < .9985f) {
        val z0 = -.055f
        val peak = Sand.peak(u)
        val reach = (z0 - peak)
        val from = z0 - 1.05f * tail * tail
        val to = maxOf(peak, z0 - 1.05f * head * head)
        val landed = z0 - 1.05f * head * head <= peak
        val i = floorMod((time * 30).toInt(), 40)
        val unit = Eye.unit(-.5f) * high
        fun y(z: Float) = top + Eye.y(z) * high
        // الخيط ينزل رأسيًّا مهما مال الهاتف، فيسقط بجانب القمة بقدر الميل
        val bend = lean.coerceIn(-.16f, .16f)
        if (from > to) rotate(Math.toDegrees(bend.toDouble()).toFloat(), Offset(x, y(z0))) {
            if (s < 4) {
                val w = 44f / 430 * unit
                piece(Art.now("fall", s), 40, 1, i, Rect(x - w / 2, y(from), x + w / 2, y(to) + unit * .006f), (z0 - from) * 430 / 410, (z0 - to) * 430 / 410)
            } else drawLine(Brush.verticalGradient(listOf(Color(0xffFFE3A6), Color(0xffEBC27A).copy(.75f)), y(from), y(to)), Offset(x, y(from)), Offset(x, y(to)), (unit * .020f).coerceAtLeast(1f))
        }
        if (s < 4 && reach > 0f) {
            val calm = 1f - tail
            if (landed) {
                val w = 300f / 430 * unit; val h = 170f / 430 * unit; val dx = -tan(bend) * reach * unit; val yl = y(peak) + abs(dx) * .6f
                piece(Art.now("land", s), 8, 5, i, Rect(x + dx - w / 2, yl - h * 56 / 170, x + dx + w / 2, yl + h * 114 / 170), alpha = calm)
            }
            val r = Sand.wide(u)
            if (r > .05f) { val m = r * Eye.unit(Sand.pit(u)) * high / 150f; val yc = y(Sand.pit(u)); piece(Art.now("slide", s), 5, 8, i, Rect(x - 154 * m, yc - 117.7f * m, x + 154 * m, yc - 59.7f * m), alpha = calm * head) }
        }
    }
    image(Art.now("m${g.kind}_front", s), left, top, wide, high)
}

private fun floorMod(a: Int, n: Int) = ((a % n) + n) % n

/**
 * الساعة وهي تنقلب: عند ٠ رملها ساكن في الأسفل، وعند ١٨٠ صار في الأعلى يهمّ بالنزول.
 * الرمل ينزلق بثقله لا بدوران الزجاج. سالبة: تدور إلى الجهة الأخرى. [room]: العرض المتاح، فإن ضاق ابتعدت قليلًا وهي مستعرضة.
 */
fun DrawScope.turning(g: Glass, deg: Float, glow: Float = 1f, room: Float = Float.MAX_VALUE) {
    val a = abs(deg)
    val way = if (deg < 0) -1f else 1f
    val high = minOf(size.height, size.width / Eye.ASP)
    if (high < 8f) return
    val k = (a / 6f).roundToInt()
    val rest = if (a < 90) (1 - a / 24f).coerceIn(0f, 1f) else (1 - (180 - a) / 24f).coerceIn(0f, 1f)
    if (k <= 0) { ground(high, glow, rest); rotate(deg) { hourglass(g, 1f, 0f, false, glow = -1f) }; return }
    if (k >= Turn.LAST) { ground(high, glow, rest); rotate(way * (a - 180)) { hourglass(g, 0f, 0f, false, glow = -1f) }; return }
    val s = Art.shrink(high)
    ground(high, glow, rest)
    val name = { i: Int -> Turn.name(g, i) }
    val now = Art.soon(name(k), s)
    for (i in intArrayOf(k + 1, k + 2, k - 1)) if (i in 1 until Turn.LAST) Art.soon(name(i), s)
    val b = now ?: Art.near(name, k, Turn.LAST, s, 3) ?: Art.now(name(k), s)
    val turn = Math.toRadians(a.toDouble()).toFloat()
    val across = (1.72f * abs(cos(turn)) + 2.78f * abs(sin(turn))) / Eye.VIEW * high
    val side = high * Eye.ROOM / Eye.VIEW * (room / across).coerceAtMost(1f)
    rotate(way * (a - 6 * k)) { scale(way, 1f) { image(b, center.x - side / 2, center.y - side / 2, side, side) } }
}

/** العلامة الصغيرة: ساعة بخط واحد ورمل، للأيام والعلامات. */
private val waist = floatArrayOf(.034f, .040f, .065f, .107f, .162f, .223f, .284f, .337f, .384f, .423f, .454f, .478f, .495f, .505f, .507f, .504f, .494f, .477f, .451f, .409f, .352f)
fun DrawScope.miniGlass(f: Float, line: Color, sand: Brush, fill: Color = Color.Transparent, weight: Float = size.height * .034f) {
    val h = size.height * .97f
    val half = h / 2 * .84f
    fun r(y: Float): Float { val q = abs(y).coerceAtMost(1f) * 20; val i = q.toInt().coerceAtMost(19); return .02f * h + (waist[i] + (waist[i + 1] - waist[i]) * (q - i)) / .507f * h * .216f }
    val u = Sand.moment(f)
    translate(size.width / 2, size.height / 2) {
        val p = Path()
        for (i in -24..24) { val y = -i / 24f; if (i == -24) p.moveTo(-r(y), -y * half) else p.lineTo(-r(y), -y * half) }
        for (i in 24 downTo -24) { val y = -i / 24f; p.lineTo(r(y), -y * half) }
        p.close()
        drawPath(p, fill)
        clipPath(p) {
            if (f < 1f) { val y = (Sand.pit(u) + Sand.wide(u) * .5f).coerceIn(0f, .8f) * half; drawRect(sand, Offset(-h, -y), Size(h * 2, y)) }
            if (f > 0f) { val y = -Sand.peak(u) * half; drawPath(Path().apply { moveTo(-h, h); lineTo(-h, y + h * .585f); lineTo(0f, y); lineTo(h, y + h * .585f); lineTo(h, h); close() }, sand) }
        }
        drawPath(p, line, style = Stroke(weight, join = StrokeJoin.Round))
        for (k in listOf(-1, 1)) drawLine(line, Offset(-h * .264f, k * (half + weight * .4f)), Offset(h * .264f, k * (half + weight * .4f)), weight * 1.5f, StrokeCap.Round)
    }
}

/** ثوانٍ متصلة للحركة، ولا تعمل إلا حين تُطلب. */
@Composable
fun seconds(on: Boolean): State<Float> {
    val t = remember { mutableFloatStateOf(0f) }
    LaunchedEffect(on) {
        if (!on) return@LaunchedEffect
        val start = withInfiniteAnimationFrameNanos { it } - (t.floatValue * 1e9f).toLong()
        // ثلاثون رسمة في الثانية تكفي حركة الرمل وتوفّر البطارية
        while (true) withInfiniteAnimationFrameNanos { val now = (it - start) / 1e9f; if (now - t.floatValue > .030f) t.floatValue = now }
    }
    return t
}

@Composable
fun HourglassView(g: Glass, fallen: Float, mod: Modifier, flowing: Boolean, lean: () -> Float = { 0f }, glow: Float = 1f) {
    val t = seconds(flowing)
    val f by animateFloatAsState(fallen, tween(1200, easing = FastOutSlowInEasing), label = "sand")
    Canvas(mod) { hourglass(g, f, t.value, flowing, lean(), glow) }
}

/** مؤشر الانتظار: ساعة صغيرة يفرغ رملها ثم تنقلب فينهار فيها من جديد. */
@Composable
fun TurningGlass(mod: Modifier, g: Glass = glasses[0]) {
    val turn = rememberInfiniteTransition(label = "wait")
    val p by turn.animateFloat(0f, 1f, infiniteRepeatable(tween(3300, easing = LinearEasing)), label = "p")
    Canvas(mod) {
        if (p < .60f) { val q = p / .60f; hourglass(g, q * q * (3 - 2 * q), p * 3.3f, q < .96f, glow = -1f) }
        else { val q = ((p - .62f) / .36f).coerceIn(0f, 1f); turning(g, 180 * q * q * (3 - 2 * q), -1f) }
    }
}

/** ذرّات ذهب تتصاعد من القاعدة. */
fun DrawScope.dust(t: Float, color: Color = P.honey, count: Int = 34) {
    repeat(count) { i ->
        val speed = .018f + (i * 37 % 11) * .0028f
        val p = (t * speed + i * .618f) % 1f
        val x = ((i * 97 % 101) / 101f + sin(t * .25f + i) * .018f) * size.width
        val a = sin(p * PI.toFloat()) * (.14f + (i % 4) * .08f)
        drawCircle(color.copy(a.coerceIn(0f, 1f)), size.minDimension * (.0014f + i % 4 * .0009f), Offset(x, size.height * (1.02f - p)))
    }
}
