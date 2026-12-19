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

data class BookMatch(val page: Int, val para: Int, val text: String, val range: IntRange)

/** Translate a normalized Arabic substring back into a range in the printed text. */
fun printedMatch(text: String, needle: String): IntRange? {
    if (needle.isBlank()) return null
    val plain = normalize(text)
    val index = plain.indexOf(needle)
    if (index < 0) return null
    if (plain.length == text.length) return index until index + needle.length
    val offsets = ArrayList<Int>()
    val letters = StringBuilder()
    text.forEachIndexed { i, c ->
        val part = if (c.isWhitespace()) c.toString() else normalize(c.toString())
        letters.append(part)
        repeat(part.length) { offsets.add(i) }
    }
    val at = letters.indexOf(needle)
    if (at < 0) return null
    var end = offsets[at + needle.lastIndex]
    while (end + 1 < text.length && text[end + 1].category == CharCategory.NON_SPACING_MARK) end++
    return offsets[at]..end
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
fun BookSearch(b: Book, texts: List<String>, close: () -> Unit, open: (Int, String, Spot?) -> Unit) {
    val s = lib
    val scope = rememberCoroutineScope()
    val keys = LocalSoftwareKeyboardController.current
    var query by remember { mutableStateOf("") }
    var remote by remember { mutableStateOf(false) }
    val available by produceState<List<Int>?>(null, b.id, texts) {
        value = if (b.sh > 0) Shamela.available(b.sh) else texts.indices.map { it + 1 }
    }
    val pages = available
    val needle = normalize(query.trim())
    val local = remember { mutableStateListOf<BookMatch>() }
    var scanned by remember { mutableIntStateOf(0) }
    var cap by remember { mutableIntStateOf(20) }
    var complete by remember { mutableStateOf(false) }
    var online by remember { mutableStateOf<List<Hit>?>(null) }
    var more by remember { mutableStateOf(false) }
    var batch by remember { mutableIntStateOf(1) }
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf("") }
    var job by remember { mutableStateOf<Job?>(null) }
    val vowels = s.int("vowels", 1) == 1
    LaunchedEffect(needle, remote, pages, cap) {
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
                    val range = printedMatch(t, needle) ?: continue
                    pending.add(BookMatch(id - 1, k, t, range))
                    break
                }
                if (pending.size == cap || i == pages.lastIndex || i % 25 == 0) {
                    withContext(Dispatchers.Main) {
                        local.addAll(pending.subList(local.size, pending.size))
                        scanned = i + 1
                    }
                }
                if (pending.size == cap) break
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
        cap = 20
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
            reset()
            remote = it == 1
        }
        Field(query, "كلمة أو عبارة", 100, icon = I.Search, done = { keys?.hide(); web(1) }) {
            reset()
            query = it
        }
        if (remote) {
            if (error.isNotBlank()) Txt(error, 15, P.amber)
            online?.let { list ->
                if (list.isEmpty() && !busy) Txt("لم نجد العبارة في الكتاب.", 15, P.muted)
                list.forEach { h -> HitTile(h, false) { open(h.page - 1, query.trim(), null) } }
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
                if (!complete && pages.isNotEmpty()) Meter(scanned.toFloat() / pages.size)
                if (local.isNotEmpty()) Head("الصفحات المطابقة  ·  "+ar(local.size), 17)
                else if (complete) Txt("لم نجد العبارة في هذه الصفحات.", 15, P.muted)
                local.forEach { h -> MatchRow(h) {
                    keys?.hide()
                    open(h.page, h.text.substring(h.range), Spot(h.page, h.para, h.range.first))
                } }
                if (complete && scanned < pages.size) Big("اعرض المزيد", kind = 1) { cap += 20 }
            }
        }
    }
}
