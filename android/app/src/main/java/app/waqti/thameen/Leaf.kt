package app.waqti.thameen

import android.media.*
import androidx.compose.animation.core.*
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.gestures.*
import androidx.compose.foundation.layout.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.*
import androidx.compose.ui.graphics.layer.CompositingStrategy
import androidx.compose.ui.graphics.layer.GraphicsLayer
import androidx.compose.ui.graphics.layer.drawLayer
import androidx.compose.ui.input.pointer.*
import androidx.compose.ui.input.pointer.util.VelocityTracker
import androidx.compose.ui.platform.*
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.*
import androidx.compose.ui.text.font.*
import androidx.compose.ui.text.style.*
import androidx.compose.ui.unit.*
import kotlinx.coroutines.*
import kotlinx.coroutines.sync.*
import kotlin.math.*

/**
 * كتاب بورق يتقلّب: يُقسَّم نص الشاملة إلى صفحات بقياس شاشتك، وتُطوى الورقة تحت إصبعك وخلفها الصفحة التالية.
 */
private class Slice(val layout: TextLayoutResult, val from: Int, val to: Int, val para: Int, val y: Float) {
    val top = layout.getLineTop(from)
    val height = layout.getLineBottom(to - 1) - top
}

private class Leaf(val page: Int, val index: Int, val of: Int, val slices: List<Slice>, val rule: Float, val info: ShPage, val head: TextLayoutResult, val place: TextLayoutResult, val foot: TextLayoutResult, val crown: Unwan?)

/** العنوان المذهّب في صدر الكتاب، كما في أوائل المطبوعات القديمة. */
private class Unwan(val title: TextLayoutResult, val author: TextLayoutResult, val height: Float)

/** موضع داخل النص: صفحة الشاملة وفقرتها وحرفها. يبقى صحيحًا مهما تغيّر حجم الخط. */
data class Spot(val page: Int, val para: Int, val at: Int) : Comparable<Spot> {
    override fun compareTo(other: Spot) = compareValuesBy(this, other, Spot::page, Spot::para, Spot::at)
}

private class Look(val paper: Paper, val face: FontFamily, val size: Int, val tall: Float, val even: Boolean) {
    fun of(p: Para): TextStyle {
        val z = if (p.foot) size * .78f else if (p.head) size * 1.12f else size.toFloat()
        return TextStyle(
            color = if (p.foot) paper.dim else if (p.head) paper.lead else paper.fg, fontFamily = face, fontSize = z.sp, lineHeight = (z * tall).sp, fontWeight = if (p.head) FontWeight.Bold else FontWeight.Normal,
            textDirection = TextDirection.ContentOrRtl, textAlign = if (p.head) TextAlign.Center else if (even) TextAlign.Justify else TextAlign.Start, lineBreak = LineBreak.Paragraph
        )
    }
}

private fun paginate(m: TextMeasurer, info: ShPage, page: Int, title: String, count: Int, look: Look, width: Int, height: Int, gap: Float, crown: Unwan?): List<Leaf> {
    val small = TextStyle(color = look.paper.dim, fontFamily = Plex, fontSize = 12.sp)
    fun line(t: String, w: Int) = m.measure(t, small, TextOverflow.Ellipsis, maxLines = 1, constraints = Constraints(maxWidth = w.coerceAtLeast(1)), layoutDirection = LayoutDirection.Rtl, skipCache = true)
    val pages = ArrayList<Pair<List<Slice>, Float>>()
    var now = ArrayList<Slice>()
    var y = crown?.let { it.height + gap * 1.6f } ?: 0f
    var rule = -1f
    var foot = false
    fun turn() { if (now.isNotEmpty()) pages.add(now to rule); now = ArrayList(); y = 0f; rule = -1f }
    info.paras.forEachIndexed { k, p ->
        val l = m.measure(styled(p, look.paper), look.of(p), constraints = Constraints.fixedWidth(width), layoutDirection = LayoutDirection.Rtl, skipCache = true)
        if (p.foot && !foot) { foot = true; if (now.isNotEmpty() && y + gap * 4 + l.getLineBottom(0) < height) { rule = y + gap * .6f; y += gap * 1.6f } }
        if (p.head && y > 0 && y + l.size.height * 3f > height) turn()
        if (p.head) y += gap * .7f
        var from = 0
        while (from < l.lineCount) {
            val t = l.getLineTop(from)
            var to = from
            while (to < l.lineCount && y + l.getLineBottom(to) - t <= height) to++
            if (to == from) { if (now.isEmpty()) to = from + 1 else { turn(); continue } }
            if (!p.foot && to < l.lineCount) {
                if (from == 0 && to == 1 && now.isNotEmpty()) { turn(); continue }
                if (l.lineCount - to == 1 && to - from >= 3) to--
            }
            now.add(Slice(l, from, to, k, y))
            y += l.getLineBottom(to - 1) - t
            from = to
            if (from < l.lineCount) turn()
        }
        y += if (p.head) gap * 1.7f else gap
    }
    turn()
    if (pages.isEmpty()) pages.add(emptyList<Slice>() to -1f)
    val head = line(info.title.ifBlank { title }, (width * .68f).toInt())
    val place = line(info.place, (width * .30f).toInt())
    return pages.mapIndexed { i, (s, r) -> Leaf(page, i, pages.size, s, r, info, head, place, line(if (pages.size > 1) "${ar(page + 1)}  (${ar(i + 1)}/${ar(pages.size)})" else ar(page + 1), width), crown.takeIf { i == 0 }) }
}

/** صفحة الكتاب الطويلة تنقسم على أكثر من ورقة. هنا ما بقي من أوراقها بعد التي أمام القارئ. */
object Turned { var rest by mutableIntStateOf(0) }

/** نطاق المقتطف داخل الفقرة. إن أُخفي التشكيل بعد حفظه بحثنا عن نصه. */
fun rangeOf(q: org.json.JSONObject, text: String): IntRange? {
    val x = q.optString("x")
    val s = q.optInt("s", -1)
    val e = q.optInt("e", -1)
    if (s < 0) return text.indices
    if (e <= text.length && s < e && text.startsWith(x.take(12), s)) return s until e
    val bare = Shamela.bare(x)
    val at = text.indexOf(bare.take(60))
    return if (at >= 0) at until minOf(text.length, at + bare.length) else locate(x, text)
}

@Composable
fun PaperBook(
    b: Book, count: Int, start: Spot, jump: Int, paper: Paper, face: FontFamily, size: Int, tall: Float, side: Int, even: Boolean, frame: Boolean, marks: Boolean, bars: PaddingValues,
    load: suspend (Int) -> ShPage, moved: (Spot) -> Unit, turned: () -> Unit, centre: () -> Unit, k: Picking, touch: (ShPage, Int, Int) -> Boolean, before: () -> Boolean, end: () -> Unit, mark: String = "", target: Spot? = null
) {
    val s = lib
    val density = LocalDensity.current
    val m = rememberTextMeasurer(0)
    val look = remember(paper, face, size, tall, even) { Look(paper, face, size, tall, even) }
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val w = constraints.maxWidth
        val h = constraints.maxHeight
        val px = with(density) { 1.dp.toPx() }
        val edge = 9 * px                                   // سماكة الورق المتبقي على الحافة
        val margin = side * px
        val textW = (w - margin * 2 - edge).toInt().coerceAtLeast(80)
        val topY = with(density) { bars.calculateTopPadding().toPx() } + 40 * px
        val textH = (h - topY - with(density) { bars.calculateBottomPadding().toPx() } - 42 * px).toInt().coerceAtLeast(200)
        val shape = listOf<Any>(look, textW, textH, marks, frame)

        val crown = remember(shape) {
            val a = m.measure(b.short, TextStyle(color = Color(0xffF6E3AC), fontFamily = KsaX, fontSize = 25.sp, lineHeight = 38.sp, textAlign = TextAlign.Center), TextOverflow.Ellipsis, maxLines = 3, constraints = Constraints.fixedWidth((textW - 92 * px).toInt().coerceAtLeast(60)), layoutDirection = LayoutDirection.Rtl)
            val c = m.measure(b.author, TextStyle(color = Color.White.copy(.88f), fontFamily = Plex, fontSize = 13.sp, textAlign = TextAlign.Center), TextOverflow.Ellipsis, maxLines = 1, constraints = Constraints.fixedWidth((textW - 92 * px).toInt().coerceAtLeast(60)), layoutDirection = LayoutDirection.Rtl)
            Unwan(a, c, a.size.height + c.size.height + 40 * px)
        }

        var spot by remember { mutableStateOf(start) }
        val made = remember(shape) { mutableStateMapOf<Int, List<Leaf>>() }
        var problem by remember { mutableStateOf("") }
        var again by remember { mutableIntStateOf(0) }
        var sought0 by remember { mutableIntStateOf(-1) }
        val old = remember { jump }
        LaunchedEffect(jump) { if (jump >= 0 && jump != old) spot = Spot(jump % 1_000_000, 0, 0) }
        LaunchedEffect(spot.page, shape, again) {
            if (sought0 != spot.page) { problem = ""; sought0 = spot.page } // في إعادة المحاولة تبقى الرسالة حتى يصل النص
            made.keys.filter { abs(it - spot.page) > 2 }.forEach { made.remove(it) }
            for (p in listOf(spot.page, spot.page + 1, spot.page - 1, spot.page + 2)) if (p in 0 until count && p !in made) {
                try {
                    val info = load(p)
                    made[p] = withContext(Dispatchers.Default) { paginate(m, info, p, b.title, count, look, textW, textH, size * .50f * px, crown.takeIf { p == 0 && frame }) }
                    if (p == spot.page) problem = ""
                } catch (e: CancellationException) { throw e } catch (e: Exception) { if (p == spot.page) { problem = message(e); break } }
            }
        }
        // النص الذي جئت إليه: تُفتح الورقة التي هو فيها ويُظلَّل
        val lit = remember(mark, target, spot.page, shape) { java.util.IdentityHashMap<TextLayoutResult, IntRange?>() }
        fun glow(l: TextLayoutResult, page: Int, para: Int): IntRange? {
            if (mark.isBlank() || target != null && (page != target.page || target.para >= 0 && target.para != para)) return null
            if (lit.containsKey(l)) return lit[l]
            val text = l.layoutInput.text.text
            val range = if (target != null && text.startsWith(mark, target.at)) target.at until target.at + mark.length
                else printedMatch(text, normalize(mark)) ?: locate(mark, text)
            lit[l] = range
            return range
        }
        var sought by remember(mark, target, jump) { mutableStateOf(mark.isBlank() && target == null) }
        LaunchedEffect(mark, target, jump, spot.page, made[spot.page]) {
            if (sought) return@LaunchedEffect
            if (target != null && target.page != spot.page) return@LaunchedEffect
            val info = made[spot.page]?.firstOrNull()?.info ?: return@LaunchedEffect
            sought = true
            if (target != null && target.para in info.paras.indices) { spot = target; return@LaunchedEffect }
            info.paras.forEachIndexed { k, para -> if (!para.foot) locate(mark, para.text)?.let { r -> spot = Spot(spot.page, k, r.first); return@LaunchedEffect } }
        }
        fun leafAt(x: Spot): Leaf? = made[x.page]?.let { l -> if (x.at == Int.MAX_VALUE) l.last() else l.lastOrNull { f -> f.slices.firstOrNull()?.let { it.para < x.para || it.para == x.para && it.layout.getLineStart(it.from) <= x.at } ?: true } ?: l.first() }
        fun first(l: Leaf) = l.slices.firstOrNull()?.let { Spot(l.page, it.para, it.layout.getLineStart(it.from)) } ?: Spot(l.page, 0, 0)
        val leaf = leafAt(spot)
        LaunchedEffect(leaf) { Turned.rest = leaf?.let { it.of - it.index - 1 } ?: 0 }
        DisposableEffect(Unit) { onDispose { Turned.rest = 0 } }
        fun beside(step: Int): Spot? {
            // صفحة لم يصل نصها بعد: يُرجع منها إلى ما قبلها، ولا يُتجاوز ما لم يُقرأ
            val l = leaf ?: return if (step < 0 && spot.page > 0) Spot(spot.page - 1, 0, Int.MAX_VALUE) else null
            val all = made[l.page] ?: return null
            return when {
                l.index + step in all.indices -> first(all[l.index + step])
                step > 0 -> if (l.page + 1 < count) Spot(l.page + 1, 0, 0) else null
                else -> if (l.page > 0) Spot(l.page - 1, 0, Int.MAX_VALUE) else null
            }
        }
        val next = beside(1)
        val prev = beside(-1)
        LaunchedEffect(leaf) { leaf?.let { moved(first(it)) } }

        // ما يُرسم فوق الورق يُحفظ في لوح، فلا يُعاد رسم النص مع كل حركة إصبع
        val plates = plates()
        val kept = s.inked.filter { it.optString("b") == b.id }
        val keptKey = kept.joinToString { "${it.optInt("p")}/${it.optInt("q")}/${it.optInt("s")}/${it.optInt("e")}/${it.optInt("c")}/${it.optString("x").hashCode()}" }
        val flags = s.markers(b).toList()

        fun DrawScope.sheet(l: Leaf?) {
            ground(paper, edge, px, ((count - (l?.page ?: spot.page)) / count.toFloat()).coerceIn(0f, 1f))
            val left = margin + edge
            if (l == null) {
                if (problem.isEmpty()) for (k in 0..11) { val ww = textW * (if (k % 4 == 3) .55f else 1f - (k * 7 % 5) * .012f); drawRoundRect(paper.fg.copy(.10f), Offset(left + textW - ww, topY + k * 38 * px), Size(ww, 10 * px), CornerRadius(9 * px)) }
                return
            }
            drawText(l.head, topLeft = Offset(left + textW - l.head.size.width, topY - 28 * px))
            drawText(l.place, topLeft = Offset(left, topY - 28 * px))
            if (!frame) drawLine(paper.dim.copy(.28f), Offset(left, topY - 8 * px), Offset(left + textW, topY - 8 * px), px * .6f)
            else { // جدول الصفحة: خط ذهبي وآخر شعرة، كجداول المطبوعات القديمة
                val f = minOf(9f, side - 4f) * px
                val o = Offset(left - f, topY - 35 * px)
                val z = Size(textW + f * 2, textH + 35 * px + 7 * px)
                val gold = if (paper.dark) P.gold.copy(.55f) else Color(0xffB4893A).copy(.80f)
                drawRect(gold, o, z, style = Stroke(1.2f * px))
                drawRect(paper.lead.copy(.50f), o + Offset(2.6f * px, 2.6f * px), Size(z.width - 5.2f * px, z.height - 5.2f * px), style = Stroke(.5f * px))
                val by = topY - 8 * px
                drawLine(gold, Offset(o.x, by), Offset(o.x + z.width, by), px)
                drawLine(paper.lead.copy(.50f), Offset(o.x, by + 2.2f * px), Offset(o.x + z.width, by + 2.2f * px), .5f * px)
            }
            l.crown?.let { c -> unwan(c, left, topY + 4 * px, textW.toFloat(), px) }
            if (l.rule >= 0) drawLine(paper.dim.copy(.6f), Offset(left + textW - 110 * px, topY + l.rule), Offset(left + textW, topY + l.rule), px * .8f)
            val mine = kept.filter { it.optInt("p") == l.page }
            // أثر الحبر في الورق: ظل دقيق ملتصق بالحرف
            val ink = if (paper.dark) null else Shadow(paper.fg.copy(.30f), Offset(0f, .22f * px), .55f * px)
            l.slices.forEach { c ->
                if (frame && l.info.paras.getOrNull(c.para)?.head == true) heading(paper, left, topY + c.y - size * .20f * px, textW.toFloat(), c.height + size * .40f * px, px)
                clipRect(0f, topY + c.y - 3 * px, this.size.width, topY + c.y + c.height + 3 * px) {
                    translate(left, topY + c.y - c.top) {
                        layers(mine.filter { it.optInt("q") == c.para }, c.layout.layoutInput.text.text).forEach { (r, ink) -> drawPath(c.layout.getPathForRange(r.first, r.last + 1), inks[ink].copy(if (paper.dark) .28f else .42f)) }
                        glow(c.layout, l.page, c.para)?.let { r -> drawPath(c.layout.getPathForRange(r.first, r.last + 1), P.gold.copy(if (paper.dark) .30f else .34f)) }
                        drawText(c.layout, shadow = ink)
                    }
                }
            }
            drawText(l.foot, topLeft = Offset(left + (textW - l.foot.size.width) / 2f, topY + textH + 12 * px))
            if (frame) for (d in listOf(-1, 1)) { // رقم الصفحة بين شرطتين مستدقّتين
                val x0 = left + textW / 2f + d * (l.foot.size.width / 2f + 9 * px); val y = topY + textH + 12 * px + l.foot.size.height / 2f
                lozenge(Offset(x0, y), 2.4f * px, P.gold); drawLine(Brush.horizontalGradient(listOf(P.gold, P.gold.copy(0f)), x0, x0 + d * 30 * px), Offset(x0 + d * 4 * px, y), Offset(x0 + d * 30 * px, y), px)
            }
            if (flags.contains(l.page) && l.index == 0) { // شريط الفاصل القماشي
                val rx = this.size.width * .12f + edge
                drawPath(Path().apply { moveTo(rx, 0f); lineTo(rx + 17 * px, 0f); lineTo(rx + 17 * px, topY + 20 * px); lineTo(rx + 8.5f * px, topY + 11 * px); lineTo(rx, topY + 20 * px); close() }, Brush.horizontalGradient(listOf(Color(0xff8E1F2A), Color(0xffC23A45), Color(0xff8E1F2A)), rx, rx + 17 * px))
            }
        }

        fun hit(o: Offset): Triple<ShPage, Int, Int>? {
            val l = leaf ?: return null
            val y = o.y - topY
            val c = l.slices.firstOrNull { y >= it.y - 4 * px && y <= it.y + it.height + 4 * px } ?: return null
            return Triple(l.info, c.para, c.layout.getOffsetForPosition(Offset(o.x - margin - edge, y - c.y + c.top)))
        }
        /** أقرب حرف إلى الإصبع، ولو كانت بين سطرين أو خارج الهامش. */
        fun near(o: Offset): Triple<Slice, Int, Float>? {
            val y = o.y - topY
            val c = leaf?.slices?.minByOrNull { if (y < it.y) it.y - y else (y - it.y - it.height).coerceAtLeast(0f) } ?: return null
            val x = o.x - margin - edge
            val at = c.layout.getOffsetForPosition(Offset(x, (y - c.y).coerceIn(1f, (c.height - 1f).coerceAtLeast(1f)) + c.top))
            return Triple(c, at.coerceIn(c.layout.getLineStart(c.from), c.layout.getLineEnd(c.to - 1, true)), x)
        }
        fun grips(l: Leaf, p: Pick) = listOf(false to p.a, true to p.z).mapNotNull { (end, at) ->
            if (at.page != l.page) return@mapNotNull null
            val c = l.slices.firstOrNull { it.para == at.para && it.layout.getLineForOffset(if (end) (at.at - 1).coerceAtLeast(0) else at.at) in it.from until it.to } ?: return@mapNotNull null
            end to rim(c.layout, at.at, end).translate(margin + edge, topY + c.y - c.top)
        }
        fun DrawScope.chosen(l: Leaf) {
            val p = k.now ?: return
            l.slices.forEach { c -> p.within(l.page, c.para)?.let { r ->
                clipRect(0f, topY + c.y - 3 * px, this.size.width, topY + c.y + c.height + 3 * px) {
                    translate(margin + edge, topY + c.y - c.top) { drawPath(c.layout.getPathForRange(r.first, r.last + 1), pickInk.copy(if (paper.dark) .40f else .26f)) }
                }
            } }
            grips(l, p).forEach { (_, r) -> grip(r, Offset.Zero, px) }
        }
        // جملة لم تتم في هذه الورقة: يمتد التحديد إلى التي بعدها
        val picked = if (k.busy) null else k.now
        val rest = if (picked == null || leaf == null || picked.z.page != leaf.page) null else next?.let { n -> leafAt(n)?.let { t -> t.slices.firstOrNull { !t.info.paras[it.para].foot }?.let { c -> Triple(n, t, c) } } }
        val last = leaf?.slices?.lastOrNull { leaf.info.paras.getOrNull(it.para)?.foot != true }
        val far = rest != null && last != null && picked!!.z.para == last.para && last.layout.getLineForOffset((picked.z.at - 1).coerceAtLeast(0)) >= last.to - 2
        SideEffect {
            k.far = far
            k.next = { rest?.let { (n, t, c) -> k.extend(t.info, t.page, c.para, c.layout.getLineStart(c.from), c.layout.getLineEnd(c.to - 1, true)); spot = n } }
        }
        val label = remember(leaf) { leaf?.slices?.joinToString(" ") { c -> c.layout.layoutInput.text.text.substring(c.layout.getLineStart(c.from), c.layout.getLineEnd(c.to - 1)) } ?: "تُجلب الصفحة" }
        val around = mapOf(0 to leaf, 1 to next?.let { leafAt(it) }, -1 to prev?.let { leafAt(it) })
        Flip(
            paper, px, label, next != null, prev != null, { d -> (if (d > 0) next else prev)?.let { spot = it } }, turned, centre, { if (k.now != null) { if (k.dismiss()) centre(); true } else before() },
            { if (leaf != null && leaf.page == count - 1) end() }, // «آخر صفحة» لآخر صفحة وحدها، لا لصفحة تأخر وصولها
            { o -> o.x > w * .10f && o.x < w * .90f && hit(o)?.let { k.low = o.y > h * .58f; touch(it.first, it.second, it.third) } == true },
            { o -> hit(o)?.let { k.low = o.y > h * .58f; k.begin(it.first, leaf!!.page, it.second, it.third) } },
            grab = { o ->
                val p = k.now
                val held = if (p == null || leaf == null) null else grips(leaf, p).map { it to (o - Offset(it.second.left, it.second.bottom + 8 * px)).getDistance() }.filter { it.second < 30 * px }.minByOrNull { it.second }?.first
                held?.let { (end, r) -> k.hold(end, Offset(r.left, (r.top + r.bottom) / 2) - o) }
                held != null
            },
            drag = { o ->
                k.low = o.y > h * .58f
                if (k.held) near(k.aim(o))?.let { (c, at, x) -> k.pull(leaf!!.info, leaf.page, c.para, settle(c.layout, at, x, 9 * px)) }
                else near(o)?.let { (c, at, _) -> k.reach(leaf!!.info, leaf.page, c.para, at) }
            },
            drop = { k.drop() }
        ) { step, show ->
            val l = around[step]
            if (l != null || show) with(plates) { plate(listOf(l ?: "blank", paper, keptKey, l != null && l.page in flags, mark, target), show) { sheet(l) } }
            if (show && step == 0 && l != null) chosen(l)
        }
        if (leaf == null) Box(Modifier.fillMaxSize().padding(horizontal = 40.dp, vertical = 84.dp), if (problem.isEmpty()) androidx.compose.ui.Alignment.BottomCenter else androidx.compose.ui.Alignment.Center) {
            if (problem.isEmpty()) key(spot.page) { SlowNote("تُجلب الصفحة", paper.dim) } else Lost(problem, paper.fg, paper.dim) { again++ }
        }
    }
}

/** ألواح مرسومة سلفًا على معالج الرسوم: الصفحة الحالية وجارتاها. */
private class Plates(private val layers: List<GraphicsLayer>) {
    private val keys = arrayOfNulls<Any>(layers.size)
    private val used = LongArray(layers.size)
    private var clock = 0L
    fun DrawScope.plate(key: Any, show: Boolean, block: DrawScope.() -> Unit) {
        if (!drawContext.canvas.nativeCanvas.isHardwareAccelerated) { if (show) block(); return }
        var i = keys.indexOfFirst { it == key }
        if (i < 0) {
            i = used.indices.minByOrNull { used[it] } ?: 0
            keys[i] = key
            layers[i].compositingStrategy = CompositingStrategy.Offscreen
            layers[i].record { block() }
        }
        used[i] = ++clock
        if (show) drawLayer(layers[i])
    }
}

@Composable
private fun plates(): Plates {
    val a = rememberGraphicsLayer(); val b = rememberGraphicsLayer(); val c = rememberGraphicsLayer(); val d = rememberGraphicsLayer()
    return remember { Plates(listOf(a, b, c, d)) }
}

/** الورق نفسه: لونه وأليافه، وانحناؤه نحو الكعب يمينًا، والورق الباقي حافةً على اليسار. */
private fun DrawScope.ground(paper: Paper, edge: Float, px: Float, rest: Float) {
    drawRect(paper.bg)
    drawRect(Grain.paper, alpha = if (paper.dark) .35f else 1f)
    drawRect(Grain.fibre, alpha = if (paper.dark) .30f else 1f)
    val shade = if (paper.dark) 2.4f else 1f
    // الأطراف أعتق قليلًا من الوسط
    drawRect(Brush.radialGradient(0f to Color.Transparent, .62f to Color.Transparent, 1f to (if (paper.dark) Color.Black else Color(0xff6B4A16)).copy(.06f * shade), center = center, radius = hypot(size.width, size.height) * .56f))
    drawRect(Brush.horizontalGradient(0f to Color.Transparent, .72f to Color.Transparent, .86f to Color.White.copy(if (paper.dark) .02f else .20f), .95f to Color.Black.copy(if (paper.dark) .22f else .055f), 1f to Color.Black.copy(if (paper.dark) .50f else .22f)))
    val stack = edge * (.25f + .75f * rest)
    val ink = if (paper.dark) Color.White else Color.Black
    drawRect(Brush.horizontalGradient(listOf(ink.copy(.10f), ink.copy(.03f)), 0f, stack), size = Size(stack, size.height))
    var x = 0f
    while (x < stack) { drawLine(ink.copy(.11f), Offset(x, 0f), Offset(x, size.height), px * .5f); x += px * 1.5f }
    drawRect(Brush.horizontalGradient(listOf(ink.copy(.13f), Color.Transparent), stack, stack + 7 * px), Offset(stack, 0f), Size(7 * px, size.height))
}

private fun DrawScope.lozenge(c: Offset, r: Float, color: Color) = drawPath(Path().apply { moveTo(c.x, c.y - r); lineTo(c.x + r, c.y); lineTo(c.x, c.y + r); lineTo(c.x - r, c.y); close() }, color)

/** صدر الكتاب: لوح فيروزي بإطار مذهّب مزدوج، ونجمة ثمانية في كل طرف. */
private fun DrawScope.unwan(u: Unwan, left: Float, top: Float, w: Float, px: Float) {
    val o = Offset(left, top)
    val z = Size(w, u.height)
    drawRect(Brush.verticalGradient(listOf(Color(0xff0E6871), Color(0xff0A4E56)), top, top + u.height), o, z)
    drawRect(Grain.weave, o, z)
    val gilt = Brush.linearGradient(listOf(Color(0xffFFF0C4), Color(0xffD9AE45), Color(0xffFBE7AE), Color(0xffC2923A)), o, Offset(left + w, top + u.height))
    drawRect(gilt, o, z, style = Stroke(2.2f * px))
    drawRect(gilt, o + Offset(5 * px, 5 * px), Size(w - 10 * px, u.height - 10 * px), style = Stroke(.8f * px))
    for (x in listOf(left + 27 * px, left + w - 27 * px)) { val c = Offset(x, top + u.height / 2); drawPath(star8(c, 12 * px), gilt, style = Stroke(px)); drawPath(star8(c, 6.5f * px), gilt) }
    drawText(u.title, topLeft = Offset(left + (w - u.title.size.width) / 2, top + 18 * px))
    drawText(u.author, topLeft = Offset(left + (w - u.author.size.width) / 2, top + 20 * px + u.title.size.height))
}

/** ترويسة الباب: شريط خفيف بين خطين ذهبيين وفي طرفيه معيّنان. */
private fun DrawScope.heading(paper: Paper, left: Float, top: Float, w: Float, h: Float, px: Float) {
    drawRect(paper.lead.copy(if (paper.dark) .12f else .065f), Offset(left, top), Size(w, h))
    for (y in listOf(top, top + h)) drawLine(P.gold.copy(.85f), Offset(left, y), Offset(left + w, y), .9f * px)
    for (x in listOf(left, left + w)) lozenge(Offset(x, top + h / 2), 3.6f * px, P.gold)
}

/** ورقة تُقلب بالإصبع أو باللمس على طرفيها. [draw] يرسم الحالية (٠) أو التالية (١) أو السابقة (-١)، أو يُعدّها سلفًا بلا رسم. */
@Composable
private fun Flip(
    paper: Paper, px: Float, label: String, canNext: Boolean, canPrev: Boolean, step: (Int) -> Unit, turned: () -> Unit, centre: () -> Unit, before: () -> Boolean, end: () -> Unit,
    touch: (Offset) -> Boolean = { false }, hold: ((Offset) -> Unit)? = null, pinch: (() -> Unit)? = null, grab: (Offset) -> Boolean = { false }, drag: (Offset) -> Unit = {}, drop: () -> Unit = {}, draw: DrawScope.(Int, Boolean) -> Unit
) {
    val s = lib
    val ctx = LocalContext.current
    val view = LocalView.current
    val scope = rememberCoroutineScope()
    var dir by remember { mutableIntStateOf(0) }
    val pull = remember { Animatable(0f) }              // ٠ مسطّحة، ١ انقلبت كلها
    var lift by remember { mutableFloatStateOf(0f) }    // ميل الطيّة: سالب من أعلى وموجب من أسفل
    val rustle = remember { Rustle(ctx) }
    DisposableEffect(Unit) { onDispose { rustle.close() } }
    val nextNow by rememberUpdatedState(canNext)
    val prevNow by rememberUpdatedState(canPrev)
    val stepNow by rememberUpdatedState(step)
    val turnedNow by rememberUpdatedState(turned)
    val centreNow by rememberUpdatedState(centre)
    val beforeNow by rememberUpdatedState(before)
    val endNow by rememberUpdatedState(end)
    val touchNow by rememberUpdatedState(touch)
    val holdNow by rememberUpdatedState(hold)
    val pinchNow by rememberUpdatedState(pinch)
    val grabNow by rememberUpdatedState(grab)
    val dragNow by rememberUpdatedState(drag)
    val dropNow by rememberUpdatedState(drop)
    fun settle(done: Boolean, speed: Float = 0f) {
        scope.launch {
            val d = dir
            val to = if (d > 0) (if (done) 1f else 0f) else (if (done) 0f else 1f)
            if (done && s.int("rustle", 1) == 1) rustle.play()
            pull.animateTo(to, if (done) tween((560 * abs(to - pull.value)).toInt().coerceIn(180, 560), easing = CubicBezierEasing(.3f, .1f, .25f, 1f)) else spring(stiffness = 260f), speed)
            if (done) { stepNow(d); turnedNow() }
            dir = 0
        }
    }
    fun go(step: Int, low: Boolean = true) {
        if (dir != 0) return
        if (step > 0 && !nextNow) { endNow(); return }
        if (step < 0 && !prevNow) return
        lift = if (low) .6f else -.6f
        dir = step
        scope.launch { pull.snapTo(if (step > 0) 0f else 1f); settle(true) }
    }
    DisposableEffect(Unit) { Keys.leaf = { go(it) }; onDispose { Keys.leaf = null } }
    Canvas(Modifier.fillMaxSize().semantics {
        contentDescription = label
        customActions = listOf(CustomAccessibilityAction("الصفحة التالية") { go(1); true }, CustomAccessibilityAction("الصفحة السابقة") { go(-1); true }, CustomAccessibilityAction("أدوات القراءة") { centreNow(); true })
    }.pointerInput(Unit) {
        awaitEachGesture {
            val d = awaitFirstDown()
            if (dir == 0 && grabNow(d.position)) { // الإصبع على مقبض التحديد: لا تنقلب الورقة
                d.consume()
                var moved = false
                try {
                    while (true) {
                        val c = awaitPointerEvent().changes.firstOrNull { it.id == d.id } ?: break
                        c.consume(); if (!c.pressed) break
                        if ((c.position - d.position).getDistance() > viewConfiguration.touchSlop) moved = true
                        if (moved) dragNow(c.position)
                    }
                } finally { dropNow() }
                if (!moved) beforeNow() // لمسة على المقبض بلا سحب كاللمسة على الصفحة
                return@awaitEachGesture
            }
            val w = size.width.toFloat(); val h = size.height.toFloat()
            var long = false
            var moving = 0
            val tracker = VelocityTracker()
            val begun = d.uptimeMillis
            try { while (true) {
                val e = if (moving == 0 && !long) withTimeoutOrNull((430 - (currentEvent.changes.first().uptimeMillis - begun)).coerceAtLeast(1)) { awaitPointerEvent() } else awaitPointerEvent()
                if (e == null) { long = true; holdNow?.let { view.performHapticFeedback(android.view.HapticFeedbackConstants.LONG_PRESS); it(d.position) }; continue }
                if (moving == 0 && pinchNow != null && e.changes.count { it.pressed } > 1) { pinchNow?.invoke(); break }
                val c = e.changes.firstOrNull { it.id == d.id } ?: break
                tracker.addPosition(c.uptimeMillis, c.position)
                if (long && holdNow != null) { c.consume(); if (c.pressed) dragNow(c.position) }
                val dx = c.position.x - d.position.x
                if (!long && moving == 0 && abs(dx) > viewConfiguration.touchSlop && dir == 0) {
                    val want = if (dx > 0) 1 else -1
                    if (if (want > 0) nextNow else prevNow) { moving = want; dir = want; lift = ((d.position.y / h) - .5f).let { if (it < -.1f) -.75f else if (it > .1f) .75f else .25f } }
                }
                if (moving != 0) {
                    c.consume()
                    val part = (abs(dx) / (w * .92f)).coerceIn(0f, 1f)
                    scope.launch { pull.snapTo(if (moving > 0) part else 1f - part) }
                }
                if (!c.pressed) {
                    if (moving != 0) {
                        val v = tracker.calculateVelocity().x * moving
                        settle(abs(dx) > w * .28f && v > -300 || v > 700)
                    } else if (!long && c.uptimeMillis - begun < 430 && (c.position - d.position).getDistance() < viewConfiguration.touchSlop * 2) {
                        val x = d.position.x
                        val low = d.position.y > h * .35f
                        if (beforeNow()) Unit
                        else if (touchNow(d.position)) Unit
                        else if (x < w * .24f) go(1, low) else if (x > w * .76f) go(-1, low) else centreNow()
                    }
                    break
                }
            } } finally { if (long) dropNow() }
        }
    }) {
        val d = dir
        if (d == 0) { draw(0, true); draw(1, false); draw(-1, false) }
        else fold(pull.value, lift, paper, px, { draw(if (d > 0) 0 else -1, true) }, { draw(if (d > 0) 1 else 0, true) })
    }
}

/** صفحات ملف PDF: الملف مفتوح مرة واحدة، والصفحات المجاورة تُرسم قبل أن تصل إليها. */
private class PdfPages(f: java.io.File) {
    private val r = android.graphics.pdf.PdfRenderer(android.os.ParcelFileDescriptor.open(f, android.os.ParcelFileDescriptor.MODE_READ_ONLY))
    private val one = Mutex()
    private var shut = false
    suspend fun page(i: Int, w: Int, h: Int): ImageBitmap? = withContext(Dispatchers.IO) {
        one.withLock {
            if (shut) return@withLock null
            r.openPage(i).use { p ->
                val k = minOf(w.toFloat() / p.width, h.toFloat() / p.height)
                val b = android.graphics.Bitmap.createBitmap((p.width * k).toInt().coerceAtLeast(1), (p.height * k).toInt().coerceAtLeast(1), android.graphics.Bitmap.Config.ARGB_8888)
                b.eraseColor(android.graphics.Color.WHITE)
                p.render(b, null, null, android.graphics.pdf.PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                b.prepareToDraw()
                b.asImageBitmap()
            }
        }
    }
    suspend fun close() = withContext(NonCancellable + Dispatchers.IO) { one.withLock { if (!shut) { shut = true; r.close() } } }
}

/** كتاب PDF بورق يتقلّب: حبر الصفحة المصوّرة على الورق الذي اخترته. القرص بإصبعين يفتحها للتكبير. */
@Composable
fun PdfBook(b: Book, f: java.io.File, count: Int, start: Int, jump: Int, paper: Paper, bars: PaddingValues, moved: (Int) -> Unit, turned: () -> Unit, centre: () -> Unit, before: () -> Boolean, end: () -> Unit, pinch: () -> Unit) {
    val s = lib
    val density = LocalDensity.current
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val w = constraints.maxWidth
        val h = constraints.maxHeight
        val px = with(density) { 1.dp.toPx() }
        val edge = 9 * px
        val top = with(density) { bars.calculateTopPadding().toPx() } + 8 * px
        val roomW = (w - edge).toInt()
        val roomH = (h - top - with(density) { bars.calculateBottomPadding().toPx() } - 34 * px).toInt().coerceAtLeast(100)
        var at by remember { mutableIntStateOf(start.coerceIn(0, count - 1)) }
        val old = remember { jump }
        LaunchedEffect(jump) { if (jump >= 0 && jump != old) at = jump % 1_000_000 }
        LaunchedEffect(at) { moved(at) }
        val made = remember(roomW, roomH) { mutableStateMapOf<Int, ImageBitmap>() }
        val file = remember(f) { runCatching { PdfPages(f) }.getOrNull() }
        DisposableEffect(file) { onDispose { @OptIn(DelicateCoroutinesApi::class) GlobalScope.launch { file?.close() } } }
        LaunchedEffect(at, roomW, roomH) {
            made.keys.filter { abs(it - at) > 2 }.forEach { made.remove(it) }
            for (i in listOf(at, at + 1, at - 1, at + 2)) if (i in 0 until count && i !in made) try { file?.page(i, roomW, roomH)?.let { made[i] = it } } catch (e: CancellationException) { throw e } catch (_: Exception) {}
        }
        val m = rememberTextMeasurer(4)
        val plates = plates()
        val flags = s.markers(b).toList()
        val invert = remember { ColorFilter.colorMatrix(ColorMatrix(floatArrayOf(-1f, 0f, 0f, 0f, 255f, 0f, -1f, 0f, 0f, 255f, 0f, 0f, -1f, 0f, 255f, 0f, 0f, 0f, 1f, 0f))) }
        fun DrawScope.sheet(i: Int) {
            ground(paper, edge, px, (count - i) / count.toFloat())
            made[i]?.let { drawImage(it, Offset(edge + (roomW - it.width) / 2f, top + (roomH - it.height) / 2f), colorFilter = if (paper.dark) invert else null, blendMode = if (paper.dark) BlendMode.Screen else BlendMode.Multiply) }
            val n = m.measure(ar(i + 1), TextStyle(color = paper.dim, fontFamily = Plex, fontSize = 12.sp))
            drawText(n, topLeft = Offset(edge + (roomW - n.size.width) / 2f, top + roomH + 6 * px))
            if (i in flags) drawPath(Path().apply { val x = w * .12f + edge; moveTo(x, 0f); lineTo(x + 17 * px, 0f); lineTo(x + 17 * px, top + 30 * px); lineTo(x + 8.5f * px, top + 21 * px); lineTo(x, top + 30 * px); close() }, Color(0xffA62B36))
        }
        Flip(paper, px, if (made[at] == null) "تُجلب الصفحة" else "صفحة ${ar(at + 1)}", at < count - 1, at > 0, { at = (at + it).coerceIn(0, count - 1) }, turned, centre, before, end, pinch = pinch) { step, show ->
            val i = at + step
            if (i in 0 until count && (show || made[i] != null)) with(plates) { plate(listOf(i, made[i] ?: "blank", paper, i in flags), show) { sheet(i) } }
        }
    }
}

/** طيّة الورقة: حافتها اليسرى تُرفع نحو اليمين، وظهرها ينعكس حول خط الطيّ. */
private fun DrawScope.fold(p: Float, lift: Float, paper: Paper, px: Float, over: DrawScope.() -> Unit, under: DrawScope.() -> Unit) {
    val w = size.width
    val h = size.height
    if (p <= .002f) { over(); return }
    if (p >= .998f) { under(); return }
    val corner = Offset(0f, if (lift < 0) 0f else h)
    val bend = abs(lift) * sin(p * PI.toFloat()) * h * .20f * (if (lift < 0) 1 else -1)
    val tip = Offset(p * w * 2f, corner.y + bend)
    val span = tip - corner
    val len = span.getDistance().coerceAtLeast(1f)
    val n = Offset(span.x / len, span.y / len)
    val mid = Offset((tip.x + corner.x) / 2, (tip.y + corner.y) / 2)
    fun far(o: Offset) = (o.x - mid.x) * n.x + (o.y - mid.y) * n.y
    val page = listOf(Offset(0f, 0f), Offset(w, 0f), Offset(w, h), Offset(0f, h))
    fun cut(keep: (Float) -> Boolean): List<Offset> {
        val out = ArrayList<Offset>()
        page.indices.forEach { i ->
            val a = page[i]; val c = page[(i + 1) % 4]
            val fa = far(a); val fc = far(c)
            if (keep(fa)) out.add(a)
            if (keep(fa) != keep(fc)) { val t = fa / (fa - fc); out.add(Offset(a.x + (c.x - a.x) * t, a.y + (c.y - a.y) * t)) }
        }
        return out
    }
    fun poly(l: List<Offset>) = Path().apply { l.forEachIndexed { i, o -> if (i == 0) moveTo(o.x, o.y) else lineTo(o.x, o.y) }; if (l.isNotEmpty()) close() }
    val lifted = cut { it < 0 }
    val flat = cut { it >= 0 }
    val flap = poly(lifted.map { o -> val d = far(o); Offset(o.x - 2 * d * n.x, o.y - 2 * d * n.y) })
    under()
    val reach = w * .16f * sin(p * PI.toFloat()).coerceAtLeast(.25f)
    clipPath(poly(lifted)) { // ظل الورقة المرفوعة على ما تحتها
        drawRect(Brush.linearGradient(listOf(Color.Black.copy(.42f), Color.Black.copy(.10f), Color.Transparent), mid, Offset(mid.x - n.x * reach, mid.y - n.y * reach)))
    }
    clipPath(poly(flat)) {
        over()
        for (k in 1..4) translate(k * 3.2f * px * n.x, k * 1.2f * px) { drawPath(flap, Color.Black.copy(.055f)) }
    }
    clipPath(flap) {
        drawRect(lerp(paper.bg, if (paper.dark) Color.White else Color.Black, .035f))
        drawRect(Grain.paper, alpha = .8f)
        val k = mid.x * n.x + mid.y * n.y
        val mirror = Matrix(floatArrayOf(1 - 2 * n.x * n.x, -2 * n.x * n.y, 0f, 0f, -2 * n.x * n.y, 1 - 2 * n.y * n.y, 0f, 0f, 0f, 0f, 1f, 0f, 2 * k * n.x, 2 * k * n.y, 0f, 1f))
        drawIntoCanvas { c -> // حبر الوجه يشفّ من ظهر الورقة
            c.saveLayer(Rect(0f, 0f, w, h), Paint().apply { alpha = .10f })
            c.concat(mirror)
            over()
            c.restore()
        }
        val curve = w * .30f
        drawRect(Brush.linearGradient(0f to Color.Black.copy(.34f), .10f to Color.Black.copy(.10f), .24f to Color.White.copy(if (paper.dark) .12f else .62f), .48f to Color.Transparent, .80f to Color.Black.copy(.03f), 1f to Color.Black.copy(.09f), start = mid, end = Offset(mid.x + n.x * curve, mid.y + n.y * curve)))
    }
    drawPath(flap, Color.Black.copy(.16f), style = Stroke(px * .7f))
}

/** حفيف الورق، يُولَّد مرة ويصمت مع الهاتف الصامت. */
class Rustle(ctx: android.content.Context) {
    private val audio = ctx.getSystemService(AudioManager::class.java)
    private var track: AudioTrack? = null
    fun play() {
        if (audio == null || audio.ringerMode != AudioManager.RINGER_MODE_NORMAL) return
        runCatching {
            val t = track ?: run {
                val rate = 32000
                val n = (rate * .34f).toInt()
                val r = java.util.Random(4)
                val d = ShortArray(n)
                var lo = 0f; var hi = 0f
                for (i in 0 until n) {
                    val x = i / n.toFloat()
                    val env = (sin(PI.toFloat() * x.pow(.55f)).pow(2) * (.55f + .45f * sin(x * 46f + sin(x * 19f) * 2f))).coerceAtLeast(0f)
                    val noise = r.nextFloat() * 2 - 1
                    lo += (noise - lo) * (.30f + .25f * x); hi += (lo - hi) * .12f
                    d[i] = ((lo - hi) * env * 5200).toInt().coerceIn(-32000, 32000).toShort()
                }
                AudioTrack.Builder().setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
                    .setAudioFormat(AudioFormat.Builder().setSampleRate(rate).setEncoding(AudioFormat.ENCODING_PCM_16BIT).setChannelMask(AudioFormat.CHANNEL_OUT_MONO).build())
                    .setTransferMode(AudioTrack.MODE_STATIC).setBufferSizeInBytes(n * 2).build().also { it.write(d, 0, n); track = it }
            }
            t.stop(); t.reloadStaticData(); t.play()
        }
    }
    fun close() { track?.release(); track = null }
}
