package app.waqti.thameen

import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.*
import androidx.compose.ui.unit.*
import kotlin.math.*

/** Keep the sky still. The negative space in the middle belongs to the mark. */
internal fun Modifier.openingSky(style: Int) = drawWithCache {
    val sky = skies[style]
    val w = size.width
    val h = size.height
    val short = min(w, h)
    val gold = Color(0xffffdb94)
    val bg = Brush.verticalGradient(0f to sky.top, .42f to sky.mid, .79f to lerp(sky.lit, sky.ink, .26f), 1f to sky.ink)
    val center = Offset(w * .5f, h * .38f)
    val light = Brush.radialGradient(listOf(sky.mist.copy(.22f), sky.mist.copy(0f)), center, max(1f, short * .76f))
    val rand = java.util.Random(613)
    val specks = List(68) { Offset(w * rand.nextFloat(), h * rand.nextFloat() * .82f) }
        .filter { it.y < h * .16f || abs(it.x - w * .5f) > w * .35f }
    val hills = List(4) { layer ->
        Path().apply {
            moveTo(0f, h)
            for (i in 0..144) {
                val u = i / 144f
                val z = .035f * sin(7f * u + 2.45f * layer) + .012f * cos(16f * u - 1.4f * layer) +
                    .005f * sin(40f * u + layer) + .002f * sin(81f * u)
                lineTo(u * w, (.777f + layer * .046f - .081f * abs(u - .5f) + z) * h)
            }
            lineTo(w, h)
            close()
        }
    }
    val fade = Brush.verticalGradient(.54f to sky.ink.copy(0f), .82f to sky.ink.copy(.4f), 1f to sky.ink)
    val hair = min(.78.dp.toPx(), short * .0025f)
    onDrawBehind {
        drawRect(bg)
        drawRect(light)
        specks.forEachIndexed { i, p ->
            if (i % 13 == 0) drawPath(star8(p, hair * 2.7f), gold.copy(.68f))
            else drawCircle(Color.White.copy(.19f + i % 5 * .07f), hair * (.64f + i % 4 * .21f), p)
        }
        hills.forEachIndexed { i, path ->
            drawPath(path, lerp(sky.mist, sky.ink, .57f + .122f * i))
            if (i < 3) drawPath(path, gold.copy(.21f - .05f * i), style = Stroke(hair))
        }
        drawRect(fade)
    }
}

/** Two leaves and the fine rays of the initiative emblem, sized with the photographic glass. */
internal fun Modifier.openBook(reveal: () -> Float) = drawWithCache {
    val d = size.minDimension
    val c = Offset(d * .5f, d * .39f)
    val line = max(.65f, d * .0048f)
    val gold = Color(0xffffda8c)
    val lamp = Brush.radialGradient(listOf(Color(0xfff4d38c).copy(.14f), gold.copy(0f)), c, max(1f,d * .52f))
    val page = Brush.verticalGradient(listOf(Color(0xffffe9b2), Color(0xffd9a752)), d * .79f, d * .965f)
    val leaf = Path()
    val edge = Path()
    val cover = Path()
    val rays = Path()
    for (sign in listOf(-1f, 1f)) {
        fun x(a: Float) = c.x + a * sign * d
        leaf.apply {
            moveTo(x(0f), .941f*d)
            cubicTo(x(.074f),.802f*d, x(.228f),.845f*d, x(.359f),.786f*d)
            lineTo(x(.46f), .852f*d)
            cubicTo(x(.271f),.846f*d, x(.10f),.896f*d, x(0f),.941f*d)
            close()
        }
        edge.moveTo(x(0f),.956f*d)
        edge.cubicTo(x(.162f),.890f*d, x(.335f),.866f*d, x(.473f),.872f*d)
        cover.moveTo(x(0f),.985f*d)
        cover.cubicTo(x(.142f),.930f*d, x(.357f),.888f*d, x(.492f),.902f*d)
        for (i in -2..2) {
            val a = i * .32f
            val r = if (i == 0) .437f else if (abs(i) == 2) .411f else .395f
            rays.moveTo(x(.356f*cos(a)), c.y + d*.356f*sin(a))
            rays.lineTo(x(r*cos(a)), c.y + d*r*sin(a))
        }
    }
    onDrawBehind {
        if (d <= 0f) return@onDrawBehind
        drawCircle(lamp, d*.52f, c)
        val light = reveal()
        for (a in listOf(-48f,132f)) {
            val r = .316f*d
            drawArc(gold.copy(.64f * light), a, 96f, false, c - Offset(r,r), Size(2*r,2*r), style=Stroke(line,cap=StrokeCap.Round))
        }
        drawPath(rays, gold.copy(.94f * light), style=Stroke(line*1.46f,cap=StrokeCap.Round))
        drawPath(leaf, page)
        drawPath(edge, gold.copy(.80f), style=Stroke(line,cap=StrokeCap.Round))
        drawPath(cover, Color(0xff6ecbc1), style=Stroke(line*2.45f,cap=StrokeCap.Round))
    }
}
