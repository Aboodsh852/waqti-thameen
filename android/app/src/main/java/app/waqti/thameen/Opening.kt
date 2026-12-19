package app.waqti.thameen

import androidx.compose.animation.core.*
import androidx.compose.foundation.*
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.runtime.*
import androidx.compose.ui.*
import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.*
import androidx.compose.ui.platform.*
import androidx.compose.ui.semantics.*
import androidx.compose.ui.unit.*
import androidx.core.content.res.ResourcesCompat
import kotlinx.coroutines.*
import kotlin.math.*

/** ذرّات الاسم: أين تستقر كل حبّة ذهب لتكتب «وقتي ثمين». */
private class Grains(val word: ImageBitmap, val to: FloatArray, val seed: FloatArray) { val count = to.size / 2 }

private suspend fun grains(ctx: android.content.Context, w: Int, full: Boolean): Grains = withContext(Dispatchers.Default) {
    val d = ResourcesCompat.getDrawable(ctx.resources, R.drawable.wordmark, null)!!
    val h = w * d.intrinsicHeight / d.intrinsicWidth
    val b = android.graphics.Bitmap.createBitmap(w, h, android.graphics.Bitmap.Config.ARGB_8888)
    d.setBounds(0, 0, w, h); d.draw(android.graphics.Canvas(b))
    if (!full) return@withContext Grains(b.asImageBitmap(), FloatArray(0), FloatArray(0))
    val px = IntArray(w * h); b.getPixels(px, 0, w, 0, 0, w, h)
    val r = java.util.Random(5)
    val on = ArrayList<Float>()
    val step = sqrt(px.count { it ushr 24 > 150 } / 1500f).coerceAtLeast(1f)
    var y = 0f
    while (y < h) { var x = r.nextFloat() * step; while (x < w) { if (px[y.toInt() * w + x.toInt()] ushr 24 > 150) { on.add(x + (r.nextFloat() - .5f) * step * .7f); on.add(y + (r.nextFloat() - .5f) * step * .7f) }; x += step }; y += step }
    b.prepareToDraw()
    Grains(b.asImageBitmap(), on.toFloatArray(), FloatArray(on.size * 2) { r.nextFloat() })
}

private fun ease(x: Float) = x.coerceIn(0f, 1f).let { it * it * (3 - 2 * it) }
private fun part(t: Float, from: Float, to: Float) = ((t - from) / (to - from)).coerceIn(0f, 1f)

/**
 * الافتتاح: تنقلب الساعة، وترتسم حولها هالة الشعار، وتجتمع حبّات الذهب فتكتب اسم التطبيق من يمينه إلى يساره، ثم يبيضّ ويمرّ عليه الضوء.
 * كاملًا أول مرة في اليوم، ومختصرًا بعدها. وكل حركته في مرحلة الرسم وحدها.
 */
@Composable
fun Opening(done: () -> Unit) {
    val ctx = LocalContext.current
    val full = remember { val p = ctx.getSharedPreferences("opening", 0); val d = java.time.LocalDate.now().toString(); (p.getString("day", "") != d).also { p.edit().putString("day", d).apply() } }
    val t = remember { Animatable(0f) }
    val last = if (full) 2.75f else .62f
    val doneNow by rememberUpdatedState(done)
    var grains by remember { mutableStateOf<Grains?>(null) }
    val glass = myGlass()
    val conf = LocalConfiguration.current
    val wide = with(LocalDensity.current) { minOf(220.dp, conf.screenWidthDp.dp * .55f, conf.screenHeightDp.dp * .29f).roundToPx() }
    var finished by remember { mutableStateOf(false) }
    fun finish() { if (!finished) { finished = true; doneNow() } }
    LaunchedEffect(Unit) {
        if (!android.animation.ValueAnimator.areAnimatorsEnabled()) { finish(); return@LaunchedEffect }
        grains = grains(ctx, wide, full)
        t.animateTo(last, tween((last * 1000).toInt(), easing = LinearEasing)); finish()
    }
    val paint = remember { android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply { strokeCap = android.graphics.Paint.Cap.ROUND } }
    val spots = remember(grains) { FloatArray(grains?.to?.size ?: 0) }
    BoxWithConstraints(Modifier.fillMaxSize().clickable(remember { MutableInteractionSource() }, null, onClickLabel = "تخطَّ الافتتاحية") { finish() }.semantics { contentDescription = "وقتي ثمين" }) {
        val mid = maxHeight * .375f
        val h = minOf(346.dp, maxHeight * .46f, maxWidth * .96f)
        Box(Modifier.fillMaxSize().skyDial(mid, h,
            { if (full) .12f + .88f * ease(part(t.value, 0f, 1.24f)) else 1f },
            { if (full) ease(part(t.value, .1f, 2.36f)) else 1f }))
        Canvas(Modifier.fillMaxSize()) {
            val now = t.value
            val c = Offset(size.width / 2, mid.toPx())
            val high = h.toPx() * .83f
            val box = Size(high * .62f, high)
            inset((size.width - box.width) / 2, c.y - high / 2, (size.width - box.width) / 2, size.height - c.y - high / 2) {
                val turn = if (full) ease(part(now, .05f, 1.15f)) else 1f
                if (turn < 1f) turning(glass, turn * 180f)
                else { val s = now - if (full) 1.15f else 0f; val f = if (full) (s / .5f).coerceIn(0f, 1f) else 1f; hourglass(glass, 0f, now, true, fall = Fall({ f }, { 0f })) }
            }
            val g = grains ?: return@Canvas
            val ww = g.word.width.toFloat(); val wh = g.word.height.toFloat()
            val left = (size.width - ww) / 2
            val top = c.y + h.toPx() * .55f + min(24.dp.toPx(), size.height * .023f)
            if (full) {
                val fade = 1f - ease(part(now, 1.95f, 2.35f))
                if (fade > 0f && now > .55f) {
                    for (tone in 0..2) {
                        var n = 0
                        var i = tone
                        while (i < g.count) {
                            val tx = g.to[i * 2]; val ty = g.to[i * 2 + 1]
                            val s0 = g.seed[i * 4]; val s1 = g.seed[i * 4 + 1]; val s2 = g.seed[i * 4 + 2]
                            // اليمين يُكتب أولًا
                            val begin = .55f + (1 - tx / ww) * .62f + s2 * .16f
                            val p = part(now, begin, begin + .72f)
                            if (p > 0f) {
                                val e = 1 - (1 - p).pow(3)
                                val a = s0 * 2 * PI.toFloat() + e * 2.4f
                                val far = high * (.40f + s1 * .30f)
                                val x0 = c.x + cos(a) * far; val y0 = c.y + sin(a) * far * .92f
                                spots[n++] = x0 + (left + tx - x0) * e; spots[n++] = y0 + (top + ty - y0) * e * e.pow(.35f)
                            }
                            i += 3
                        }
                        paint.color = intArrayOf(0xffF7E2A6.toInt(), 0xffDDB152.toInt(), 0xffF0CC78.toInt())[tone]; paint.alpha = (255 * fade).toInt(); paint.strokeWidth = (1.5f + tone * .3f) * density
                        drawContext.canvas.nativeCanvas.drawPoints(spots, 0, n, paint)
                    }
                }
            }
            val shown = if (full) ease(part(now, 1.75f, 2.30f)) else ease(part(now, 0f, .30f))
            if (shown > 0f) {
                translate(left, top) { drawImage(g.word, alpha = shown) }
                val sweep = if (full) part(now, 2.12f, 2.70f) else part(now, .1f, .57f)
                if (sweep > 0f && sweep < 1f) drawIntoCanvas { v -> // لمعة ذهبية تمرّ على الحروف وحدها
                    v.saveLayer(Rect(left, top, left + ww, top + wh), Paint())
                    translate(left, top) { drawImage(g.word) }
                    val x = left + ww * (1.25f - sweep * 1.5f)
                    drawRect(Brush.linearGradient(listOf(Color.Transparent, Color(0xffF3CF6E), Color.Transparent), Offset(x - 46.dp.toPx(), top), Offset(x + 46.dp.toPx(), top + wh * .35f)), Offset(left, top), Size(ww, wh), blendMode = BlendMode.SrcIn)
                    v.restore()
                }
            }
        }
    }
}
