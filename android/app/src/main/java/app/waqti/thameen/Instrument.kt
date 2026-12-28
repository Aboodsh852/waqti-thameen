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
