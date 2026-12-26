package app.waqti.thameen

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.*
import androidx.compose.material3.Icon
import androidx.compose.runtime.*
import androidx.compose.ui.*
import androidx.compose.ui.draw.*
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.*
import androidx.compose.ui.semantics.*
import androidx.compose.ui.unit.*
import kotlin.math.*

/** Live sample entirely separate from the reading clock. Closing the sheet discards the draft. */
@Composable
fun ClockStudio(first: Int? = null, close: () -> Unit) {
    val s = lib
    val saved = s.chosenGlass
    var kind by remember(s.owner) { mutableIntStateOf(first ?: saved.kind) }
    var grain by remember(s.owner) { mutableIntStateOf(saved.sand) }
    var tab by remember { mutableIntStateOf(0) }
    val move = android.animation.ValueAnimator.areAnimatorsEnabled()
    var playing by remember { mutableStateOf(move) }
    val clock = glasses[kind].copy(sand = grain)
    val material = sands[grain]
    val owned = remember(s.data) { prizes.filter { s.owns(it.key) }.map { it.key }.toSet() }
    val shut = listOf(prize("g$kind"), prize("s$grain")).filter { it.key !in owned }
    val wideText = LocalDensity.current.fontScale > 1.25f
    val short = LocalConfiguration.current.screenHeightDp < 710
    Sheet("", close) {
        Row(fill, Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
            Head("الساعات والرمل", 21, mod = Modifier.weight(1f))
            Round(I.Close, "إغلاق دون تغيير", size = 44, act = close)
        }
        val time = seconds(playing && move)
        BoxWithConstraints(fill.clip(round).clockHorizon(s.sky,.81f,.73f,words = Rect(.24f,0f,.64f,1f),moon = Offset(.10f,.24f))) {
            val h = if (short) 160.dp else 204.dp
            val previewWidth = minOf(h*.65f,maxWidth*.43f)
            Row(fill.padding(horizontal=12.dp,vertical=6.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
                Canvas(Modifier.width(previewWidth).height(h)) {
                    val t = time.value
                    val cycle = (t + 5.4f) % 15.5f
                    if (cycle < 14f) hourglass(clock,cycle/14f,t,playing,glow=.53f)
                    else {
                        val p = ((cycle-14.25f)/1.12f).coerceIn(0f,1f)
                        turning(clock,180f * p*p*(3-2*p), .48f, size.width)
                    }
                }
                Column(Modifier.weight(1f), Arrangement.spacedBy(5.dp)) {
                    Txt("معاينة",12,P.honey,true)
                    Head(clock.name, if(short)18 else 21,Color.White)
                    Txt(material.name,14,Color.White)
                    if(move) Round(if(playing) I.Pause else I.PlayArrow,
                        if(playing) "إيقاف المعاينة" else "تشغيل المعاينة",Color.White,Color.White.copy(.14f),44) { playing = !playing }
                }
            }
        }
        Row(fill.background(P.soft, CircleShape).padding(4.dp), Arrangement.spacedBy(3.dp)) {
            listOf("الساعات","الرمل").forEachIndexed { i,label ->
                val current = tab==i
                Box(Modifier.weight(1f).heightIn(min=43.dp).press { tab=i }
                    .background(if(current) P.card else Color.Transparent,CircleShape)
                    .semantics { selected=current }.padding(vertical=6.dp),Alignment.Center) {
                    Txt(label,15, if(current)P.link else P.muted,current)
                }
            }
        }
        val columns = if (wideText) 2 else 3
        Column(fill,Arrangement.spacedBy(9.dp)) {
            (0..5).chunked(columns).forEach { row ->
                Row(fill,Arrangement.spacedBy(9.dp)) {
                    row.forEach { i ->
                        val isCase = tab==0
                        val model = casesByTime[i]
                        val item = sands[i]
                        val active = if(isCase) kind==model.kind else grain==item.id
                        val name = if(isCase) model.name else item.name
                        val locked = (if(isCase) "g${model.kind}" else "s${item.id}") !in owned
                        val border = if(active) P.link else P.line
                        Box(Modifier.weight(1f).heightIn(min=if(short) 88.dp else 104.dp)
                            .clip(RoundedCornerShape(18.dp))
                            .background(if(active) P.link.copy(.085f) else P.card)
                            .border(if(active) 1.7.dp else 1.dp,border,RoundedCornerShape(18.dp))
                            .press { if(isCase) kind=model.kind else grain=item.id }
                            .semantics(mergeDescendants=true) {
                                selected=active
                                stateDescription=if(locked) "للمعاينة، لم تفتح بعد" else "متاحة"
                            }.padding(6.dp),Alignment.Center) {
                            Column(horizontalAlignment=Alignment.CenterHorizontally,verticalArrangement=Arrangement.spacedBy(3.dp)) {
                                if(isCase) Canvas(Modifier.size(45.dp,if(short) 53.dp else 68.dp)) {
                                    hourglass(model.copy(sand=grain),.39f,0f,false,glow=-1f)
                                } else SandSwatch(item, if(short) 43 else 49)
                                Txt(name,13,if(active) P.link else P.ink,true,lines=2,center=true,tall=1.32f)
                            }
                            if(locked || active) Icon(if(locked) I.Lock else I.Check, null,
                                Modifier.align(Alignment.TopEnd).size(15.dp),if(locked)P.muted else P.link)
                        }
                    }
                }
            }
        }
        if (shut.isNotEmpty()) {
            shut.forEach { Road(it, s.feats) }
            Big("العودة إلى اختياري",kind=1) { kind=saved.kind;grain=saved.sand }
        } else {
            Big(if(clock==saved) "تمّ" else "اعتمد المظهر",I.Check) {
                if(clock==saved || s.dressClock(kind,grain)) close()
            }
        }
    }
}

/** الطريق إلى ساعة أو رمل: كم قرأ القارئ، وما العمل الذي بقي. */
@Composable
fun Road(p: Prize, f: Feats) {
    @Composable fun step(title: String, have: Int, need: Int, value: String) {
        Column(fill, Arrangement.spacedBy(6.dp)) {
            Row(fill, Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
                Icon(if (have >= need) I.CheckCircle else I.RadioButtonUnchecked, null, Modifier.size(17.dp), if (have >= need) P.gold else P.muted)
                Txt(title, 14, P.ink, mod = Modifier.weight(1f))
                Txt(value, 13, P.muted)
            }
            Meter(have.toFloat() / need, if (have >= need) P.gold else P.link)
        }
    }
    Tile(pad = 15, gap = 12) {
        Row(fill, Arrangement.spacedBy(8.dp), Alignment.CenterVertically) { Icon(I.Lock, null, Modifier.size(16.dp), P.amber); Head("الطريق إلى «${p.name}»", 16) }
        if (p.sand) step("وقت القراءة", f.minutes, p.amount, "${hours(minOf(f.minutes, p.amount))} من ${hours(p.amount)}")
        else step("حبّات القراءة", f.grains, p.amount, "${many(minOf(f.grains, p.amount))} من ${many(p.amount)}")
        if (p.times > 0) step(p.deed.said(p.times), p.done(f), p.times, "${ar(minOf(p.done(f), p.times))} من ${ar(p.times)}")
    }
}

@Composable
private fun SandSwatch(material: SandKind, diameter: Int) {
    Canvas(Modifier.size(diameter.dp)) {
        val r=size.minDimension/2
        val color=Color(material.color)
        val pale=Color(material.light)
        drawCircle(Brush.radialGradient(listOf(pale,color,Color(0xff061b28)),center-Offset(r*.32f,r*.32f),r*1.52f),r)
        repeat(77) { j ->
            val a=j*2.39996f
            val d=sqrt((j+.5f)/77)*r*.86f
            val p=center+Offset(cos(a)*d,sin(a)*d)
            drawCircle(if(j%4==0) Color.Black.copy(.12f) else pale.copy(.49f),r*(.014f+j%4*.009f),p)
        }
        drawCircle(pale.copy(.48f),r*.94f,style=Stroke(r*.029f))
    }
}
