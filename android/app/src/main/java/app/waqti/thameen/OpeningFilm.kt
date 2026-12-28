package app.waqti.thameen

import android.app.ActivityManager
import android.content.Context
import android.graphics.*
import android.opengl.GLES20.*
import android.opengl.GLSurfaceView
import android.opengl.GLUtils
import androidx.compose.ui.graphics.asAndroidPath
import androidx.compose.ui.graphics.vector.PathParser
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import javax.microedition.khronos.egl.EGL10
import javax.microedition.khronos.egl.EGLConfig
import javax.microedition.khronos.egl.EGLDisplay
import javax.microedition.khronos.opengles.GL10
import kotlin.math.*
import kotlin.random.Random

/*
 * الافتتاحية رسمٌ حي: حبات الرمل تجتمع ساعةً رملية، ثم تنقلب الساعة وينفتح الكتاب ويكتب الرملُ الاسم.
 * Nothing here is a video. The sand is drawn by the graphics card, the mark by the app's own canvas,
 * so it is sharp on every screen and needs no network. Times inside are the drawing's own seconds: PACE of them pass in one real second.
 */
internal const val FILM_MS = 3517L
internal const val PACE = 1.4f
private const val TAU = (Math.PI * 2).toFloat()
/** one unit of the mark's own drawing (1263 wide) in the space where the sand flies */
private const val K = .00285f
private const val GX = (602 - 631) * K
private const val GY = (782 - 403) * K
private const val WX = (652 - 631) * K
private const val WY = (782 - 1272) * K
private const val WORD = 888f
private const val WORD_TALL = WORD * 64.69f / 116.62f
/** the logo from the edge of its book to the other, and from the cap of its hourglass to the foot of its name */
internal const val MARK_WIDE = 1103f
internal const val MARK_TALL = 1474f

private fun lerp(a: Float, b: Float, u: Float) = a + (b - a) * u
private fun span(t: Float, a: Float, b: Float) = ((t - a) / (b - a)).coerceIn(0f, 1f)
private fun io3(u: Float) = if (u < .5f) 4 * u * u * u else 1 - (2 - 2 * u).pow(3) / 2
private fun io2(u: Float) = if (u < .5f) 2 * u * u else 1 - (2 - 2 * u).pow(2) / 2
private fun out2(u: Float) = 1 - (1 - u) * (1 - u)
private fun overshoot(u: Float) = 1 + 2.55f * (u - 1).pow(3) + 1.55f * (u - 1).pow(2)
private fun spring(u: Float) = if (u >= 1) 1f else 1 - exp(-6.2f * u) * cos(10.5f * u)
private fun slow(t: Float, a: Float, b: Float) = io3(span(t, a, b))
private fun soft(t: Float, a: Float, b: Float) = io2(span(t, a, b))
private fun mix(a: Int, b: Int, u: Float) = Color.rgb(
    lerp(Color.red(a).toFloat(), Color.red(b).toFloat(), u).roundToInt(),
    lerp(Color.green(a).toFloat(), Color.green(b).toFloat(), u).roundToInt(),
    lerp(Color.blue(a).toFloat(), Color.blue(b).toFloat(), u).roundToInt())

/** Where the eye stands: near the hourglass at first, then drawing back until the whole mark is in sight, on every shape of screen. */
internal class OpeningEye(val w: Float, val h: Float, t: Float) {
    private val wide = min(w, h * if (w > h) .95f else .62f)
    private val pull = slow(t, 1.5f, 3.3f)
    val x = lerp(GX, 0f, pull)
    val y = lerp(GY, -1.05f, pull)
    val far = lerp(6.4f, 10.6f, pull)
    val lens = 1.8652f * wide
    val cx = w / 2
    val cy = h * .43f + .176f * wide
    /** screen pixels for one unit of the mark's drawing */
    val scale = K * lens / far
    fun px(at: Float) = cx + ((at - 631f) * K - x) * lens / far
    fun py(at: Float) = cy - ((782f - at) * K - y) * lens / far
}

/** The mark, drawn from the logo's own lines. */
internal class OpeningMark(word: String, private val night: Bitmap?) {
    private fun path(d: String): Path = PathParser().parsePathString(d).toPath().asAndroidPath()
    private fun spline(vararg p: Float): Array<FloatArray> {
        val n = p.size / 3
        val out = ArrayList<FloatArray>()
        for (i in 0 until n - 1) for (k in 0 until 14) {
            val u = k / 14f
            out += FloatArray(3) { j ->
                fun at(q: Int) = p[q.coerceIn(0, n - 1) * 3 + j]
                val a = at(i - 1); val b = at(i); val c = at(i + 1); val d = at(i + 2)
                .5f * (2 * b + (c - a) * u + (2 * a - 5 * b + 4 * c - d) * u * u + (3 * b - a - 3 * c + d) * u * u * u)
            }
        }
        out += floatArrayOf(p[p.size - 3], p[p.size - 2], p[p.size - 1])
        return out.toTypedArray()
    }
    /** a stroke of the reed pen: its width changes along the line */
    private fun pen(c: Array<FloatArray>, upTo: Float, into: Path = Path()): Path {
        into.rewind()
        val last = ceil(upTo * (c.size - 1)).toInt()
        if (last <= 0) return into
        fun edge(i: Int, side: Float, first: Boolean) {
            val p = c[max(i - 1, 0)]; val q = c[min(i + 1, c.size - 1)]
            val dx = q[0] - p[0]; val dy = q[1] - p[1]
            val m = hypot(dx, dy).let { if (it == 0f) 1f else it }
            val x = c[i][0] - dy / m * c[i][2] / 2 * side
            val y = c[i][1] + dx / m * c[i][2] / 2 * side
            if (first) into.moveTo(x, y) else into.lineTo(x, y)
        }
        for (i in 0..last) edge(i, 1f, i == 0)
        for (i in last downTo 0) edge(i, -1f, false)
        into.close()
        return into
    }
    private val left = pen(spline(401f, 94f, 3f, 387f, 130f, 11f, 383f, 175f, 17f, 396f, 232f, 18f, 440f, 287f, 16f, 515f, 330f, 12f, 563f, 365f, 13f, 577f, 403f, 14f,
        562f, 452f, 11f, 512f, 520f, 10f, 463f, 586f, 13f, 444f, 645f, 14f, 455f, 700f, 10f, 495f, 752f, 3f), 1f)
    private val right = pen(spline(716f, 50f, 3f, 744f, 95f, 10f, 757f, 150f, 17f, 746f, 220f, 19f, 702f, 283f, 17f, 648f, 335f, 13f, 626f, 378f, 12f, 640f, 428f, 8f,
        694f, 476f, 9f, 762f, 520f, 12f, 806f, 572f, 15f, 821f, 628f, 14f, 804f, 702f, 3f), 1f)
    private val sand = path("M415,182C438,158 470,155 512,174C565,198 628,203 672,162C690,145 700,134 711,121C718,165 714,206 690,242C660,287 606,312 601,362C605,420 614,490 621,560C634,640 700,690 772,702C690,703 592,720 510,742C572,690 609,632 609,560C607,490 596,425 588,364C577,318 520,290 480,262C444,238 416,212 415,182Z")
    private val caps = listOf("M401,95C455,64 620,44 713,46C700,64 500,92 401,95Z", "M495,760C525,738 700,714 803,711C770,732 600,762 495,760Z").map(::path)
    private val pages = listOf("M222,806C300,838 400,813 470,821C562,834 612,892 626,946C540,892 350,866 130,873Z", "M1041,806C963,838 863,813 793,821C701,834 651,892 637,946C723,892 913,866 1133,873Z").map(::path)
    private val cover = listOf("M80,911L113,889C300,891 490,925 628,966C480,933 290,909 80,911Z", "M1183,911L1150,889C963,891 773,925 635,966C783,933 973,909 1183,911Z").map(::path)
    private val spine = path("M230,926C400,933 545,960 631,987C717,960 862,933 1033,926C880,944 725,980 631,1012C537,980 382,944 230,926Z")
    private val name = path(word)
    private val halos = listOf(floatArrayOf(241f, 130f, 211f), floatArrayOf(197f, 127f, 207f), floatArrayOf(241f, -46f, 37f), floatArrayOf(197f, -40f, 33f)).map { (r, from, to) ->
        Array(41) { i -> Math.toRadians((from + (to - from) * i / 40).toDouble()).let { a -> floatArrayOf(601 + r * cos(a).toFloat(), 396 + r * sin(a).toFloat(), 7f) } }
    }
    private val halo = List(4) { Path() }
    private val rays = listOf(828, 239, 882, 197, 884, 378, 952, 372, 868, 512, 935, 537, 378, 583, 322, 630, 322, 454, 258, 463, 338, 314, 274, 289).map { it.toFloat() }.chunked(4)
    private val flow = spline(560f, 180f, 60f, 628f, 240f, 34f, 606f, 310f, 14f, 596f, 372f, 7f, 604f, 450f, 7f, 612f, 540f, 9f, 618f, 610f, 22f, 640f, 690f, 70f)
    private val ray = Path()
    private val box = RectF()
    private val ink = Paint(Paint.ANTI_ALIAS_FLAG)
    private val picture = Paint(Paint.FILTER_BITMAP_FLAG)
    private val veil = Paint()

    private fun ink(color: Int, alpha: Float) = ink.apply { shader = null; this.color = color; this.alpha = (Color.alpha(color) * alpha.coerceIn(0f, 1f)).roundToInt() }
    private fun ink(shade: Shader, alpha: Float) = ink.apply { color = Color.BLACK; shader = shade; this.alpha = (255 * alpha.coerceIn(0f, 1f)).roundToInt() }

    fun glass(k: Canvas, t: Float, spin: Float, circle: Float, shine: Float, hot: Float, alpha: Float) {
        for (i in halos.indices) {
            val e = io3((circle * 1.5f - (i % 2) * .25f - (if (i > 1) .2f else 0f)).coerceIn(0f, 1f))
            if (e <= 0f) continue
            k.save()
            k.rotate(Math.toDegrees(((1 - e) * -2.2 + sin(t * .9 + i) * .02)).toFloat(), 601f, 396f)
            k.drawPath(pen(halos[i], e, halo[i]), ink(0xFFF8D48A.toInt(), .62f * alpha))
            k.restore()
        }
        rays.forEachIndexed { i, (hx, hy, tx, ty) ->
            val p = (shine * 1.9f - i * .15f).coerceIn(0f, 1f)
            if (p <= 0f) return@forEachIndexed
            val e = max(0f, overshoot(p))
            val a = atan2(ty - hy, tx - hx)
            val l = hypot(tx - hx, ty - hy) * e * (1 + .07f * sin(t * 3 + i * 2))
            val r = 9.5f * e
            val x = hx - cos(a) * 60 * (1 - e); val y = hy - sin(a) * 60 * (1 - e)
            ray.rewind()
            ray.moveTo(x + cos(a) * l, y + sin(a) * l)
            box.set(x - r, y - r, x + r, y + r)
            ray.arcTo(box, Math.toDegrees((a + 1.45f).toDouble()).toFloat(), Math.toDegrees((TAU - 2.9f).toDouble()).toFloat())
            ray.close()
            k.drawPath(ray, ink(0xFFFFC24A.toInt(), alpha))
        }
        k.save()
        k.rotate(Math.toDegrees(spin.toDouble()).toFloat(), 602f, 403f)
        val gold = intArrayOf(0xFFC9A63C.toInt(), 0xFFE2C75E.toInt(), 0xFFE6CE68.toInt(), 0xFFCFAB3E.toInt())
        for (i in gold.indices) gold[i] = mix(gold[i], 0xFFFFEFAE.toInt(), hot)
        k.drawPath(sand, ink(LinearGradient(600f, 120f, 620f, 742f, gold, floatArrayOf(0f, .3f, .7f, 1f), Shader.TileMode.CLAMP), alpha))
        if (t > 0f) {
            k.save()
            k.clipPath(sand)
            for (i in 0 until 60) {
                val u = (t * (.16f + (i * 7 % 10) * .012f) + i * .6180339f) % 1f
                val q = flow[(u * (flow.size - 1)).toInt()]
                k.drawCircle(q[0] + sin(i * 12.9f) * q[2] * .8f, q[1] + cos(i * 7.7f) * 5, if (i % 5 != 0) 2.2f else 3.4f,
                    ink(if (i % 4 != 0) 0xFFFFF3C4.toInt() else 0xFFB98A22.toInt(), .75f * sin(u * Math.PI.toFloat()) * alpha))
            }
            k.restore()
        }
        ink(mix(0xFFF8E9C2.toInt(), 0xFFFFFBEA.toInt(), hot), alpha)
        k.drawPath(left, ink); k.drawPath(right, ink); caps.forEach { k.drawPath(it, ink) }
        k.restore()
    }

    private fun book(k: Canvas, b: Float) {
        if (b <= .001f) return
        val e = spring(b)
        val a = b * 6
        for (i in 0..1) {
            k.save()
            k.translate(631f, 915f)
            k.rotate(Math.toDegrees(((if (i == 1) 1 else -1) * (1 - min(1f, e)) * -.5f).toDouble()).toFloat())
            k.scale(cos((1 - e) * 1.5f), 1f)
            k.translate(-631f, -915f)
            if (i == 1) k.clipRect(631f, 780f, 1201f, 1040f) else k.clipRect(61f, 780f, 631f, 1040f)
            k.drawPath(pages[i], ink(LinearGradient(0f, 806f, 0f, 946f, 0xFFFFEDBB.toInt(), 0xFFF6CF7C.toInt(), Shader.TileMode.CLAMP), a))
            k.drawPath(cover[i], ink(0xFF7CC9C9.toInt(), a))
            k.drawPath(spine, ink(0xFFDDF2F0.toInt(), a))
            k.restore()
        }
    }

    fun word(k: Canvas, paint: Paint) {
        k.save()
        k.translate(652 - WORD / 2, 1272 - WORD_TALL / 2)
        k.scale(WORD / 116.62f, WORD / 116.62f)
        k.translate(-5.12f, -4.5f)
        k.drawPath(name, paint)
        k.restore()
    }

    /** The name is painted once at its last size, so the slowest device only has to lay a picture. */
    private class Name(val scale: Float, val warm: Bitmap, val hot: Bitmap)
    @Volatile private var names: Name? = null
    fun prepare(w: Float, h: Float) {
        val s = OpeningEye(w, h, 9f).scale
        if (s <= 0f || names?.scale == s) return
        fun paint(vararg c: Int): Bitmap = Bitmap.createBitmap(ceil(WORD * s).toInt() + 4, ceil(WORD_TALL * s).toInt() + 4, Bitmap.Config.ARGB_8888).also { b ->
            val k = Canvas(b)
            k.translate(2f, 2f); k.scale(s, s); k.translate(WORD / 2 - 652, WORD_TALL / 2 - 1272)
            word(k, Paint(Paint.ANTI_ALIAS_FLAG).apply { shader = LinearGradient(0f, 0f, 0f, 64.69f, c, floatArrayOf(0f, .55f, 1f), Shader.TileMode.CLAMP) })
        }
        names = Name(s, paint(0xFFFFF9E6.toInt(), 0xFFF7E2A9.toInt(), 0xFFE3B95A.toInt()), paint(0xFFFFFBEA.toInt(), 0xFFFFF3D0.toInt(), 0xFFFFE9B4.toInt()))
    }

    fun night(k: Canvas, w: Float, h: Float, alpha: Float) {
        val b = night ?: return
        val s = max(w / b.width, h / b.height)
        val x = (w - b.width * s) / 2; val y = (h - b.height * s) * .42f
        picture.alpha = (255 * alpha.coerceIn(0f, 1f)).roundToInt()
        box.set(x, y, x + b.width * s, y + b.height * s)
        k.drawBitmap(b, null, box, picture)
    }

    fun draw(k: Canvas, w: Float, h: Float, t: Float) {
        val eye = OpeningEye(w, h, t)
        val s = eye.scale
        val seen = slow(t, 1.42f, 1.95f)
        if (seen > 0f) {
            k.save()
            k.translate(eye.px(0f), eye.py(0f)); k.scale(s, s)
            val rest = if (t < 2.95f) 0f else exp(-(t - 2.95f) * 2.89f)
            glass(k, t, TAU * slow(t, 1.75f, 2.95f) + sin((t - 2.95f) * 8) * .08f * rest, span(t, 1.9f, 3f), span(t, 2.3f, 3.3f), 1 - soft(t, 1.8f, 2.25f), seen)
            book(k, span(t, 2.2f, 3.35f))
            k.restore()
        }
        val written = soft(t, 2.95f, 4.05f)
        val n = names
        if (written <= 0f || n == null) return
        val z = s / n.scale
        val x = eye.px(652 - WORD / 2) - 2 * z; val y = eye.py(1272 - WORD_TALL / 2) - 2 * z
        box.set(x, y, x + n.warm.width * z, y + n.warm.height * z)
        val hot = 1 - soft(t, 3.45f, 4.2f)
        val layer = if (written < 1f) k.saveLayer(box, null) else -1
        picture.alpha = 255; k.drawBitmap(n.warm, null, box, picture)
        if (hot > 0f) { picture.alpha = (255 * hot).roundToInt(); k.drawBitmap(n.hot, null, box, picture) }
        if (layer >= 0) { // it is written from the right, as a reader reads it
            val e = 1 - written * 1.12f
            veil.xfermode = PorterDuffXfermode(PorterDuff.Mode.DST_IN)
            veil.shader = LinearGradient(box.left + box.width() * e, 0f, box.left + box.width() * (e + .14f), 0f, Color.TRANSPARENT, Color.BLACK, Shader.TileMode.CLAMP)
            k.drawRect(box, veil)
            k.restoreToCount(layer)
        }
    }

    /** where the ink of a drawing is, on a small grid */
    fun ink(x: Float, y: Float, w: Float, h: Float, step: Float, what: (Canvas) -> Unit): Alpha {
        val b = Bitmap.createBitmap(ceil(w / step).toInt(), ceil(h / step).toInt(), Bitmap.Config.ARGB_8888)
        Canvas(b).apply { scale(1 / step, 1 / step); translate(-x, -y); what(this) }
        val all = IntArray(b.width * b.height).also { b.getPixels(it, 0, b.width, 0, 0, b.width, b.height) }
        val out = Alpha(b.width, b.height, FloatArray(all.size) { (all[it] ushr 24) / 255f })
        b.recycle()
        return out
    }
    fun resting(k: Canvas) = glass(k, 0f, 0f, 0f, 0f, 0f, 1f)
    private val letters by lazy { Paint(Paint.ANTI_ALIAS_FLAG).apply { shader = LinearGradient(0f, 0f, 0f, 64.69f, intArrayOf(0xFFFFF9E6.toInt(), 0xFFF7E2A9.toInt(), 0xFFE3B95A.toInt()), floatArrayOf(0f, .55f, 1f), Shader.TileMode.CLAMP) } }
    /** The whole logo at rest inside a frame of [w] by [h], as the opening leaves it. Only the sand goes on with [t]. */
    fun still(k: Canvas, w: Float, h: Float, t: Float) {
        val s = min(w / MARK_WIDE, h / MARK_TALL)
        k.save()
        k.translate(w / 2 - 631.5f * s, h / 2 - 781f * s); k.scale(s, s)
        glass(k, 5f + t, 0f, 1f, 1f, 0f, 1f)
        book(k, 1f)
        word(k, letters)
        k.restore()
    }
    fun named(k: Canvas) = word(k, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.WHITE })
}

internal class Alpha(val w: Int, val h: Int, val a: FloatArray) {
    fun blurred(sigma: Float): FloatArray {
        val r = ceil(sigma * 2.6f).toInt()
        val g = FloatArray(r + 1) { exp(-it * it / (2 * sigma * sigma)) }
        val sum = g.sum() * 2 - g[0]
        var from = a
        for (down in listOf(false, true)) {
            val to = FloatArray(from.size)
            for (y in 0 until h) for (x in 0 until w) {
                var v = 0f
                for (o in -r..r) {
                    val p = if (down) x else x + o
                    val q = if (down) y + o else y
                    if (p in 0 until w && q in 0 until h) v += from[q * w + p] * g[abs(o)]
                }
                to[y * w + x] = v / sum
            }
            from = to
        }
        return from
    }
}

/** The moment the first picture reached the screen: both drawings count from it. */
internal class OpeningClock { @Volatile var began = 0L }

/** The sand and the light behind the mark. It has a thread and a surface of its own, so it stays smooth while the app prepares its first page. */
internal class SandView(context: Context, private val clock: OpeningClock, private val mark: OpeningMark, private val night: Bitmap, private val shown: () -> Unit, private val failed: () -> Unit) :
    GLSurfaceView(context), GLSurfaceView.Renderer {
    private val memory = context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
    private val weak = memory.isLowRamDevice || memory.memoryClass < 160 || Runtime.getRuntime().availableProcessors() < 6
    private val grains = if (weak) 26000 else 70000
    private var count = grains
    private val widest = if (weak) 720 else 1080
    private var w = 1f
    private var h = 1f
    private var before = 0L
    private var late = 0f
    private var told = false
    private var broken = false
    private var sand = 0
    private var quad = 0
    private val buffers = IntArray(2)
    private val pictures = IntArray(3)
    private val glassLight = floatArrayOf(602f - 760, 403f - 760, 1520f, 1520f)
    private val wordLight = floatArrayOf(652f - 820, 1272f - 600, 1640f, 1200f)
    private val turn = FloatArray(16)

    init {
        setEGLContextClientVersion(2)
        setEGLConfigChooser { egl: EGL10, display: EGLDisplay -> choose(egl, display) }
        preserveEGLContextOnPause = true
        setRenderer(this)
        renderMode = RENDERMODE_CONTINUOUSLY
    }
    private fun choose(egl: EGL10, display: EGLDisplay): EGLConfig {
        val found = arrayOfNulls<EGLConfig>(1)
        val n = IntArray(1)
        for (bits in listOf(8, 5)) {
            val want = intArrayOf(EGL10.EGL_RED_SIZE, bits, EGL10.EGL_GREEN_SIZE, bits, EGL10.EGL_BLUE_SIZE, bits, 0x3040, 4, EGL10.EGL_NONE)
            if (egl.eglChooseConfig(display, want, found, 1, n) && n[0] > 0) found[0]?.let { return it }
        }
        error("no surface for the opening")
    }
    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
        super.onSizeChanged(w, h, oldw, oldh)
        val z = min(1f, widest / min(w, h).coerceAtLeast(1).toFloat())
        holder.setFixedSize((w * z).roundToInt(), (h * z).roundToInt())
    }

    private fun program(v: String, f: String): Int {
        val p = glCreateProgram()
        for ((kind, file) in listOf(GL_VERTEX_SHADER to v, GL_FRAGMENT_SHADER to f)) {
            val s = glCreateShader(kind)
            glShaderSource(s, context.assets.open("opening/$file").bufferedReader().use { it.readText() })
            glCompileShader(s)
            glAttachShader(p, s)
        }
        glLinkProgram(p)
        val ok = IntArray(1)
        glGetProgramiv(p, GL_LINK_STATUS, ok, 0)
        check(ok[0] == GL_TRUE) { glGetProgramInfoLog(p) }
        return p
    }
    private fun floats(a: FloatArray): FloatBuffer = ByteBuffer.allocateDirect(a.size * 4).order(ByteOrder.nativeOrder()).asFloatBuffer().put(a).apply { position(0) }
    private fun soften() {
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR); glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR)
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE); glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE)
    }
    private fun light(id: Int, box: FloatArray, what: (Canvas) -> Unit) {
        val a = mark.ink(box[0], box[1], box[2], box[3], box[2] / 96f, what)
        val near = a.blurred(1.5f); val far = a.blurred(7f)
        val bytes = ByteBuffer.allocateDirect(near.size)
        for (i in near.indices) bytes.put((255 * (.9f * near[i] + 1.15f * far[i])).coerceAtMost(255f).toInt().toByte())
        bytes.position(0)
        glBindTexture(GL_TEXTURE_2D, id)
        glPixelStorei(GL_UNPACK_ALIGNMENT, 1)
        glTexImage2D(GL_TEXTURE_2D, 0, GL_ALPHA, a.w, a.h, 0, GL_ALPHA, GL_UNSIGNED_BYTE, bytes)
        glPixelStorei(GL_UNPACK_ALIGNMENT, 4)
        soften()
    }
    /** every grain has three places: in the ring of dust, in the hourglass and in the name */
    private fun places(): FloatArray {
        val r = Random(77)
        fun spots(a: Alpha) = a.a.indices.filter { a.a[it] > .43f }.toIntArray()
        val glass = mark.ink(192f, -7f, 820f, 820f, 4f, mark::resting); val inGlass = spots(glass)
        val x0 = 652 - WORD / 2; val y0 = 1272 - WORD_TALL / 2
        val word = mark.ink(x0, y0, WORD, WORD_TALL, 3f, mark::named); val inWord = spots(word)
        val out = FloatArray(grains * 13)
        var o = 0
        repeat(grains) {
            val a = r.nextFloat() * TAU; val far = .95f + r.nextFloat().pow(2) * .7f
            out[o++] = cos(a) * far; out[o++] = (r.nextFloat() - .5f) * .16f; out[o++] = sin(a) * far
            val p = inGlass[r.nextInt(inGlass.size)]
            out[o++] = (192 + (p % glass.w + r.nextFloat()) * 4 - 602) * K; out[o++] = (403 + 7 - (p / glass.w + r.nextFloat()) * 4) * K; out[o++] = (r.nextFloat() - .5f) * .04f
            val q = inWord[r.nextInt(inWord.size)]
            out[o++] = (x0 + (q % word.w + r.nextFloat()) * 3 - 652) * K; out[o++] = (1272 - y0 - (q / word.w + r.nextFloat()) * 3) * K; out[o++] = (r.nextFloat() - .5f) * .03f
            repeat(4) { out[o++] = r.nextFloat() }
        }
        return out
    }

    override fun onSurfaceCreated(gl: GL10?, config: EGLConfig?) {
        runCatching {
            sand = program("sand.vert", "sand.frag"); quad = program("quad.vert", "quad.frag")
            glGenBuffers(2, buffers, 0); glGenTextures(3, pictures, 0)
            glBindBuffer(GL_ARRAY_BUFFER, buffers[0]); glBufferData(GL_ARRAY_BUFFER, grains * 52, floats(places()), GL_STATIC_DRAW)
            glBindBuffer(GL_ARRAY_BUFFER, buffers[1]); glBufferData(GL_ARRAY_BUFFER, 32, floats(floatArrayOf(0f, 0f, 1f, 0f, 0f, 1f, 1f, 1f)), GL_STATIC_DRAW)
            glBindTexture(GL_TEXTURE_2D, pictures[0]); GLUtils.texImage2D(GL_TEXTURE_2D, 0, night, 0); soften()
            light(pictures[1], glassLight, mark::resting); light(pictures[2], wordLight, mark::named)
            check(glGetError() == GL_NO_ERROR)
        }.onFailure { broken = true; post(failed) }
    }
    override fun onSurfaceChanged(gl: GL10?, width: Int, height: Int) { w = width.toFloat(); h = height.toFloat(); glViewport(0, 0, width, height) }

    override fun onDrawFrame(gl: GL10?) {
        if (broken) return
        val now = System.nanoTime()
        if (clock.began == 0L) clock.began = now
        val t = (now - clock.began) / 1e9f * PACE
        // a device that falls behind is given fewer, larger grains; the drawing stays the same
        if (before != 0L) { late = late * .8f + (now - before) / 1e6f * .2f; if (late > 25f && count > 9000 && t > .25f) { count = (count * .72f).toInt(); late = 16f } }
        before = now
        frame(t)
        if (!told) { told = true; post(shown) }
    }

    private fun frame(t: Float) {
        val eye = OpeningEye(w, h, t)
        glDisable(GL_BLEND); glDisable(GL_DEPTH_TEST)
        val dawn = (lerp(.28f, .82f, out2(span(t, 0f, 1.6f))) / .82f).pow(1.35f)
        val s = max(w / night.width, h / night.height)
        val x = (w - night.width * s) / 2; val y = (h - night.height * s) * .42f
        lay(pictures[0], x, y, x + night.width * s, y + night.height * s, dawn, dawn, dawn, 0f)
        glEnable(GL_BLEND); glBlendFunc(GL_ONE, GL_ONE_MINUS_SRC_ALPHA)
        shine(pictures[1], glassLight, eye, soft(t, .95f, 1.6f) * (1 - soft(t, 1.8f, 2.15f)))
        shine(pictures[2], wordLight, eye, .95f * soft(t, 2.75f, 3.3f) * (1 - soft(t, 3.35f, 4.05f)))
        if (t < 2.05f) grains(eye, t, 12, GX, GY, 0f, turned(GX, GY, 0f, 2.3f, .4f, t * 1.6f, .1f), span(t, .05f, 1.62f), .85f, .25f, slow(t, .02f, .4f) * (1 - slow(t, 1.6f, 2.05f)), .527f)
        else if (t < 4.1f) grains(eye, t, 24, WX, WY, .05f, turned(GX, GY, .2f, 1.2f, .3f, t * 2.2f, .1f), span(t, 2.05f, 3.35f), .5f, .4f, slow(t, 2.05f, 2.4f) * (1 - slow(t, 3.2f, 4f)), .558f)
    }
    private fun lay(picture: Int, l: Float, t: Float, r: Float, b: Float, red: Float, green: Float, blue: Float, mask: Float) {
        glUseProgram(quad)
        glBindBuffer(GL_ARRAY_BUFFER, buffers[1])
        val at = glGetAttribLocation(quad, "aAt")
        glEnableVertexAttribArray(at); glVertexAttribPointer(at, 2, GL_FLOAT, false, 0, 0)
        glActiveTexture(GL_TEXTURE0); glBindTexture(GL_TEXTURE_2D, picture)
        glUniform1i(glGetUniformLocation(quad, "uPicture"), 0)
        glUniform4f(glGetUniformLocation(quad, "uBox"), l / w * 2 - 1, 1 - t / h * 2, r / w * 2 - 1, 1 - b / h * 2)
        glUniform4f(glGetUniformLocation(quad, "uTint"), red, green, blue, mask)
        glDrawArrays(GL_TRIANGLE_STRIP, 0, 4)
        glDisableVertexAttribArray(at)
    }
    private fun shine(picture: Int, box: FloatArray, eye: OpeningEye, a: Float) {
        if (a > .01f) lay(picture, eye.px(box[0]), eye.py(box[1]), eye.px(box[0] + box[2]), eye.py(box[1] + box[3]), a, a * .82f, a * .52f, 1f)
    }
    private fun turned(x: Float, y: Float, z: Float, s: Float, rx: Float, ry: Float, rz: Float): FloatArray {
        val a = cos(rx); val b = sin(rx); val c = cos(ry); val d = sin(ry); val e = cos(rz); val f = sin(rz)
        val all = floatArrayOf(c * e * s, (a * f + b * e * d) * s, (b * f - a * e * d) * s, 0f, -c * f * s, (a * e - b * f * d) * s, (b * e + a * f * d) * s, 0f, d * s, -b * c * s, a * c * s, 0f, x, y, z, 1f)
        return all.copyInto(turn)
    }
    private fun grains(eye: OpeningEye, t: Float, target: Int, x: Float, y: Float, z: Float, from: FloatArray, p: Float, swirl: Float, order: Float, alpha: Float, heat: Float) {
        if (alpha <= .002f) return
        glUseProgram(sand)
        glBindBuffer(GL_ARRAY_BUFFER, buffers[0])
        val at = listOf(Triple("aFrom", 3, 0), Triple("aTo", 3, target), Triple("aSeed", 4, 36)).map { (name, size, offset) ->
            glGetAttribLocation(sand, name).also { if (it >= 0) { glEnableVertexAttribArray(it); glVertexAttribPointer(it, size, GL_FLOAT, false, 52, offset) } }
        }
        fun u(name: String) = glGetUniformLocation(sand, name)
        val size = .6f * min(2f, sqrt(102400f / count))
        val dim = min(1f, sqrt(count / 102400f) * 1.05f)
        glUniformMatrix4fv(u("uFrom"), 1, false, from, 0)
        glUniform3f(u("uTo"), x, y, z)
        glUniform4f(u("uMove"), p, t, swirl, order)
        glUniform4f(u("uLook"), alpha, size, heat * dim, .008f)
        glUniform4f(u("uEye"), eye.x, eye.y, eye.far, eye.lens)
        glUniform4f(u("uScreen"), w, h, eye.cx, eye.cy)
        glDrawArrays(GL_POINTS, 0, count)
        at.forEach { if (it >= 0) glDisableVertexAttribArray(it) }
    }
}
