package app.waqti.thameen

import android.content.*
import android.content.ClipboardManager
import androidx.compose.foundation.*
import androidx.compose.foundation.gestures.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.*
import androidx.compose.material3.Icon
import androidx.compose.runtime.*
import androidx.compose.ui.*
import androidx.compose.ui.draw.*
import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.*
import androidx.compose.ui.input.pointer.*
import androidx.compose.ui.layout.*
import androidx.compose.ui.platform.*
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.*
import androidx.compose.ui.text.style.ResolvedTextDirection
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.*
import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.abs

// ================================================================ التحديد: ضغطة مطوّلة ثم سحب إلى حيث شئت

/** جزء من المحدّد في فقرة واحدة. */
class Part(val page: Int, val para: Int, val from: Int, val to: Int, val text: String)

/** ما حدّده القارئ من [a] إلى ما قبل [z]، ولو عبر الفقرات والصفحات. */
class Pick(val pages: Map<Int, ShPage>, val a: Spot, val z: Spot) {
    fun within(page: Int, para: Int): IntRange? {
        val p = pages[page]?.paras?.getOrNull(para) ?: return null
        val here = Spot(page, para, 0)
        if (here < a.copy(at = 0) || here > z.copy(at = 0)) return null
        // حواشي الصفحة ليست من المتن الذي يمتد إلى ما بعدها
        if (p.foot && pages[a.page]?.paras?.getOrNull(a.para)?.foot != true && page < z.page) return null
        val from = if (page == a.page && para == a.para) a.at.coerceIn(0, p.text.length) else 0
        val to = if (page == z.page && para == z.para) z.at.coerceIn(0, p.text.length) else p.text.length
        return if (from < to) from until to else null
    }
    val parts: List<Part> by lazy {
        (a.page..z.page).flatMap { i ->
            pages[i]?.paras.orEmpty().indices.mapNotNull { k ->
                val t = pages.getValue(i).paras[k].text
                val r = within(i, k) ?: return@mapNotNull null
                var from = r.first; var to = r.last + 1
                while (from < to && t[from].isWhitespace()) from++
                while (to > from && t[to - 1].isWhitespace()) to--
                if (from < to) Part(i, k, from, to, t.substring(from, to)) else null
            }
        }
    }
    val text by lazy { parts.joinToString("\n") { it.text } }
    /** هل يقع شيء من هذا المقتطف داخل التحديد؟ */
    fun meets(q: JSONObject): Boolean {
        val t = pages[q.optInt("p")]?.paras?.getOrNull(q.optInt("q"))?.text ?: return false
        val mine = within(q.optInt("p"), q.optInt("q")) ?: return false
        val its = rangeOf(q, t) ?: return false
        return its.first <= mine.last && mine.first <= its.last
    }
    /** هل يضم التحديد هذا الجزء من المقتطف كله؟ */
    fun holds(q: JSONObject): Boolean {
        val t = pages[q.optInt("p")]?.paras?.getOrNull(q.optInt("q"))?.text ?: return false
        val mine = within(q.optInt("p"), q.optInt("q")) ?: return false
        val its = rangeOf(q, t) ?: return false
        return its.first >= mine.first && its.last <= mine.last
    }
}

/** المقتطف الممتد عبر فقرات يُردّ إلى أجزائه، ولكل جزء موضعه ونصه. */
fun shards(q: JSONObject): List<JSONObject> {
    val rows = arr(q.optJSONArray("anchors"))
    if (rows.size < 2) return listOf(q)
    val x = q.optString("x")
    val out = ArrayList<JSONObject>()
    var at = 0
    for (r in rows) {
        val n = minOf(r.optInt("l"), x.length - at)
        if (n <= 0) break
        out.add(obj("i" to q.optString("i"), "b" to q.optString("b"), "c" to q.optInt("c"), "p" to r.optInt("p"), "q" to r.optInt("q"), "s" to r.optInt("s", -1), "e" to r.optInt("e", -1), "x" to x.substring(at, at + n)))
        at += n + 1
        if (at >= x.length) break
    }
    return out.ifEmpty { listOf(q) }
}

/** ألوان التظليل بلا تراكب: حيث يلتقي لونان يُرى أحدثهما وحده. */
fun layers(kept: List<JSONObject>, text: String): List<Pair<IntRange, Int>> {
    if (kept.isEmpty() || text.isEmpty()) return emptyList()
    val by = IntArray(text.length) { -1 }
    kept.asReversed().forEach { q -> rangeOf(q, text)?.let { r -> for (i in r) if (i in by.indices) by[i] = q.optInt("c").coerceIn(0, 3) } }
    val out = ArrayList<Pair<IntRange, Int>>()
    var from = 0
    for (i in 1..by.size) if (i == by.size || by[i] != by[from]) { if (by[from] >= 0) out.add((from until i) to by[from]); from = i }
    return out
}

fun anchors(parts: List<Part>) = JSONArray(parts.map { obj("p" to it.page, "q" to it.para, "s" to it.from, "e" to it.to, "l" to it.text.length) })

private fun mark(c: Char) = Character.getType(c) == Character.NON_SPACING_MARK.toInt() || c == '\u0640'

/** حيث يقف المقبض: عند حرف كامل بتشكيله، ويميل إلى حدّ الكلمة إن دنا منه. */
fun settle(l: TextLayoutResult, at: Int, x: Float, near: Float): Int {
    val t = l.layoutInput.text.text
    if (t.isEmpty()) return 0
    var i = at.coerceIn(0, t.length)
    while (i < t.length && mark(t[i])) i++
    val w = scopeOf(t, i.coerceAtMost(t.length - 1), 0)
    for (e in listOf(w.first, w.last + 1)) if (e != i && l.getLineForOffset(e) == l.getLineForOffset(i) && abs(l.getHorizontalPosition(e, true) - x) < near) return e
    return i
}

/** طرف التحديد على السطر: يمين أول حرف، ويسار آخر حرف. */
fun rim(l: TextLayoutResult, at: Int, end: Boolean): Rect {
    val t = l.layoutInput.text.text
    var i = (if (end) at - 1 else at).coerceIn(0, (t.length - 1).coerceAtLeast(0))
    while (i > 0 && mark(t[i])) i--
    val b = l.getBoundingBox(i)
    val rtl = l.getBidiRunDirection(i) == ResolvedTextDirection.Rtl
    val x = if (rtl != end) b.right else b.left
    return Rect(x, b.top, x, b.bottom)
}

/**
 * مساحة الحبر تحت النص. السطر الممدود يبلغ الهامشين، والنظام يحسب عرضه قبل المدّ،
 * فكان اللون يقف قبل آخر كلمة منه.
 */
fun inkPath(l: TextLayoutResult, r: IntRange): Path {
    val out = Path()
    val n = l.layoutInput.text.length
    val from = r.first.coerceIn(0, n); val to = (r.last + 1).coerceIn(from, n)
    if (from == to) return out
    val spread = l.layoutInput.style.textAlign == TextAlign.Justify
    for (i in l.getLineForOffset(from)..l.getLineForOffset(to - 1)) {
        val start = l.getLineStart(i); val end = l.getLineEnd(i, true)
        val a = maxOf(from, start); val b = minOf(to, end)
        if (a >= b) continue
        val way = l.getParagraphDirection(start)
        // حدّ يقع داخل رقم أو كلمة أجنبية: للنظام رسمه
        if (a > start && l.getBidiRunDirection(a) != way || b < end && l.getBidiRunDirection(b - 1) != way) { out.addPath(l.getPathForRange(a, b)); continue }
        val full = spread && i < l.lineCount - 1
        val left = if (full) 0f else l.getLineLeft(i); val right = if (full) l.size.width.toFloat() else l.getLineRight(i)
        val rtl = way == ResolvedTextDirection.Rtl
        val x = if (a == start) (if (rtl) right else left) else l.getHorizontalPosition(a, true)
        val y = if (b == end) (if (rtl) left else right) else l.getHorizontalPosition(b, true)
        out.addRect(Rect(minOf(x, y), l.getLineTop(i), maxOf(x, y), l.getLineBottom(i)))
    }
    return out
}

val pickInk = Color(0xff1A8F92)

/** مقبض التحديد: ساق رفيعة وكرة تحت السطر. */
fun DrawScope.grip(r: Rect, o: Offset, px: Float) {
    drawLine(pickInk, o + Offset(r.left, r.top + 4 * px), o + Offset(r.left, r.bottom + 5 * px), 2 * px)
    drawCircle(Color.White, 8.5f * px, o + Offset(r.left, r.bottom + 10 * px))
    drawCircle(pickInk, 7 * px, o + Offset(r.left, r.bottom + 10 * px))
}

/** ما يجمع الأصابع والنص: من أين بدأ التحديد، وأي طرفيه يُسحب الآن. */
class Picking {
    var now by mutableStateOf<Pick?>(null)
    /** الإصبع على الشاشة الآن، فيُخفى الشريط حتى تُرفع. */
    var busy by mutableStateOf(false)
    /** آخر موضع للإصبع في أسفل الشاشة، فيُرفع الشريط إلى أعلاها. */
    var low by mutableStateOf(false)
    private var root: Pair<Spot, Spot>? = null
    private var tail = true
    private var shift = Offset.Zero

    /** ينتهي التحديد قرب آخر الورقة، فيمكن أن يمتد إلى التي بعدها. */
    var far by mutableStateOf(false)
    var next: () -> Unit = {}
    /** جاء التحديد من لمسة على مظلَّل: فاللمسة التالية تفتح الأدوات، ولو غطّى التظليل وسط الصفحة. */
    var touched = false

    fun clear() { now = null; touched = false; drop() }
    /** لمسة على الصفحة والتحديد قائم. true: كان من لمسة، فأكمل كأنه لم يكن. */
    fun dismiss(): Boolean { val t = touched; clear(); return t }
    fun drop() { busy = false; root = null }

    /** ضغطة مطوّلة: الكلمة التي تحت الإصبع. */
    fun begin(page: ShPage, index: Int, para: Int, at: Int) {
        val t = page.paras.getOrNull(para)?.text ?: return
        if (t.isBlank()) return
        val w = scopeOf(t, at, 0)
        val a = Spot(index, para, w.first); val z = Spot(index, para, w.last + 1)
        root = a to z; shift = Offset.Zero; busy = true; touched = false
        now = Pick(mapOf(index to page), a, z)
    }

    /** السحب بعد الضغطة: يمتد كلمة كلمة في الاتجاهين. */
    fun reach(page: ShPage, index: Int, para: Int, at: Int) {
        val (a, z) = root ?: return
        val t = page.paras.getOrNull(para)?.text ?: return
        if (t.isEmpty()) return
        val w = scopeOf(t, at, 0)
        put(page, index, minOf(a, Spot(index, para, w.first)), maxOf(z, Spot(index, para, w.last + 1)))
    }

    /** إمساك أحد المقبضين: [d] ما بين الإصبع والحرف. */
    fun hold(end: Boolean, d: Offset) { tail = end; shift = d; root = null; busy = true }
    fun aim(finger: Offset) = finger + shift
    val held get() = busy && root == null

    /** سحب المقبض: حرفًا حرفًا، ومن تجاوز الطرف الآخر صار هو الطرف. */
    fun pull(page: ShPage, index: Int, para: Int, at: Int) {
        val p = now ?: return
        val here = Spot(index, para, at)
        val other = if (tail) p.a else p.z
        if (here == other) return
        touched = false
        if (here < other) { tail = false; put(page, index, here, other) } else { tail = true; put(page, index, other, here) }
    }

    /** يمتد إلى أول جملة في الصفحة التالية. */
    fun extend(page: ShPage, index: Int, para: Int, from: Int, most: Int) {
        val p = now ?: return
        val t = page.paras.getOrNull(para)?.text ?: return
        if (t.isEmpty()) return
        put(page, index, p.a, Spot(index, para, (scopeOf(t, from, 1).last + 1).coerceIn(minOf(from + 1, most), most)))
    }

    private fun put(page: ShPage, index: Int, a: Spot, z: Spot) {
        val pages = now?.pages.orEmpty() + (index to page)
        // ما بين الطرفين يجب أن يكون معلومًا كله
        if ((a.page..z.page).any { it !in pages } || z.page - a.page > 3) return
        if (now?.a != a || now?.z != z) now = Pick(pages, a, z)
    }
}

// ---------------------------------------------------------------- وضع التمرير: الفقرات مبعثرة على الشاشة، فتُعرف أماكنها

class Shown(val page: ShPage, val index: Int, val para: Int) {
    var layout: TextLayoutResult? = null
    var at: LayoutCoordinates? = null
}

class Board {
    val all = LinkedHashMap<Any, Shown>()
    /** الفقرة التي عند هذا الموضع من الشاشة أو أقرب واحدة إليه، والحرف فيها. */
    fun find(o: Offset): Triple<Shown, Int, Offset>? {
        val ready = all.values.filter { it.layout != null && it.at?.isAttached == true && it.page.paras[it.para].text.isNotEmpty() }
        fun gap(s: Shown): Float { val y = s.at!!.positionInRoot().y; return if (o.y < y) y - o.y else (o.y - y - s.at!!.size.height).coerceAtLeast(0f) }
        val best = ready.filter { s -> val x = s.at!!.positionInRoot().x; o.x > x - 60 && o.x < x + s.at!!.size.width + 60 }.minByOrNull(::gap) ?: return null
        val p = o - best.at!!.positionInRoot()
        val l = best.layout!!
        val y = p.y.coerceIn(0f, (l.size.height - 1f).coerceAtLeast(0f))
        return Triple(best, l.getOffsetForPosition(Offset(p.x, y)), Offset(p.x, y))
    }
    fun grips(p: Pick): List<Pair<Boolean, Rect>> = listOf(false to p.a, true to p.z).mapNotNull { (end, at) ->
        val s = all.values.firstOrNull { it.index == at.page && it.para == at.para && it.layout != null && it.at?.isAttached == true } ?: return@mapNotNull null
        end to rim(s.layout!!, at.at, end).translate(s.at!!.positionInRoot())
    }
}

/** الإصبع على مقبض: يُمسك قبل أن يصل إلى الصفحة، فلا تنزلق ولا تنقلب. */
@Composable
fun Modifier.grips(k: Picking, board: Board, tap: () -> Unit): Modifier {
    val tapNow by rememberUpdatedState(tap)
    var root by remember { mutableStateOf<LayoutCoordinates?>(null) }
    return onGloballyPositioned { root = it }.pointerInput(k, board) {
        awaitEachGesture {
            val d = awaitFirstDown(false, PointerEventPass.Initial)
            val p = k.now ?: return@awaitEachGesture
            val o = d.position + (root?.takeIf { it.isAttached }?.positionInRoot() ?: Offset.Zero)
            val px = density
            val (end, r) = board.grips(p).map { it to (o - Offset(it.second.left, it.second.bottom + 8 * px)).getDistance() }.filter { it.second < 30 * px }.minByOrNull { it.second }?.first ?: return@awaitEachGesture
            d.consume()
            k.hold(end, Offset(r.left, (r.top + r.bottom) / 2) - o)
            var moved = false
            try {
                while (true) {
                    val e = awaitPointerEvent(PointerEventPass.Initial)
                    val c = e.changes.firstOrNull { it.id == d.id } ?: break
                    e.changes.forEach { it.consume() }
                    if (!c.pressed) break
                    if ((c.position - d.position).getDistance() > viewConfiguration.touchSlop) moved = true
                    if (!moved) continue
                    val f = c.position + (root?.takeIf { it.isAttached }?.positionInRoot() ?: Offset.Zero)
                    k.low = c.position.y > size.height * .58f
                    board.find(k.aim(f))?.let { (s, at, x) -> k.pull(s.page, s.index, s.para, settle(s.layout!!, at, x.x, 9 * px)) }
                }
            } finally { k.drop() }
            if (!moved) tapNow() // لمسة على المقبض بلا سحب كاللمسة على الصفحة
        }
    }
}

// ---------------------------------------------------------------- شريط التحديد

/** ما يُفعل بالمحدّد: لون واحد يظلّله ويحفظه، وأدواته تحته. */
@Composable
fun PickBar(b: Book, k: Picking, mod: Modifier, ask: (String) -> Unit, open: (Pick) -> Unit) {
    val s = lib
    val ctx = LocalContext.current
    val p = k.now ?: return
    val kept = s.quotes.filter { it.optString("b") == b.id && shards(it).any(p::meets) }
    val source = listOf(b.title, b.author, p.pages[p.a.page]?.place.orEmpty()).filter { it.isNotBlank() }.joinToString("، ")
    Column(mod.padding(horizontal = 14.dp).widthIn(max = 460.dp).fillMaxWidth().shadow(18.dp, RoundedCornerShape(24.dp), ambientColor = P.night, spotColor = P.night)
        .background(P.night, RoundedCornerShape(24.dp)).pointerInput(Unit) { detectTapGestures { } }.padding(horizontal = 14.dp, vertical = 11.dp), Arrangement.spacedBy(8.dp)) {
        Row(fill, Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
            Txt("ظلّل", 14, Color.White, true, Modifier.padding(start = 4.dp), tall = 1.35f)
            inks.forEachIndexed { i, c ->
                val on = kept.any { it.optInt("c") == i }
                Box(Modifier.size(40.dp).press { if (s.highlight(b, p, i)) k.clear() }.semantics { contentDescription = "ظلّل ب${listOf("الذهبي", "الفيروزي", "الأخضر", "المشمشي")[i]}"; selected = on }, Alignment.Center) {
                    Box(Modifier.size(30.dp).background(c, CircleShape).border(if (on) 2.dp else 0.dp, if (on) Color.White else Color.Transparent, CircleShape), Alignment.Center) { if (on) Icon(I.Check, null, Modifier.size(16.dp), P.night) }
                }
            }
            Spacer(Modifier.weight(1f))
            Round(I.Close, "ألغِ التحديد", Color.White.copy(.75f), Color.Transparent, 38) { k.clear() }
        }
        Row(fill, Arrangement.SpaceBetween) {
            @Composable fun act(t: String, i: androidx.compose.ui.graphics.vector.ImageVector, tint: Color = Color.White, go: () -> Unit) =
                Column(Modifier.widthIn(min = 48.dp).press(act = go).padding(vertical = 4.dp, horizontal = 3.dp), Arrangement.spacedBy(2.dp), Alignment.CenterHorizontally) { Icon(i, null, Modifier.size(20.dp), tint); Txt(t, 11, tint.copy(.92f), lines = 1, tall = 1.3f) }
            act("انسخ", I.ContentCopy) {
                (ctx.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager).setPrimaryClip(ClipData.newPlainText("وقتي ثمين", "${p.text}\n[$source]"))
                s.notice = "نُسخ النص ومصدره"; k.clear()
            }
            act("بطاقة", I.Image) { shareCard(p.text, b.title, listOf(b.author, p.pages[p.a.page]?.place.orEmpty()).filter { it.isNotBlank() }.joinToString("، ")); k.clear() }
            act("اسأل", I.Ask, P.honey) { val t = p.text; k.clear(); ask(t) }
            act("معنى وبحث", I.Search) { open(p) }
            if (kept.isNotEmpty()) act("أزل", I.DeleteOutline, Color(0xffFFB4A6)) {
                // ما كُتبت له خاطرة لا يُزال إلا إن حُدد وحده
                kept.filter { kept.size == 1 || it.optString("k").isBlank() }.forEach { s.dropQuote(it.optString("i")) }; k.clear()
            }
        }
        if (k.far) Row(fill.press { k.next() }.background(Color.White.copy(.10f), CircleShape).padding(vertical = 9.dp), Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) {
            Txt("أكمل التحديد في الصفحة التالية", 13, P.honey, true, tall = 1.35f); Icon(I.ChevronLeft, null, Modifier.size(17.dp), P.honey)
        }
    }
}
