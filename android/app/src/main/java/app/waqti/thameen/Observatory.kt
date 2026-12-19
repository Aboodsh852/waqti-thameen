package app.waqti.thameen

import androidx.compose.foundation.Canvas
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.*
import androidx.compose.ui.unit.dp
import kotlin.math.*

@Composable
fun HourDial(mod: Modifier, progress: Float) {
    Canvas(mod) {
        val w = size.width
        val h = size.height
        val unit = 1.dp.toPx()
        val x = w * .236f
        val y = h * .445f
        val c = Offset(x,y)
        val r = min(h * .378f, w * .27f)
        val gold = Color(0xFFEDC779)
        val palette = listOf(0xFF041E2A, 0xFF073941, 0xFF0D5357, 0xFF26868B, 0xFF2A7375, 0xFF13575E, 0xFF093C47).map { Color(it) }
        drawRect(Brush.verticalGradient(palette.take(3)))
        drawRect(Brush.radialGradient(listOf(palette[3].copy(.55f), Color.Transparent), c, r * 1.9f))
        val rng = kotlin.random.Random(742)
        repeat(96) { i ->
            val p = Offset(w * rng.nextFloat(), h * rng.nextFloat())
            val alpha = (.16f + .56f * rng.nextFloat())
            if (i % 16 == 0) drawPath(star8(p, unit * 2.4f), gold.copy(alpha))
            else drawCircle(Color.White.copy(alpha), (.35f + rng.nextFloat() * .55f) * unit, p)
        }
        for (scale in listOf(.79f, .92f, .97f, 1f, 1.34f, 1.38f, 1.72f)) {
            drawCircle(gold.copy(if (scale == 1f) .36f else .15f), r * scale, c, style = Stroke(.7f * unit))
        }
        for (i in 0..119) {
            val a = i * PI.toFloat() / 60
            val dir = Offset(cos(a), sin(a))
            val strong = i % 10 == 0
            drawLine(gold.copy(if (strong) .92f else .44f), c + dir * (r * .98f), c + dir * (r * (if (strong) 1.065f else 1.015f)), unit * .75f)
            if (strong && i != 0) drawPath(star8(c + dir * (r * 1.10f), unit * 2.25f), P.honey)
        }
        val part = progress.coerceIn(0f, 1f)
        val a = (-.5f - part * 2f) * PI.toFloat()
        val at = c + Offset(cos(a), sin(a)) * r
        drawArc(gold, -90f, -360f * part, false, c - Offset(r,r), Size(r*2,r*2), style = Stroke(1.4f*unit))
        drawCircle(Brush.radialGradient(listOf(gold, Color.Transparent), at, unit*12), 12*unit, at)
        drawPath(star8(at, 6*unit), Color(0xFFFFF0C2))
        // Three ridges cut from layers of coloured paper.
        for (layer in 0..2) {
            val path = Path()
            val off = .71f
            path.moveTo(0f, h)
            for (i in 0..120) {
                val u = i / 120f
                val wave = .041f * sin(u * 5f + 2.6f * layer) + .023f * cos(u * 13f + layer) + .009f * sin(u * 37f + layer * 4f)
                val py = h*(off + .057f*layer + wave + rng.nextFloat()*.007f)
                path.lineTo(w*u, py)
            }
            path.lineTo(w, h); path.close()
            drawPath(path, palette[4+layer].copy(.50f))
        }
    }
}
