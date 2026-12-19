package app.waqti.thameen

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.*
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.text.*
import androidx.compose.ui.unit.*
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.first
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.style.TextOverflow

data class BookMatch(val page: Int, val para: Int, val text: String, val range: IntRange)

/** Every offset refers to the original text, including combining marks and spaces. */
private val blankRun = Regex("\\s+")
fun searchKey(s: String) = normalize(s).replace(blankRun, " ")

fun printedMatches(text: String, needle: String): Sequence<IntRange> = sequence {
    if (needle.isBlank() || text.isEmpty()) return@sequence
    val plain = searchKey(text)
    if (needle !in plain) return@sequence
    val direct = plain.length == text.length
    val offsets = if (direct) null else IntArray(plain.length)
    if (offsets != null) {
        var n = 0
        var space = false
        for ((i, c) in text.withIndex()) {
            if (c.isWhitespace()) {
                if (n != 0 && !space && n < offsets.size) offsets[n++] = i
                space = true
            } else {
                val count = normalize(c.toString()).length
                if (count > 0) space = false
                repeat(count) { if (n < offsets.size) offsets[n++] = i }
            }
        }
        if (n != offsets.size) return@sequence
    }
    var at = 0
    while (at < plain.length) {
        val hit = plain.indexOf(needle, at)
        if (hit < 0) break
        at = hit + needle.length
        var end = offsets?.get(at - 1) ?: at - 1
        while (end + 1 < text.length && text[end + 1].category == CharCategory.NON_SPACING_MARK) end++
        yield((offsets?.get(hit) ?: hit)..end)
    }
}

fun printedMatch(text: String, needle: String) = printedMatches(text, searchKey(needle)).firstOrNull()

data class SearchStop(val spot: Spot, val text: String)
data class SearchTrail(val stops: List<SearchStop>, val selected: Int, val origin: Spot)

@Composable
fun ResultStrip(trail: SearchTrail, select: (Int) -> Unit, back: () -> Unit, clear: () -> Unit) {
    val at = trail.selected
    val current = trail.stops[at]
    Row(fill.background(P.night).padding(horizontal = 9.dp, vertical = 5.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
        Round(I.Close, "إنهاء البحث", Color.White, Color.White.copy(.11f), 42, clear)
        Round(I.Undo, "العودة إلى موضع القراءة", P.honey, Color.Transparent, 42, back)
        Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
            Txt(current.text, 14, Color.White, true, lines = 1, tall = 1.4f)
            Txt("الموضع ${ar(at + 1)} من ${ar(trail.stops.size)}", 12, P.honey, lines = 1, tall = 1.4f)
        }
        for (d in listOf(-1, 1)) {
            val enabled = at + d in trail.stops.indices
            Box(Modifier.size(44.dp).background(Color.White.copy(.09f), CircleShape)
                .press(enabled) { select(at + d) }.semantics {
                    contentDescription = if (d == 1) "النتيجة التالية" else "النتيجة السابقة"
                    if (!enabled) disabled()
                }, Alignment.Center) {
                Icon(I.ChevronLeft,null,Modifier.size(19.dp).rotate(if (d > 0) 180f else 0f),Color.White.copy(if (enabled) 1f else .32f))
            }
        }
    }
}

@Composable
private fun MatchRow(hit: BookMatch, open: () -> Unit) {
    val t = hit.text
    val a = hit.range.first
    val z = hit.range.last + 1
    val left = if (a < 48) 0 else t.lastIndexOf(' ', a - 34).let { if (it < a - 52) a - 36 else it + 1 }
    val right = minOf(t.length, z + 81)
    Column(fill.press(act = open).background(P.card, round).padding(15.dp), Arrangement.spacedBy(7.dp)) {
        Row(fill, Arrangement.SpaceBetween, Alignment.CenterVertically) {
            Txt("صفحة "+ar(hit.page + 1), 13, P.link, true)
            Icon(I.ChevronLeft, null, Modifier.size(17.dp), P.muted)
        }
        Text(buildAnnotatedString {
            if (left > 0) append("… ")
            append(t.substring(left, a))
            withStyle(SpanStyle(background = P.honey, color = P.night)) { append(t.substring(a, z)) }
            append(t.substring(z, right))
            if (right < t.length) append("…")
        }, fontFamily = Taha, fontSize = 19.sp, lineHeight = 33.sp, color = P.ink)
    }
}

@Composable
fun BookSearch(b: Book, texts: List<String>, initial: String, close: () -> Unit, open: (List<SearchStop>, Int) -> Unit) {
    val s = lib
    val scope = rememberCoroutineScope()
    val keys = LocalSoftwareKeyboardController.current
    var query by remember { mutableStateOf(initial) }
    var remote by remember { mutableStateOf(false) }
    val available by produceState<List<Int>?>(null, b.id, texts) {
        value = if (b.sh > 0) Shamela.available(b.sh) else texts.indices.map { it + 1 }
    }
    val pages = available
    val needle = searchKey(query)
    val local = remember { mutableStateListOf<BookMatch>() }
    var scanned by remember { mutableIntStateOf(0) }
    var cap by remember(needle, remote) { mutableIntStateOf(24) }
    var complete by remember { mutableStateOf(false) }
    var online by remember { mutableStateOf<List<Hit>?>(null) }
    var more by remember { mutableStateOf(false) }
    var batch by remember { mutableIntStateOf(1) }
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf("") }
    var job by remember { mutableStateOf<Job?>(null) }
    val vowels = s.int("vowels", 1) == 1
    LaunchedEffect(needle, remote, pages, vowels) {
        local.clear()
        scanned = 0
        complete = false
        if (remote || pages == null || needle.isEmpty()) return@LaunchedEffect
        delay(230)
        val pending = mutableListOf<BookMatch>()
        withContext(Dispatchers.Default) {
            for ((i, id) in pages.withIndex()) {
                ensureActive()
                val lines = if (b.sh > 0) Shamela.offlineText(b.sh, id, vowels)
                    else texts[id - 1].lineSequence().filter(String::isNotBlank).toList()
                for ((k, t) in lines.withIndex()) {
                    for (range in printedMatches(t, needle)) {
                        ensureActive()
                        if (pending.size >= cap) {
                            withContext(Dispatchers.Main) {
                                local.addAll(pending.subList(local.size, pending.size).toList())
                                scanned = i
                            }
                            snapshotFlow { cap }.first { it > pending.size }
                        }
                        pending.add(BookMatch(id - 1, k, t, range))
                    }
                }
                if (i == pages.lastIndex || i % 18 == 0) {
                    withContext(Dispatchers.Main) {
                        local.addAll(pending.subList(local.size, pending.size).toList())
                        scanned = i + 1
                    }
                }
            }
        }
        complete = true
    }
    fun reset() {
        job?.cancel()
        busy = false
        online = null
        error = ""
        more = false
    }
    fun web(p: Int) {
        if (busy || !remote || query.trim().length < 2) return
        keys?.hide()
        busy = true
        error = ""
        val text = query.trim()
        job = scope.launch {
            try {
                val r = Shamela.search(text, b.sh, page = p)
                ensureActive()
                online = if (p == 1) r.hits else online.orEmpty() + r.hits
                more = r.more
                batch = p
            } catch (e: CancellationException) { throw e }
            catch (e: Exception) { error = message(e) }
            finally { if (isActive) busy = false }
        }
    }
    Sheet("بحث في الكتاب", close) {
        if (b.sh > 0) Chips(listOf("على الجهاز", "كامل الكتاب عبر الإنترنت"), if (remote) 1 else 0) {
            if (remote != (it == 1)) { reset(); remote = it == 1 }
        }
        Field(query, "كلمة أو عبارة", 100, icon = I.Search, done = { keys?.hide(); web(1) }) {
            reset()
            query = it
        }
        if (remote) {
            if (error.isNotBlank()) Txt(error, 15, P.amber)
            online?.let { list ->
                if (list.isEmpty() && !busy) Txt("لم نجد العبارة في الكتاب.", 15, P.muted)
                list.forEachIndexed { index, h -> HitTile(h, false) {
                    open(list.map { SearchStop(Spot(it.page - 1,-1,0),query.trim()) }, index)
                } }
            }
            if (busy) Wait("نبحث في الكتاب")
            else if (more && online != null) Big("مواضع أخرى", kind = 1) { web(batch + 1) }
            else if (online == null) Big("ابحث", enabled = query.trim().length > 1) { web(1) }
        } else if (pages != null) {
            Row(fill, Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
                Icon(I.DownloadForOffline, null, Modifier.size(19.dp), P.link)
                val count = if (b.sh > 0) "الصفحات المحفوظة" else "صفحات الملف"
                Txt(count + "  ·  " + ar(pages.size) + "  ·  بلا إنترنت", 14, P.link, true)
            }
            if (needle.isNotEmpty()) {
                if (!complete && pages.isNotEmpty() && local.size < cap) Meter(scanned.toFloat() / pages.size)
                if (local.isNotEmpty()) Head("المواضع  ·  "+ar(local.size)+"    /    الصفحات  ·  "+ar(local.distinctBy { it.page }.size), 17)
                else if (complete) Txt("لم نجد العبارة في هذه الصفحات.", 15, P.muted)
                local.forEachIndexed { index, h -> MatchRow(h) {
                    keys?.hide()
                    open(local.map { SearchStop(Spot(it.page,it.para,it.range.first), it.text.substring(it.range)) }, index)
                } }
                if (!complete && local.size >= cap) Big("اعرض المزيد", kind = 1) { cap += 24 }
            }
        }
    }
}
