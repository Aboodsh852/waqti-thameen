package app.waqti.thameen

import androidx.compose.animation.core.*
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.*
import androidx.compose.material3.Icon
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.Alignment
import androidx.compose.ui.draw.*
import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.*
import androidx.compose.ui.semantics.*
import androidx.compose.ui.unit.*
import kotlin.math.*

/** Colour stops and reward IDs are identical on iOS. Text always sits against the darker band. */
class SkyTones(top: Long, mid: Long, lit: Long, mist: Long, ink: Long, light: Long) {
    val top = Color(top)
    val mid = Color(mid)
    val lit = Color(lit)
    val mist = Color(mist)
    val ink = Color(ink)
    val light = Color(light)
}
val skies = listOf(
    SkyTones(0xff041124,0xff083951,0xff116C74,0xff59BEAE,0xff041628,0xffFFD584),
    SkyTones(0xff111A3B,0xff35527A,0xffB76658,0xffFFA764,0xff121F3A,0xffFFDC94),
    SkyTones(0xff180F2C,0xff572849,0xff983D57,0xffF88262,0xff200F28,0xffFFD084),
    SkyTones(0xff060F25,0xff123754,0xff195962,0xff49E5AC,0xff07172B,0xff9FFFF3)
)

private fun polarPoint(c: Offset, r: Float, portion: Float): Offset {
    val a = portion * (2f * PI.toFloat())
    return c + Offset(sin(a), -cos(a)) * r
}

/** The whole header carries words. */
val allWords = Rect(0f,0f,1f,1f)

/**
 * A mountainscape cut in five planes. All paths and brushes are cached while the clock ticks.
 * [words] is the part of the sky that carries writing, in fractions: a star beside an Arabic letter reads as one of its dots,
 * so no golden star falls there and the white ones fade. [moon] is where the moon stands, in fractions; null leaves it out.
 * The sun of the dawn rises from the horizon, unless [lowSun] is false: then it stands where the moon would, clear of the numbers below.
 */
fun Modifier.clockHorizon(style: Int, horizon: Float = .70f, glowAt: Float = .5f, miniature: Boolean = false, words: Rect = Rect.Zero, moon: Offset? = Offset.Unspecified, lowSun: Boolean = true) = clipToBounds().drawWithCache {
    val sky = skies[style]
    val w = size.width
    val h = size.height
    val unit = 1.dp.toPx()
    val short = min(w,h)
    val line = max(.56f, min(.8f * unit,short/175f))
    val center = Offset(w*glowAt,h*(horizon-.25f))
    val orb = if (moon != null && moon.isSpecified && (style != 1 || !lowSun)) Offset(moon.x*w,moon.y*h)
        else Offset(w * (if (glowAt < .43f) .475f else .135f),h * (horizon - if (style == 1) .043f else .101f))
    val sun = short * (if (style == 1) .068f else if (miniature) .071f else .038f)
    val radius = max(1f, short * .55f)
    fun disc(at: Offset, r: Float) = Path().apply { addOval(Rect(at, r)) }
    val crescent = Path.combine(PathOperation.Difference, disc(orb, sun), disc(orb + Offset(sun*.39f,-.32f*sun), sun*.95f))
    val bg = Brush.verticalGradient(0f to sky.top,.35f to sky.mid,horizon to sky.lit,1f to sky.ink)
    val halo = Brush.radialGradient(listOf(sky.mist.copy(.38f),Color.Transparent),center,radius)
    val sunGlow = Brush.radialGradient(listOf(sky.light.copy(.45f),sky.mist.copy(.18f),Color.Transparent),orb,radius*.63f)
    val rng = java.util.Random(742)
    val stars = List(if (miniature) 32 else 114) {Offset(rng.nextFloat()*w, rng.nextFloat()*h*horizon)}
    val written = Rect(words.left*w,words.top*h,words.right*w,words.bottom*h)
    val hills = List(5) { k ->
        Path().apply {
            moveTo(0f,h)
            for (i in 0..168) {
                val x = i/168f
                val scale = if (style == 1 || style == 3) 1.3f else .88f
                val ridge = scale * (.036f*sin(x*6.2f+2.75f*k+style) + .014f*cos(x*14+k*1.88f) -
                    .06f*abs(x-.5f) + .007f*sin(x*40+3*k) + .003f*sin(x*73+k))
                lineTo(x*w,h*(horizon+k*.055f+ridge +rng.nextFloat()*.003f))
            }
            lineTo(w,h);close()
        }
    }
    val veils = if(style!=3) emptyList() else List(34) { k ->
        Path().apply {
            for(i in 0..90) {
                val x=i/90f
                val y=.23f+.13f*sin(x*4+.6f+k*.013f)+.11f*cos(x*8.6f+.5f)+k*.005f + .14f*x
                if(i==0) moveTo(0f,h*y) else lineTo(w*x,h*y)
            }
        }
    }
    val silk = Brush.horizontalGradient(listOf(Color(0xff5DFEDA),Color(0xff71E6A6),Color(0xff37CDB3),Color(0xffA1A5FF)))
    val fade = Brush.verticalGradient(0f to Color.Transparent,.62f to sky.ink.copy(if (miniature) .01f else .27f),1f to sky.ink.copy(.8f))
    onDrawBehind {
        drawRect(bg)
        drawRect(halo)
        if(style==3) veils.forEachIndexed { k, path ->
            drawPath(path,silk,alpha=.01f + .085f*(k / 33f).pow(3),style=Stroke(max(2f,h*.011f)))
        }
        stars.forEachIndexed { i,p ->
            if(moon != null && (p-orb).getDistance() < sun*1.7f) Unit // no star inside the crescent
            else if(written.contains(p)) drawCircle(Color.White.copy(.07f+i%3*.035f),line*.6f,p)
            else if(i%23==0) drawPath(star8(p,line*3.5f),sky.light.copy(.8f))
            else drawCircle(Color.White.copy(.15f+i%6*.093f),line*(.65f+i%4*.34f),p)
        }
        if (moon != null) drawCircle(sunGlow,radius*.63f,orb)
        if (moon == null) Unit else if (style == 1) {
            drawCircle(Color(0xffffeabe),sun,orb)
            repeat(3) { j -> drawCircle(sky.light.copy(.3f-j*.08f),sun*(1.23f+j*.25f),orb,style=Stroke(line)) }
        } else {
            drawPath(crescent,sky.light)
            drawCircle(sky.light.copy(.23f),sun*1.53f,orb,style=Stroke(line))
        }
        hills.forEachIndexed { k,path ->
            drawPath(path,lerp(sky.mist,sky.ink,.37f+.153f*k))
            if (k < 4) drawPath(path,sky.light.copy(.29f-.07f*k),style=Stroke(line))
        }
        drawRect(fade)
    }
}

/** The inner hand marks the session. The four larger gems light up with today's reading. */
fun Modifier.orbitDial(style: Int, progress: () -> Float, daily: () -> Float, flare: () -> Float = { 1f }) = drawWithCache {
    val palette=skies[style]
    val c = Offset(size.width / 2, size.height / 2)
    val r = size.minDimension * .445f
    val hair = max(.55f,min(.85.dp.toPx(),r*.007f))
    val amber = Color(0xffF5CF87)
    val mint = if(style==0 || style==3) Color(0xff93F6DE) else Color(0xffffe5bb)
    fun pt(n: Int,q: Float) = polarPoint(c,r*q,n/120f)
    val strokes = Path().apply {
        repeat(60) { n ->
            val i = n*2
            val p=pt(i,if(i%10==0) .927f else .966f)
            val q=pt(i,.99f)
            moveTo(p.x,p.y);lineTo(q.x,q.y)
        }
    }
    val shine=Brush.sweepGradient(listOf(amber,Color(0xffe9a03d),Color(0xffffdc8e),Color(0xfffff1ce),amber),c)
    val shade=Brush.radialGradient(listOf(palette.mist.copy(.22f),palette.top.copy(.28f)),c,max(1f,r))
    onDrawBehind {
        if(r<1f)return@onDrawBehind
        drawCircle(shade,r,c)
        drawCircle(amber.copy(.6f),r,c,style=Stroke(hair))
        drawCircle(mint.copy(.26f),r*1.068f,c,style=Stroke(hair))
        drawPath(strokes,amber.copy(.48f),style=Stroke(hair*1.1f))
        val spent = daily().coerceIn(0f,1f)
        val dr = r*1.068f
        drawArc(mint.copy(.9f),-90f,spent*360,false,c-Offset(dr,dr),Size(2*dr,2*dr),style=Stroke(1.55f*hair,cap=StrokeCap.Round))
        repeat(4) { mark ->
            val i=mark*3
            val p=pt(i*10,1.068f)
            val complete=spent >= (if(i==0) 1f else i/12f)
            val g=min(r*.047f,7.dp.toPx())
            drawCircle(palette.ink,g*1.22f,p)
            if(complete) drawCircle(Brush.radialGradient(listOf(mint.copy(.37f),Color.Transparent),p,3*g),3*g,p)
            drawCircle(if(complete) mint else amber.copy(.55f),g*1.15f,p,style=Stroke(hair))
            drawPath(star8(p,g*.86f),if(complete) mint else amber.copy(.78f))
            drawCircle(if(complete) Color.White else palette.ink,g*.39f,p)
        }
        val v=progress().coerceIn(0f,1f)
        drawArc(shine,-90f,v*360,false,c-Offset(r,r),Size(2*r,2*r),style=Stroke(hair*3.4f,cap=StrokeCap.Round))
        val p=polarPoint(c,r,v)
        val q=min(13.dp.toPx(),r*.105f)
        drawCircle(Brush.radialGradient(listOf(amber,Color.Transparent),p,q),q,p)
        drawCircle(Color(0xfffff5dc),q*.19f,p)
        val f = flare().coerceIn(0f,1f)
        if (f < 1f) {
            val star=polarPoint(c,dr, floor(spent*4f)/4f)
            repeat(8) { i ->
                val point=polarPoint(star,(r * (.07f + .19f * f) * (if(i%2==0) 1f else .6f)),i/8f)
                drawCircle(amber.copy(1f-f),hair*1.7f,point)
            }
        }
    }
}
