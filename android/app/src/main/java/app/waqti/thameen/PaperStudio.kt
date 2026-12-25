package app.waqti.thameen

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.*
import androidx.compose.ui.draw.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.style.*
import androidx.compose.ui.unit.*

private val defaults = linkedMapOf("paper" to 1, "type" to 0, "size" to 21, "tall" to 20, "side" to 24, "even" to 1)
private fun Library.currentPaper() = defaults.mapValues { (k, v) -> int(k, v) }
private val presets = listOf(
    "كلاسيكي" to listOf(1, 0, 21, 20, 24, 1),
    "مسائي" to listOf(3, 1, 22, 19, 22, 0),
    "خط كبير" to listOf(0, 0, 29, 18, 16, 0),
    "دراسة" to listOf(2, 3, 18, 18, 17, 1)
)
fun paperValues(values: List<Int>): Map<String, Int>? {
    val bounds = listOf(0..4,0..3,15..40,15..26,12..44,0..1)
    if (values.size != bounds.size || values.indices.any { values[it] !in bounds[it] }) return null
    return defaults.keys.zip(values).toMap()
}

@Composable
fun PaperPreview(page: ShPage?) {
    val s = lib
    val p = papers[s.int("paper", 1).coerceIn(papers.indices)]
    val sample = remember(page) {
        val body = page?.paras.orEmpty().filterNot { it.head || it.foot }
        body.firstOrNull { it.text.length >= 66 }?.text ?: body.firstOrNull()?.text ?: "اختر ما يريح عينك، وتابع القراءة."
    }
    val face = s.int("type")
    val z = s.int("size",21).coerceIn(15,40) + if (face == 2) 3 else 0
    val h = z * s.int("tall", 20).coerceIn(15,26) / 10f
    val r = RoundedCornerShape(18.dp)
    Column(fill.clip(r).background(p.bg).border(1.dp, p.dim.copy(.28f), r)
        .padding(horizontal = s.int("side",24).coerceIn(12,44).dp, vertical = 13.dp), Arrangement.spacedBy(6.dp)) {
        Row(fill, Arrangement.spacedBy(11.dp), Alignment.CenterVertically) {
            HorizontalDivider(Modifier.weight(1f), color = p.dim.copy(.32f))
            Txt("معاينة", 12, p.dim, true)
            HorizontalDivider(Modifier.weight(1f), color = p.dim.copy(.32f))
        }
        Text(sample, color = p.fg, fontFamily = faceOf(face), fontSize = z.sp, lineHeight = h.sp,
            textAlign = if (s.int("even",1) == 1) TextAlign.Justify else TextAlign.Start,
            maxLines = if (z > 27) 2 else 3, overflow = TextOverflow.Clip)
    }
}

@Composable
fun PaperChoices() {
    val s = lib
    val active = s.currentPaper()
    Column(fill, Arrangement.spacedBy(10.dp)) {
        presets.chunked(2).forEach { pair ->
            Row(fill, Arrangement.spacedBy(10.dp)) {
                pair.forEach { (name, list) ->
                    val v = paperValues(list)!!
                    val on = active == v
                    val p = papers[list[0]]
                    val cut = RoundedCornerShape(17.dp)
                    Row(Modifier.weight(1f).heightIn(min = 56.dp).press { s.applyPaper(v) }.semantics { selected = on }
                        .background(p.bg,cut).border(if (on) 2.dp else 1.dp,if (on) P.gold else p.dim.copy(.32f),cut)
                        .padding(horizontal = 13.dp, vertical = 9.dp), Arrangement.spacedBy(7.dp), Alignment.CenterVertically) {
                        Txt("أب", if (name == "خط كبير") 23 else 20, p.fg, font = faceOf(list[1]), mod = Modifier.width(31.dp), center = true)
                        Txt(name, 14, p.fg, true, Modifier.weight(1f))
                        if (on) Icon(I.CheckCircle,null, Modifier.size(17.dp), p.lead)
                    }
                }
            }
        }
    }
}

@Composable
fun ReadingShortcuts(pdf: Boolean) {
    val s = lib
    val tone = s.int("paper",1).coerceIn(papers.indices)
    val night = papers[tone].dark
    val size = s.int("size",21).coerceIn(15,40)
    val ruler = s.int("ruler") == 1
    Row(fill.background(P.soft, RoundedCornerShape(19.dp)).padding(horizontal = 9.dp, vertical = 7.dp), Arrangement.SpaceBetween, Alignment.CenterVertically) {
        if (!pdf) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Round(I.Remove,"تصغير الخط",P.link,P.bg,42) { s.set("size",(size-1).coerceAtLeast(15)) }
                Head(ar(size),18,P.ink,Modifier.width(39.dp),center = true)
                Round(I.Add,"تكبير الخط",P.link,P.bg,42) { s.set("size",(size+1).coerceAtMost(40)) }
            }
        }
        val saved = s.int("dayPaper",1).coerceIn(0,2)
        val options = if (pdf) listOf("ليلي" to I.Moon, "مسطرة" to I.Ruler) else listOf("ليلي" to I.Moon, "تركيز" to I.Ruler)
        options.forEachIndexed { i, (name, icon) ->
            val active = if (i == 0) night else ruler
            val tint = if (active) Color.White else P.link
            Row(Modifier.press {
                if (i == 1) s.set("ruler", if (ruler) 0 else 1)
                else if (night) s.set("paper", saved)
                else s.applyPaper(mapOf("dayPaper" to tone, "paper" to 3))
            }.semantics { selected = active }.background(if (active) P.teal else Color.Transparent, CircleShape)
                .padding(horizontal = 9.dp, vertical = 10.dp), Arrangement.spacedBy(5.dp), Alignment.CenterVertically) {
                Icon(icon,null,Modifier.size(17.dp),tint)
                Txt(name,13,tint,true,lines = 1)
            }
        }
    }
}

@Composable
fun PaperMemory() {
    val s = lib
    val saved = paperValues(s.str("myPaper").split(",").mapNotNull { it.toIntOrNull() })
    val live = s.currentPaper()
    Row(fill, Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
        if (saved != null && saved != live) Big("مظهري", I.Undo, Modifier.weight(1f), 1) { s.applyPaper(saved) }
        Big(if (saved == live) "مظهري محفوظ" else if (saved != null) "تحديث مظهري" else "احفظ مظهري",
            if (saved == live) I.Check else I.Save, Modifier.weight(1.27f), 1, enabled = live != saved) {
            s.set("myPaper", live.values.joinToString(","))
        }
    }
}
