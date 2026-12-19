package app.waqti.thameen

import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.*
import androidx.compose.ui.unit.*
import kotlin.math.*

/** تُبنى التضاريس والتدريجات مرة لكل قياس. ما يتحرّك هو ضوء المؤشر. */
fun Modifier.skyDial(mid: Dp, height: Dp, reveal: () -> Float = { 1f }, progress: () -> Float) = drawWithCache {
    val c = Offset(size.width / 2, mid.toPx())
    val r = min(size.width * .424f, height.toPx() * .49f)
    val gold = Color(0xffffd683)
    val hair = .65.dp.toPx()
    val sky = Brush.verticalGradient(listOf(Color(0xff060f24), Color(0xff103753), Color(0xff086069), Color(0xff081c30)), 0f, size.height * .94f)
    val halo = Brush.radialGradient(listOf(Color(0xff30898b), Color(0x50179b9e), Color.Transparent), c, r * 1.56f)
    val random = java.util.Random(473)
    val stars = List(128) { Offset(random.nextFloat()*size.width, random.nextFloat()*size.height*.79f) }
    val hills = List(5) { k ->
        val base = size.height * (.72f + .056f*k)
        Path().apply {
            moveTo(0f,size.height)
            for (i in 0..180) {
                val u = i / 180f
                val y = base + size.height * (.046f*sin(u*6+k*3f) - .16f*abs(u-.5f) + .008f*sin(u*19+k*4f) + .003f*sin(u*46+k) + random.nextFloat()*.002f)
                lineTo(size.width*u,y)
            }
            lineTo(size.width,size.height); close()
        }
    }
    fun polar(i: Float, q: Float): Offset {
        val a = i * PI.toFloat()/30
        return c + Offset(sin(a),-cos(a))*r*q
    }
    val ticks = Path().apply {
        for (i in 0..119) {
            val p = polar(i*.5f, if (i%10==0) .905f else if(i%2==0) .952f else .971f)
            val q = polar(i*.5f,.985f)
            moveTo(p.x,p.y); lineTo(q.x,q.y)
        }
    }
    val filigree = Path().apply {
        for (i in 0..360) {
            val p = polar(i/6f, .82f + .055f*cos(i*PI.toFloat()/15))
            if (i==0) moveTo(p.x,p.y) else lineTo(p.x,p.y)
        }
        close()
    }
    val bounds = Offset(c.x-r,c.y-r)
    val extent = Size(2*r,2*r)
    val shine = Brush.sweepGradient(listOf(gold,Color(0xffea9c43),gold,Color(0xfffff3ca),gold),c)
    onDrawBehind {
        drawRect(sky); drawRect(halo)
        stars.forEachIndexed { i, p ->
            if(i%19==0) drawPath(star8(p,2.7.dp.toPx()),gold.copy(.82f))
            else drawCircle(Color.White.copy(.19f + i%5*.1f),hair*(.6f + i%3*.38f),p)
        }
        hills.forEachIndexed { i,path ->
            drawPath(path,Color(0xff06162a).copy(.30f+i*.14f))
            drawPath(path,Color(0xff91cfba).copy(.19f-i*.04f), style=Stroke(hair))
        }
        val a = reveal().coerceIn(0f,1f)
        rotate((a-1)*36f,c) {
            drawCircle(gold.copy(.25f*a),r*1.055f,c,style=Stroke(hair))
            drawCircle(gold.copy(.58f*a),r,c,style=Stroke(hair))
            drawCircle(gold.copy(.22f*a),r*.896f,c,style=Stroke(hair))
            drawPath(ticks,gold.copy(.77f*a),style=Stroke(hair*1.25f))
            drawPath(filigree,gold.copy(.16f*a),style=Stroke(hair))
            rotate(15f,c) { drawPath(filigree,gold.copy(.16f*a),style=Stroke(hair)) }
            repeat(12) {
                val p = polar(it*5f,1.055f)
                val d = if(it%3==0) 5.dp.toPx() else 2.dp.toPx()
                drawCircle(Color(0xff103048).copy(a),d*1.32f,p)
                drawPath(star8(p,d),gold.copy(a))
                if(it%3==0) drawCircle(Color(0xff754423).copy(a),d*.38f,p)
            }
        }
        val f = progress().coerceIn(0f,1f)
        drawArc(shine,-90f,360*f,false,bounds,extent,a,Stroke(2.4.dp.toPx(),cap=StrokeCap.Round))
        val end = polar(f*60,1f)
        drawCircle(Brush.radialGradient(listOf(gold,Color.Transparent),end,17.dp.toPx()),17.dp.toPx(),end,alpha=a)
        drawCircle(Color(0xfffff7d9).copy(a),3.dp.toPx(),end)
    }
}
