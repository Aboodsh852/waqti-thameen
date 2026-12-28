package app.waqti.thameen

import androidx.compose.animation.core.*
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.*
import androidx.compose.material3.Icon
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.*
import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.inset
import androidx.compose.ui.semantics.*
import androidx.compose.ui.unit.*
import kotlin.math.*

@Composable
fun SkyCollection(compact: Boolean = false) {
    val s = lib
    val total = s.allMinutes
    val top = availableSky(total)
    val current = s.sky
    val glass = myGlass()
    var inspected by remember(current,top) { mutableIntStateOf(current) }
    Column(fill,Arrangement.spacedBy(12.dp)) {
        if (!compact) Section("سماء القراءة", ar(top+1) + " من ٤")
        if(compact) Box(fill.height(148.dp).clip(round).clockHorizon(inspected, .74f, .51f, true),Alignment.Center) {
            Canvas(Modifier.size(138.dp).orbitDial(inspected, { .37f }, { .75f })) {
                inset(0f,size.height*.135f) { hourglass(glass,.37f,0f,false) }
            }
        }
        skyRewards.indices.chunked(2).forEach { indices ->
            Row(fill, Arrangement.spacedBy(10.dp)) {
                for(i in indices) {
                    val open = i <= top
                    val sky = skyRewards[i]
                    val label = if(i == current) "مفعّلة" else if(open) "اخترها" else "بقي " + minutesWord(sky.minutes-total)
                    val shape=RoundedCornerShape(17.dp)
                    Column(Modifier.weight(1f).clip(shape)
                        .press { inspected=i; if(open) s.set("readingSky",i) }
                        .semantics(true) { selected = i == current; contentDescription = sky.name + "، " + label }
                        .clockHorizon(i,.58f,.49f,true)
                        .then(if (i == current) Modifier.border(2.dp,goldLeaf,shape) else if (i == inspected) Modifier.border(1.dp,P.link,shape) else Modifier)
                        .padding(12.dp)) {
                        Row(fill, Arrangement.End) {
                            val icon = if(i == current) I.Check else if (open) I.Spark else I.Lock
                            Box(Modifier.size(26.dp).background(Color.Black.copy(.29f),CircleShape),Alignment.Center) {
                                Icon(icon,null,Modifier.size(16.dp),P.honey)
                            }
                        }
                        Spacer(Modifier.height(if (compact) 6.dp else 18.dp))
                        Head(sky.name,17,Color.White,lines=2)
                        Txt(label,12,P.honey,lines=2)
                    }
                }
            }
        }
        if(inspected > top) {
            val target = skyRewards[inspected]
            Txt("تُفتح «" + target.name + "» بعد " + minutesWord(target.minutes) + " من القراءة. يظهر هنا شكلها لتعاينه.",14,P.muted)
        } else Txt("تُفتح المناظر بدقائق قراءتك، وتبقى الساعات التي اكتسبتها في خزانتك.",13,P.muted)
    }
}

/** A daily shortcut, never an implicit start. The reader can still adjust or flip the glass. */
@Composable
fun OrbitStrip(orbit: DailyOrbit, before: Boolean, selected: Boolean, onChoose: () -> Unit) {
    val mint = Color(0xffA5F2DF)
    Row(fill.heightIn(min=44.dp).clip(CircleShape).background(Color(0x64050F21))
        .then(if (before) Modifier.press(act=onChoose) else Modifier)
        .padding(start=13.dp,end=if(before)5.dp else 14.dp,top=4.dp,bottom=4.dp)
        .semantics(true) { contentDescription = "وِرد اليوم، " + ar(orbit.current) + " من " + minutesWord(orbit.duration) +
            if(before) "، ضبط " + minutesWord(orbit.session) else "، " + orbit.dayLabel },
        Arrangement.spacedBy(8.dp),Alignment.CenterVertically) {
        Icon(if(orbit.stars==4) I.CheckCircle else I.Goal,null,Modifier.size(18.dp),mint)
        Column(Modifier.weight(1f),Arrangement.spacedBy(5.dp)) {
            Txt(if(before) "وِرد اليوم  " + ar(orbit.credited) + " / " + ar(orbit.duration) + " د" else orbit.dayLabel,
                13,Color.White,true,lines=2,tall=1.25f)
            Canvas(fill.height(4.dp)) {
                val spacing=3.dp.toPx()
                val side = ((size.width-3*spacing)/4).coerceAtLeast(1f)
                repeat(4) { i ->
                    val end=size.width-i*(side+spacing)
                    val p=(orbit.fraction*4-i).coerceIn(0f,1f)
                    drawRoundRect(Color.White.copy(.21f), Offset(end-side,0f),Size(side,size.height), CornerRadius(size.height))
                    if(p>0)drawRoundRect(mint, Offset(end-side*p,0f),Size(side*p,size.height), CornerRadius(size.height))
                }
            }
        }
        if(before) Row(Modifier.background(if(selected) mint.copy(.19f) else Color.White.copy(.12f),CircleShape)
            .padding(horizontal=12.dp,vertical=7.dp),Arrangement.spacedBy(5.dp),Alignment.CenterVertically) {
            if(selected) Icon(I.Check,null,Modifier.size(15.dp),mint)
            Txt(if(selected) "ضُبطت المدة" else orbit.shortLabel,12,if(selected)mint else P.honey,true,lines=1)
        } else Txt(ar((orbit.fraction * 100).toInt()) + "٪",15,mint,true)
    }
}

/** A single line through seven reading days. Bright large stars are completed goals. */
@Composable
fun StarWeek(inJourney: Boolean = false) {
    val s = lib
    val n = nav
    val style = s.sky
    var pick by remember(s.day) { mutableIntStateOf(6) }
    val dates=(6L downTo 0L).map { s.day.minusDays(it) }
    val amounts=dates.map { s.minutesOn(it).coerceIn(0,1440) }
    val target=s.goal
    val chosen=dates[pick]
    val names=listOf("الاثنين","الثلاثاء","الأربعاء","الخميس","الجمعة","السبت","الأحد")
    Column(fill.clip(RoundedCornerShape(24.dp)).clockHorizon(style,.83f,.64f,true,allWords,null).padding(horizontal=13.dp,vertical=14.dp),
        Arrangement.spacedBy(8.dp)) {
        Row(fill.then(if(inJourney) Modifier else Modifier.press { n.open("journey") }).padding(horizontal=4.dp),verticalAlignment=Alignment.CenterVertically) {
            Head("نجوم أسبوعك",20,Color.White,Modifier.weight(1f))
            Txt(hours(s.week),13,P.honey,true)
            if(!inJourney) Icon(I.ChevronLeft,null,Modifier.size(19.dp),P.honey)
        }
        Box(fill) {
            Canvas(fill.height(56.dp)) {
                val cell=size.width/7
                fun point(i:Int):Offset {
                    val q=(amounts[i].toFloat()/target).coerceIn(0f,1f)
                    val k=if(layoutDirection==LayoutDirection.Rtl)6-i else i
                    return Offset((k+.5f)*cell,size.height*(.76f-.49f*q))
                }
                val gold=Color(0xffffda88)
                val path=Path()
                for(i in 0..6){
                    val p=point(i)
                    if(i==0)path.moveTo(p.x,p.y)
                    else {
                        val prev=point(i-1)
                        val mid=(p.x+prev.x)/2
                        path.cubicTo(mid,prev.y,mid,p.y,p.x,p.y)
                    }
                }
                drawPath(path, gold.copy(.61f),style=androidx.compose.ui.graphics.drawscope.Stroke(1.25.dp.toPx()))
                for(i in 0..6){
                    val p=point(i)
                    val r=(if(amounts[i]>=target)8 else 5).dp.toPx()
                    drawCircle(skies[style].top,r*1.15f,p)
                    if(amounts[i]>0) {
                        drawCircle(Brush.radialGradient(listOf(gold.copy(.8f),Color.Transparent),p,2.5f*r),2.5f*r,p)
                        drawPath(star8(p,r),if(amounts[i]>=target)gold else Color.White)
                    } else drawCircle(Color.White.copy(.76f),r*.65f,p,style=androidx.compose.ui.graphics.drawscope.Stroke(1.dp.toPx()))
                    if(i==pick)drawCircle(P.honey,12.dp.toPx(),p,style=androidx.compose.ui.graphics.drawscope.Stroke(1.dp.toPx()))
                }
            }
            Row(fill) {
                dates.forEachIndexed { i, day ->
                    val label=if(i==6) "اليوم" else names[day.dayOfWeek.value-1]
                    Column(Modifier.weight(1f).press { pick=i }.semantics(true) {
                        selected = i==pick
                        contentDescription=label+"، "+minutesWord(amounts[i])
                    },horizontalAlignment=Alignment.CenterHorizontally) {
                        Spacer(Modifier.height(58.dp))
                        Txt(label,11,if(i==pick)P.honey else Color.White.copy(.84f),i==pick,lines=1)
                    }
                }
            }
        }
        Row(fill.background(Color(0x74041022),RoundedCornerShape(13.dp)).padding(horizontal=11.dp,vertical=8.dp),verticalAlignment=Alignment.CenterVertically) {
            Txt((if(pick==6) "اليوم" else names[chosen.dayOfWeek.value-1]+" "+ar(chosen.dayOfMonth))+"  ·  "+
                (if(amounts[pick]>0) minutesWord(amounts[pick]) else if(s.pagesOn(chosen)>0) "أقل من دقيقة" else "لا قراءة مسجّلة"),13,Color.White,mod=Modifier.weight(1f))
            if(s.pagesOn(chosen)>0) Txt(pagesWord(s.pagesOn(chosen)),13,P.honey)
            else if(amounts[pick]>=target) Icon(I.CheckCircle,null,Modifier.size(17.dp),P.honey)
        }
        val before=(7L..13L).sumOf { s.minutesOn(s.day.minusDays(it)) }
        if(before>0) Txt(when {
            s.week>before -> "أكثر من الأسبوع الذي قبله بـ" + (s.week-before).let { if(it<60) minutesWord(it).bent() else roughly(it) }
            s.week==before -> "مثل الأسبوع الذي قبله تمامًا"
            else -> "الأسبوع الذي قبله: " + hours(before)
        },12,Color.White.copy(.82f),mod=Modifier.padding(horizontal=4.dp))
    }
}
