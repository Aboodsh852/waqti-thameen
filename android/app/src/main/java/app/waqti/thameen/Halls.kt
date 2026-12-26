package app.waqti.thameen

import android.content.Intent
import androidx.compose.animation.*
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.lazy.grid.*
import androidx.compose.foundation.shape.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.*
import androidx.compose.ui.draw.*
import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.platform.*
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.*
import androidx.compose.ui.unit.*
import kotlinx.coroutines.*
import kotlin.math.roundToInt

private val side = Modifier.padding(horizontal = 22.dp)

// ================================================================ المكتبة
@Composable
fun Halls(import: () -> Unit) {
    val s = lib
    val n = nav
    val shelf = s.recent().filter { it.readable }.take(12)
    val list = rememberLazyListState()
    Strip(list)
    LazyColumn(Modifier.fillMaxSize().background(P.bg), list, contentPadding = PaddingValues(bottom = 116.dp)) {
        item {
            val men = remember(s.ready) { Shamela.rows.asSequence().map { it.author }.toHashSet().size }
            Crown("المكتبة", if (s.ready) "${booksWord(Shamela.rows.size)} لأكثر من ${ar(men / 100 * 100)} مؤلف" else "نجهّز الفهرس", false, { Round(I.Shelf, "كتبي ورفوفي", Color.White, Color.White.copy(.13f)) { n.open("shelf") } }, float = { AskBar("كتاب أو مؤلف أو عبارة", I.Search) { n.open("search") } })
        }
        item {
            Row(fill.then(side).padding(top = 16.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
                Box(Modifier.weight(1f).heightIn(min = 62.dp).press(act = import).clip(round)) {
                    Box(Modifier.matchParentSize().dial(.1f, 12.dp))
                    Row(Modifier.align(Alignment.Center).padding(horizontal = 10.dp, vertical = 13.dp), Arrangement.spacedBy(9.dp), Alignment.CenterVertically) {
                        Icon(I.FileOpen, null, Modifier.size(20.dp), P.honey)
                        Column(horizontalAlignment = Alignment.CenterHorizontally) {
                            Txt("افتح ملفًا", 14, Color.White, true, tall = 1.35f)
                            Txt("PDF  ·  TXT", 11, P.honey, tall = 1.35f)
                        }
                    }
                }
                Row(Modifier.weight(1.22f).heightIn(min = 62.dp).press { n.open("quotes") }
                    .background(P.cream, round).padding(horizontal = 8.dp, vertical = 10.dp), Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally), Alignment.CenterVertically) {
                    Icon(I.FormatQuote, null, Modifier.size(20.dp), P.amber)
                    Txt(if (s.quotes.isEmpty()) "مقتطفاتي" else "مقتطفاتي · ${ar(s.quotes.size)}", 14, P.amber, true, center = true)
                }
            }
        }
        if (s.ready) item { Box(side.padding(top = 12.dp)) { ChooseLine() } }
        if (shelf.isNotEmpty()) item {
            Column(Modifier.padding(top = 16.dp), Arrangement.spacedBy(13.dp)) {
                Box(side) { Section("على رفّك", "كتبي") { n.open("shelf") } }
                ShelfRow(shelf, 90.dp, 22.dp) { if (s.done(it)) n.open("book", it) else n.read(it) }
            }
        }
        item { Box(side.padding(top = 22.dp, bottom = 12.dp)) { Section("المجالات") } }
        items(halls.indices.chunked(2), key = { "h" + it[0] }) { row ->
            Row(fill.then(side).padding(bottom = 11.dp), Arrangement.spacedBy(11.dp)) { row.forEach { HallCard(it, Modifier.weight(1f)) } }
        }
        item { Column(Modifier.padding(top = 20.dp), Arrangement.spacedBy(4.dp)) { Box(side) { Section("رحلة القرون") }; Centuries() } }
        item { Box(side.padding(top = 24.dp, bottom = 4.dp)) { Section("مسارات قراءة") } }
        items(paths) { Box(side) { PathLine(it) } }
        item {
            val link = LocalUriHandler.current
            Column(side.padding(top = 22.dp)) {
                Txt("نصوص الكتب من موقع المكتبة الشاملة shamela.ws، وهو مشروع مجاني. زُر الموقع أو ادعمه", 12, P.muted, mod = Modifier.press { link.openUri(Shamela.SITE) }.padding(vertical = 14.dp))
            }
        }
    }
}

/** بطاقة المجال: اسمه وعدد كتبه وكعوب صغيرة بسماكات كتبه الحقيقية. */
@Composable
private fun HallCard(i: Int, mod: Modifier) {
    val n = nav
    val s = lib
    val hall = halls[i]
    val total = remember(s.ready) { hall.cats.sumOf { Shamela.counts[it] } }
    val sample = remember(s.ready) { Shamela.rows.asSequence().filter { it.cat in hall.cats }.filterIndexed { k, _ -> k % 9 == i }.take(6).map { Triple(clothOf(it).a, 6f + (it.length.coerceIn(60, 900) / 900f) * 8, .62f + (it.id.hashCode().and(7)) * .045f) }.toList() }
    Box(mod.height(88.dp).press { n.open("hall", arg = i) }.clip(RoundedCornerShape(20.dp)).background(P.card).semantics(true) { contentDescription = "${hall.title}، ${booksWord(total)}" }) {
        Canvas(Modifier.align(Alignment.BottomEnd).padding(end = 13.dp).size(84.dp, 44.dp)) {
            var x = 0f
            sample.forEach { (c, w, h) ->
                val ww = w.dp.toPx(); val hh = size.height * h
                if (x + ww <= size.width) {
                    drawRoundRect(c, Offset(x, size.height - hh), Size(ww, hh + 6), CornerRadius(1.6.dp.toPx()))
                    val line = if (c.luminance() > .5f) Color(0xff8A6314).copy(.55f) else Color(0xffF0D48C).copy(.85f)
                    for (k in listOf(5f, 8f)) drawLine(line, Offset(x, size.height - hh + k.dp.toPx()), Offset(x + ww, size.height - hh + k.dp.toPx()), .9.dp.toPx())
                }
                x += ww + 2.dp.toPx()
            }
        }
        Column(Modifier.padding(horizontal = 15.dp, vertical = 11.dp)) { Head(hall.title, 16, lines = 1); Txt(booksWord(total), 12, P.muted) }
    }
}

/** خط زمني: كم كتابًا تركه مؤلفو كل قرن. */
@Composable
private fun Centuries() {
    val s = lib
    val n = nav
    val counts = remember(s.ready) { IntArray(16).also { a -> Shamela.rows.forEach { val c = century(it.death); if (c in 1..15) a[c]++ } } }
    val high = counts.max().coerceAtLeast(1)
    Txt("اختر قرنًا لترى ما كتبه أهله", 13, P.muted, mod = side)
    LazyRow(fill.padding(top = 8.dp), contentPadding = PaddingValues(horizontal = 22.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        items((1..15).toList()) { c ->
            Column(Modifier.width(38.dp).press { n.open("century", arg = c) }.semantics(true) { contentDescription = "القرن ${centuryNames[c]}، ${booksWord(counts[c])}" }, Arrangement.spacedBy(4.dp), Alignment.CenterHorizontally) {
                Box(Modifier.height(92.dp), Alignment.BottomCenter) {
                    val read = s.int("cen-$c") > 0
                    Box(Modifier.width(26.dp).height((12 + 80f * counts[c] / high).dp).background(if (read) goldLeaf else Brush.verticalGradient(listOf(P.aqua, P.teal)), RoundedCornerShape(8.dp)))
                }
                Head(ar(c), 15, tall = 1.2f)
            }
        }
    }
}

private val orders = listOf("ترتيب المكتبة", "الأقدم أولًا", "الأقصر أولًا", "أبجديًّا")
/** طول الكتاب كما في «اختر لي كتابًا». ما لا يُعرف طوله لا يُصنَّف. */
fun sizeOf(b: Book) = if (b.volumes > 1) 3 else if (b.length == 0) 0 else lengthClass(bookMinutes(b.length))

private fun sort(list: List<Book>, how: Int) = when (how) {
    0 -> list
    1 -> list.sortedBy { if (it.death == 0) 9999 else it.death }
    2 -> list.sortedBy { if (it.volumes > 1) 5000 * it.volumes else if (it.length == 0) 4000 else it.length }
    else -> list.sortedBy { normalize(it.title).removePrefix("كتاب ").removePrefix("ال") }
}

/** مجال أو قرن: كل كتبه أغلفةً أو قائمة. */
@Composable
fun HallPage(index: Int, age: Boolean) {
    val s = lib
    val n = nav
    val cats = if (age) (1..40).filter { c -> Shamela.rows.any { it.cat == c && century(it.death) == index } } else halls[index].cats
    var cat by rememberSaveable { mutableIntStateOf(if (age || cats.size > 1) 0 else cats[0]) }
    var order by rememberSaveable { mutableIntStateOf(if (age) 1 else 0) }
    var lines by rememberSaveable { mutableStateOf(false) }
    var length by rememberSaveable { mutableIntStateOf(0) }
    var ordering by remember { mutableStateOf(false) }
    val books = remember(s.ready, cat, order, length) { sort(Shamela.rows.filter { (if (age) century(it.death) == index else it.cat in cats) && (cat == 0 || it.cat == cat) && (length == 0 || sizeOf(it) == length) }, order) }
    if (ordering) Sheet("رتّب الكتب", { ordering = false }) { Column { orders.forEachIndexed { i, t -> Line(null, t, if (i == order) "✓" else "", last = i == orders.lastIndex) { order = i; ordering = false } } } }
    val grid = rememberLazyGridState()
    val far = with(LocalDensity.current) { 90.dp.roundToPx() }
    Strip { grid.firstVisibleItemIndex > 0 || grid.firstVisibleItemScrollOffset > far }
    val cols = if (lines) 1 else maxOf(3, LocalConfiguration.current.screenWidthDp / 130)
    LazyVerticalGrid(GridCells.Fixed(cols), Modifier.fillMaxSize().background(P.bg), grid, contentPadding = PaddingValues(start = if (lines) 0.dp else 12.dp, end = if (lines) 0.dp else 12.dp, bottom = 30.dp)) {
        item(span = { GridItemSpan(maxLineSpan) }) {
            Box(if (lines) Modifier else Modifier.layoutWide(12.dp)) { Crown(if (age) "القرن ${centuryNames[index]}" else halls[index].title, booksWord(books.size), extra = {
                Round(I.Casino, "كتاب عشوائي", Color.White, Color.White.copy(.13f)) { books.randomOrNull()?.let { n.open("book", it) } }
                Round(if (lines) I.ViewColumn else I.ViewAgenda, if (lines) "عرض الأغلفة" else "عرض القائمة", Color.White, Color.White.copy(.13f)) { lines = !lines }
            }) }
        }
        item(span = { GridItemSpan(maxLineSpan) }) {
            Column((if (lines) Modifier else Modifier.layoutWide(12.dp)).padding(bottom = 10.dp), Arrangement.spacedBy(8.dp)) {
                if (cats.size > 1) LazyRow(fill, contentPadding = PaddingValues(horizontal = 22.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) { items(listOf(0) + cats) { c -> Chip(if (c == 0) "الكل" else categories[c], c == cat) { cat = c } } }
                Row(fill.horizontalScroll(rememberScrollState()).padding(horizontal = 22.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
                    Row(Modifier.press { ordering = true }.semantics(true) { contentDescription = "رتّب الكتب، " + orders[order] }.background(P.cream, CircleShape).padding(horizontal = 14.dp, vertical = 8.dp), Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
                        Icon(I.Filter, null, Modifier.size(16.dp), P.amber); Txt(orders[order], 13, P.amber, true, lines = 1); Icon(I.ExpandMore, null, Modifier.size(15.dp), P.amber)
                    }
                    lengths.forEachIndexed { i, t -> Chip(t, i == length) { length = i } }
                }
                if (books.isEmpty() && s.ready) Txt("لا كتب بهذا الطول هنا. جرّب طولًا آخر.", 14, P.muted, mod = side.padding(vertical = 10.dp))
            }
        }
        items(books, key = { it.id }) { b ->
            if (lines) Box(side) { BookLine(b, topic = age) }
            else Column(Modifier.padding(horizontal = 11.dp, vertical = 10.dp).press { n.open("book", b) }.semantics(true) { contentDescription = b.title + "، " + b.author }, Arrangement.spacedBy(6.dp), Alignment.CenterHorizontally) {
                Binding(b, Modifier.fillMaxWidth()); Spacer(Modifier.height(2.dp)); if (s.progress(b) > 0f) Meter(s.progress(b), height = 3) else Txt(b.author, 11, P.muted, lines = 1, center = true, tall = 1.4f)
            }
        }
    }
}

@Composable
fun PathPage(i: Int) {
    val p = paths[i]
    val s = lib
    Page(p.title, line = p.line, gap = 0) {
        p.books.mapNotNull { if (s.ready) Shamela.book(it) else null }.forEachIndexed { k, b ->
            Row(fill, Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
                Box(Modifier.size(30.dp).then(if (s.done(b)) Modifier.background(goldLeaf, CircleShape) else Modifier.border(1.2.dp, P.gold, CircleShape)), Alignment.Center) {
                    if (s.done(b)) Icon(I.Check, null, Modifier.size(17.dp), Color(0xff3A2903)) else Head(ar(k + 1), 14, P.amber, tall = 1.15f)
                }
                Box(Modifier.weight(1f)) { BookLine(b) }
            }
        }
    }
}

/** ما بحث عنه القارئ، على هاتفه وحده. */
private class Sought(ctx: android.content.Context) {
    private val p = ctx.getSharedPreferences("sought", 0)
    fun list() = p.getString("all", "").orEmpty().split('\n').filter { it.isNotBlank() }
    fun add(t: String): List<String> { val v = t.trim().replace('\n', ' ').take(80); if (v.length < 2) return list(); val all = (listOf(v) + list().filter { it != v }).take(8); p.edit().putString("all", all.joinToString("\n")).apply(); return all }
    fun clear(): List<String> { p.edit().clear().apply(); return emptyList() }
}

// ================================================================ البحث
@Composable
fun Search(start: String = "", deep: Boolean = false) {
    val s = lib
    val n = nav
    val ctx = LocalContext.current
    var q by rememberSaveable { mutableStateOf(start) }
    var inside by rememberSaveable { mutableIntStateOf(if (deep) 1 else 0) }
    var hall by rememberSaveable { mutableIntStateOf(0) }
    var books by remember { mutableStateOf<List<Book>>(emptyList()) }
    var near by remember { mutableStateOf<List<Book>>(emptyList()) }
    val sought = remember { Sought(ctx) }
    var past by remember { mutableStateOf(sought.list()) }
    fun keep(t: String) { past = sought.add(t) }
    var hits by remember { mutableStateOf<List<Hit>?>(null) }
    var more by remember { mutableStateOf(false) }
    var page by remember { mutableIntStateOf(1) }
    var term by rememberSaveable { mutableStateOf(if (deep) start else "") }
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf("") }
    val scope = rememberCoroutineScope()
    val keys = LocalSoftwareKeyboardController.current
    LaunchedEffect(q, s.ready) { delay(140); val found = withContext(Dispatchers.Default) { Shamela.find(q) }; near = if (found.isEmpty() && q.trim().length > 2) withContext(Dispatchers.Default) { Shamela.near(q) } else emptyList(); books = found }
    suspend fun look(next: Int) {
        busy = true; error = ""
        try {
            val r = Shamela.search(term, cats = if (hall == 0) emptyList() else halls[hall - 1].cats, page = next)
            hits = if (next == 1) r.hits else hits.orEmpty() + r.hits
            more = r.more; page = next
        } catch (e: CancellationException) { throw e } catch (e: Exception) { error = message(e) } finally { busy = false }
    }
    LaunchedEffect(term, hall, inside) { if (inside == 1 && term.length > 1) { keep(term); hits = null; look(1) } }
    val list = rememberLazyListState()
    Strip(list)
    LazyColumn(Modifier.fillMaxSize().background(P.bg).imePadding(), list, verticalArrangement = Arrangement.spacedBy(11.dp)) {
        item { Crown("البحث") }
        item { Box(side) { Field(q, if (inside == 0) "عنوان كتاب أو اسم مؤلف" else "كلمة أو عبارة داخل الكتب", icon = I.Search, done = { keys?.hide(); term = q.trim(); if (inside == 0 && books.isEmpty()) inside = 1 }) { q = it } } }
        item { Chips(listOf("أسماء الكتب", "داخل النصوص"), inside, fill.then(side)) { inside = it; if (it == 1 && q.isNotBlank()) { keys?.hide(); term = q.trim() } } }
        if (inside == 0) {
            if (q.isBlank()) {
                item { Column(side.padding(top = 6.dp), Arrangement.spacedBy(10.dp)) { Txt("جرّب", 14, P.muted); Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) { listOf("صيد الخاطر", "النووي", "رحلة").forEach { t -> Chip(t, false) { q = t } } } } }
                if (past.isNotEmpty()) {
                    item { Box(side.padding(top = 14.dp)) { Section("بحثت عنه من قبل", "امسحه") { past = sought.clear() } } }
                    items(past, key = { "past-$it" }) { t -> Box(side) { Line(I.History, t) { q = t } } }
                }
            } else {
                val shown = books.ifEmpty { near }
                if (books.isEmpty()) item { Txt(if (near.isEmpty()) "لا كتاب ولا مؤلف بهذا الاسم." else "لا كتاب بهذا الاسم. أقربها إليه:", 15, P.muted, mod = side.padding(top = 4.dp)) }
                items(shown, key = { it.id }) { b -> Box(side) { BookLine(b) { keep(q); n.open("book", b) } } }
                // ليست الأسماء كل ما في المكتبة: الكلمات نفسها داخل النصوص، أو سؤال عنها
                item { Column(side.padding(top = 4.dp)) {
                    Line(I.ManageSearch, "ابحث عن «${q.trim()}» داخل النصوص") { keys?.hide(); inside = 1; term = q.trim() }
                    if (q.trim().length > 2) Line(I.Ask, "اسأل الكتب عن «${q.trim()}»") { keep(q); n.open("answer", text = question(q.trim()).toString()) }
                } }
            }
        } else {
            item { LazyRow(fill, contentPadding = PaddingValues(horizontal = 22.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) { itemsIndexed(listOf("كل المجالات") + halls.map { it.title }) { i, t -> Chip(t, i == hall) { hall = i } } } }
            if (error.isNotEmpty()) item { Box(side) { Oops(error) { scope.launch { look(page) } } } }
            if (term.isBlank()) item { Txt("اكتب عبارة ثم اضغط بحث. تظهر المواضع من كل كتب المكتبة مع الجزء والصفحة.", 14, P.muted, mod = side) }
            hits?.let { l ->
                if (l.isEmpty()) item { Txt("لم نجد هذه العبارة. جرّب كلمات أقل.", 14, P.muted, mod = side) }
                items(l, key = { "${it.book}/${it.page}" }) { h -> Box(side) { HitTile(h) { (Shamela.book(h.book) ?: Book("sh-${h.book}", h.title, h.author)).let { n.read(it, h.page - 1, term) } } } }
            }
            if (busy) item { Wait("نبحث في كتب المكتبة") }
            else if (more && hits != null) item { Box(side) { Big("مواضع أخرى", kind = 1) { scope.launch { look(page + 1) } } } }
        }
        item { Spacer(Modifier.navigationBarsPadding().height(24.dp)) }
    }
}

@Composable
fun HitTile(h: Hit, named: Boolean = true, act: () -> Unit) {
    Tile(act = act, gap = 6, pad = 16) {
        if (named) Head(h.title, 16, P.link, lines = 1)
        Text(buildAnnotatedString {
            h.parts.forEach { (t, on) -> if (on) withStyle(SpanStyle(background = P.gold.copy(.34f))) { append(t) } else append(t) }
        }, color = P.ink, fontFamily = Taha, fontSize = 18.sp, lineHeight = 33.sp, maxLines = 6, overflow = TextOverflow.Ellipsis)
        Txt(listOfNotNull(if (named) h.author.ifBlank { null } else null, h.place.ifBlank { null }).joinToString("، "), 12, P.amber, lines = 1)
    }
}

// ================================================================ كتبي ومقتطفاتي
@Composable
fun MyShelf(import: () -> Unit) {
    val s = lib
    val n = nav
    var tab by rememberSaveable { mutableIntStateOf(0) }
    val list = when (tab) {
        0 -> s.recent()
        1 -> s.all.filter { s.saved(it) }
        2 -> s.all.filter { s.done(it) }
        3 -> s.all.filter { it.local || it.own }
        else -> emptyList()
    }
    Page("كتبي", extra = { Round(I.Add, "افتح ملفًا من جهازك", Color.White, Color.White.copy(.13f), act = import) }, gap = 8) {
        Chips(listOf("أقرؤها", "المحفوظة", "ختمتها", "ورقية ومن جهازي", "رفوفي"), tab) { tab = it }
        if (tab == 3) Big("أضف كتابًا ورقيًّا", I.Add, kind = 1) { n.ask("own") }
        if (tab == 4) {
            if (s.racks.isEmpty()) Txt("افتح أي كتاب واضغط «إلى رف» لتبني رفوفك بأسمائها.", 15, P.muted, mod = Modifier.padding(top = 10.dp))
            s.racks.forEach { r ->
                Section(r.name, "احذف الرف") { s.dropRack(r.name) }
                val books = r.books.mapNotNull { s.find(it) }
                if (books.isEmpty()) Txt("لا كتب فيه بعد.", 14, P.muted) else Box(Modifier.layoutWide(20.dp)) { ShelfRow(books, 88.dp) { n.open("book", it) } }
            }
        } else {
            if (list.isEmpty()) Txt(listOf("لم تفتح كتابًا بعد.", "اضغط علامة الحفظ في صفحة أي كتاب ليظهر هنا.", "أول كتاب تختمه سيظهر هنا.", "أضف كتابًا ورقيًّا، أو افتح ملف PDF أو نصًّا من الزر أعلاه.", "")[tab], 15, P.muted, mod = Modifier.padding(top = 10.dp))
            else list.forEach { BookLine(it) }
        }
        Spacer(Modifier.height(8.dp))
        Big(if (s.quotes.isEmpty()) "مقتطفاتي" else "مقتطفاتي ${ar(s.quotes.size)}", I.FormatQuote, kind = 1) { n.open("quotes") }
    }
}

/** ألوان التظليل: درجات من ذهب الشعار وفيروزه. */
val inks = listOf(Color(0xffF0CF78), Color(0xff8FCFCB), Color(0xffD9E7B0), Color(0xffF2C6A0))

@Composable
fun QuoteTile(q: org.json.JSONObject, lines: Int = 7) {
    val n = nav
    val line = inks[q.optInt("c").coerceIn(0, 3)]
    Column(fill.press { n.ask("quote", text = q.optString("i")) }.background(P.cream, RoundedCornerShape(20.dp)).padding(horizontal = 17.dp, vertical = 14.dp), Arrangement.spacedBy(6.dp)) {
        Excerpt(q.optString("x"), 18, lines, 1.85f)
        if (q.optString("k").isNotBlank()) Txt(q.optString("k"), 14, P.link)
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Box(Modifier.size(10.dp).background(line, CircleShape)); Txt(listOf(q.optString("t"), q.optString("n")).filter { it.isNotBlank() }.joinToString("، "), 12, P.amber, lines = 1)
        }
    }
}

@Composable
fun Quotes() {
    val ctx = LocalContext.current
    val s = lib
    val n = nav
    var q by rememberSaveable { mutableStateOf("") }
    var ink by rememberSaveable { mutableIntStateOf(-1) }
    var from by rememberSaveable { mutableStateOf("") }
    val used = remember(s.quotes) { s.quotes.map { it.optInt("c").coerceIn(0, 3) }.toSet().sorted() }
    // الكتب بحسب ما أُخذ منها، والأكثر أولًا
    val sources = remember(s.quotes) { s.quotes.groupBy { it.optString("b") }.map { (id, l) -> Triple(id, l.first().optString("t"), l.size) }.sortedByDescending { it.third } }
    LaunchedEffect(used, sources) { if (ink !in used) ink = -1; if (sources.none { it.first == from }) from = "" }
    val shown = s.quotes.filter { (ink < 0 || it.optInt("c") == ink) && (from.isEmpty() || it.optString("b") == from) }
        .let { all -> if (q.isBlank()) all else normalize(q).let { k -> all.filter { normalize(it.optString("x") + it.optString("k") + it.optString("t")).contains(k) } } }
    val list = rememberLazyListState()
    Strip(list)
    LazyColumn(Modifier.fillMaxSize().background(P.bg), list, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        item { Crown("مقتطفاتي", extra = { if (s.quotes.isNotEmpty()) Round(I.Share, "صدّر المقتطفات", Color.White, Color.White.copy(.13f)) { shareText(ctx, s.quotes.joinToString("\n\n") { x -> "«${x.optString("x")}»\n${listOf(x.optString("t"), x.optString("a"), x.optString("n")).filter { it.isNotBlank() }.joinToString("، ")}" + (x.optString("k").takeIf { it.isNotBlank() }?.let { "\nخاطرتي: $it" } ?: "") }) } }) }
        if (s.due().isNotEmpty()) item { Box(side) { Big("راجع ${ar(s.due().size)} اليوم", I.Cards, kind = 2) { n.open("review") } } }
        if (s.quotes.size > 4) item { Box(side) { Field(q, "ابحث في مقتطفاتك", icon = I.Search) { q = it } } }
        if (sources.size > 1 || used.size > 1) item {
            Column(Modifier.padding(bottom = 4.dp), Arrangement.spacedBy(10.dp)) {
                if (sources.size > 1) Row(fill.horizontalScroll(rememberScrollState()).padding(horizontal = 22.dp), Arrangement.spacedBy(8.dp)) {
                    Chip("كل الكتب", from.isEmpty()) { from = "" }
                    sources.take(20).forEach { (id, title, n) -> Chip(title.substringBefore(" - ").take(26) + "  " + ar(n), from == id) { from = if (from == id) "" else id } }
                }
                if (used.size > 1) Row(side, Arrangement.spacedBy(6.dp), Alignment.CenterVertically) {
                    Txt("اللون", 13, P.muted, mod = Modifier.padding(end = 4.dp))
                    used.forEach { i -> Inkwell(i, ink == i) { ink = if (ink == i) -1 else i } }
                }
            }
        }
        if (s.quotes.isNotEmpty() && shown.isEmpty()) item { Txt("لا مقتطفات بهذا الاختيار.", 15, P.muted, mod = side) }
        if (s.quotes.isEmpty()) item { Txt("أثناء القراءة اضغط مطوّلًا ثم اسحب إصبعك لتحدّد ما شئت، واختر لونًا فيُحفظ هنا مع اسم الكتاب ورقم الصفحة.", 15, P.muted, mod = side) }
        items(shown, key = { it.optString("i") }) { Box(side) { QuoteTile(it) } }
        item { Spacer(Modifier.navigationBarsPadding().height(24.dp)) }
    }
}

/** دائرة لون، ومساحة لمسها أوسع منها. */
@Composable
private fun Inkwell(i: Int, on: Boolean, act: () -> Unit) {
    Box(Modifier.size(44.dp).press(act = act).semantics { contentDescription = "لون " + ar(i + 1); selected = on }, Alignment.Center) {
        Box(Modifier.size(30.dp).then(if (on) Modifier.border(2.dp, P.link, CircleShape) else Modifier).padding(4.dp).background(inks[i], CircleShape))
    }
}

@Composable
fun QuoteSheet(id: String) {
    val s = lib
    val n = nav
    val ctx = LocalContext.current
    val q = s.quotes.find { it.optString("i") == id } ?: return
    var text by remember { mutableStateOf(q.optString("k")) }
    Sheet("مقتطف", { if (text != q.optString("k")) s.thought(id, text); n.sheet = null }) {
        Txt(q.optString("x"), 20, P.ink, font = Taha, tall = 1.9f)
        Txt(listOf(q.optString("t"), q.optString("a"), q.optString("n")).filter { it.isNotBlank() }.joinToString("، "), 13, P.amber)
        Field(text, "خاطرتك حول هذا النص", 400, multi = true) { text = it }
        Row(fill, Arrangement.spacedBy(10.dp)) {
            Big("افتح موضعه", I.AutoStories, Modifier.weight(1f)) {
                if (text != q.optString("k")) s.thought(id, text)
                s.find(q.optString("b"))?.let { n.read(it, q.optInt("p"), q.optString("x")) } ?: run { s.notice = "هذا الكتاب لم يعد متاحًا" }
            }
            Big("بطاقة", I.Image, Modifier.weight(1f), 1) { if (text != q.optString("k")) s.thought(id, text); n.sheet = null; shareCard(q.optString("x"), q.optString("t"), listOf(q.optString("a"), q.optString("n")).filter { it.isNotBlank() }.joinToString("، ")) }
        }
        Txt("احذف المقتطف", 14, Color(0xffB4483F), true, Modifier.press { s.dropQuote(id); n.sheet = null }.padding(8.dp))
    }
}

// ================================================================ صفحة الكتاب
@Composable
fun BookPage(b: Book) {
    val s = lib
    val n = nav
    val ctx = LocalContext.current
    var card by remember { mutableStateOf<ShCard?>(null) }
    var error by remember { mutableStateOf("") }
    var go by remember { mutableIntStateOf(0) }
    var tab by rememberSaveable { mutableIntStateOf(0) }
    LaunchedEffect(b.id, go) {
        if (b.sh > 0) {
            try { card = Shamela.card(b.sh); error = "" } catch (e: CancellationException) { throw e } catch (e: Exception) { error = message(e) }
            // الصفحات الأولى تصل والقارئ ينظر في الغلاف، فيفتح الكتاب بلا انتظار
            card?.let { k -> val at = s.int("pos-" + b.id) + 1; try { for (p in at..minOf(k.pages, at + 2)) Shamela.page(b.sh, p, s.int("vowels", 1) == 1) } catch (e: CancellationException) { throw e } catch (_: Exception) { } }
        }
    }
    val started = s.int("total-" + b.id) > 0
    val list = rememberLazyListState()
    val far = with(LocalDensity.current) { 250.dp.roundToPx() }
    Strip { list.firstVisibleItemIndex > 0 || list.firstVisibleItemScrollOffset > far }
    val light by tiltLight()
    val bar = WindowInsets.statusBars.asPaddingValues().calculateTopPadding()
    val white = Color.White.copy(.13f)
    LazyColumn(Modifier.fillMaxSize().background(P.bg), list, contentPadding = PaddingValues(bottom = 34.dp), verticalArrangement = Arrangement.spacedBy(18.dp)) {
        item {
            Box(fill) {
                Column(fill.dial(.5f, bar + 150.dp, 0f, 34.dp, 40) { light }.statusBarsPadding().padding(horizontal = 20.dp).padding(top = 8.dp, bottom = 52.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                    Row(fill, Arrangement.SpaceBetween) {
                        Round(I.ArrowForward, "رجوع", Color.White, white) { n.back() }
                        if (b.sh > 0) Round(I.Share, "مشاركة", Color.White, white) { shareText(ctx, "${b.title}\n${b.author}\n${Shamela.SITE}book/${b.sh}") }
                    }
                    Binding(b, Modifier.width(146.dp).offset(y = (-14).dp))
                }
                Box(Modifier.align(Alignment.BottomCenter).fillMaxWidth().height(29.dp).background(P.bg, RoundedCornerShape(topStart = 29.dp, topEnd = 29.dp)))
            }
        }
        item {
            Column(fill.then(side), Arrangement.spacedBy(4.dp), Alignment.CenterHorizontally) {
                Head(b.title, if (b.title.length > 36) 21 else 25, center = true, tall = 1.5f)
                Txt(b.author + if (b.death > 0) "، توفي سنة ${ar(b.death)} هـ" else "", 14, P.muted, center = true, mod = if (b.sh > 0) Modifier.press { n.open("author", text = b.author) } else Modifier)
            }
        }
        item {
            Row(fill.then(side), Arrangement.spacedBy(10.dp)) {
                if (b.readable) Big(if (started) "أكمل" else "اقرأ", I.AutoStories, Modifier.weight(1f)) { n.read(b) }
                else if (b.own) Big("اقرأه مع الساعة", I.HourglassTop, Modifier.weight(1f)) { n.open("focus", b) }
                if (b.sh > 0) Row(Modifier.weight(1f).heightIn(min = 50.dp).press { n.open("asking", b) }.background(P.cream, CircleShape).padding(horizontal = 16.dp), Arrangement.Center, Alignment.CenterVertically) { Icon(I.Ask, null, Modifier.size(20.dp), P.amber); Spacer(Modifier.width(9.dp)); Txt("اسأله", 15, P.amber, true, tall = 1.45f) }
                Round(if (s.saved(b)) I.Bookmark else I.BookmarkBorder, if (s.saved(b)) "محفوظ" else "احفظ", if (s.saved(b)) P.gold else P.link, size = 50) { s.save(b) }
            }
        }
        val pages = card?.pages ?: s.int("total-" + b.id).takeIf { it > 0 } ?: b.length
        if (pages > 0) item {
            val pace = s.pace(b).let { if (it > 0) it else 75 }
            Box(side) { Facts(ar(pages) to unit(pages, "صفحات", "صفحة"), hours((pages.toLong() * pace / 60).toInt().coerceAtLeast(1)) to "زمن القراءة", (if (s.int("bs-" + b.id) >= 60) hours(s.int("bs-" + b.id) / 60) to "قرأت فيه" else if (b.death > 0) ar(century(b.death)) to "القرن" else ar(b.volumes) to "الأجزاء")) }
        }
        if (pages > 0 && !s.done(b) && !b.club && !b.own) item {
            val plan = s.plan(b)
            val left = (pages - s.int("pos-" + b.id)).coerceAtLeast(1)
            Row(fill.then(side).press { n.ask("plan", b, card?.pages ?: s.int("total-" + b.id)) }.background(P.cream, CircleShape).padding(horizontal = 18.dp, vertical = 11.dp), Arrangement.spacedBy(9.dp), Alignment.CenterVertically) {
                Icon(I.HourglassTop, null, Modifier.size(18.dp), P.amber)
                Txt(if (plan != null) "نصيب اليوم من خطتك: " + pagesWord(((s.target(b) ?: 0) - s.int("pos-" + b.id)).coerceAtLeast(0)).let { if (it.startsWith("٠")) "تمّ" else it }
                    else "بوِردك " + (if (started) "تختم ما بقي في " else "تختمه في ") + daysWord(daysAt(bookMinutes(left, s.pace(b)), s.goal)).bent(), 14, P.amber, true, Modifier.weight(1f))
                Icon(I.ChevronLeft, null, Modifier.size(16.dp), P.amber.copy(.7f))
            }
        }
        if (started && !b.club) item {
            Column(side, Arrangement.spacedBy(7.dp)) { Meter(s.progress(b)); Txt(if (s.done(b)) "ختمت هذا الكتاب" else "وصلت إلى الصفحة ${ar(s.int("pos-" + b.id) + 1)} من ${ar(s.int("total-" + b.id))}", 13, P.muted) }
        }
        item {
            Row(fill.then(side), Arrangement.spacedBy(8.dp)) {
                if (b.own) Small("صفحتي", I.Flag, Modifier.weight(1f)) { n.ask("reach", b) } else Small(if (s.plan(b) != null) "خطتك" else "خطة ختم", I.EventAvailable, Modifier.weight(1f)) { n.ask("plan", b, card?.pages ?: s.int("total-" + b.id)) }
                Small("دفتر الكتاب", I.EditNote, Modifier.weight(1f)) { n.open("notebook", b) }
                Small("إلى رف", I.Shelf, Modifier.weight(1f)) { n.ask("rack", b) }
                Small(if (s.done(b)) "لم أختمه" else "ختمته", I.TaskAlt, Modifier.weight(1f)) { if (!s.done(b)) { s.finish(b, true); n.open("finished", b) } else s.finish(b, false) }
            }
        }
        if (b.sh > 0 && card != null) item { KeepLine(b, card!!.pages, fill.then(side)) }
        if (b.sh > 0) {
            item { Chips(listOf("الفهرس", "عن الكتاب", "آراء القرّاء"), tab, fill.then(side)) { tab = it } }
            if (error.isNotEmpty() && tab < 2) item { Box(side) { Oops(error) { go++ } } }
            else if (card == null && tab < 2) item { Wait("نفتح الكتاب") }
            else card?.let { k ->
                when (tab) {
                    0 -> {
                        if (k.volumes.size > 1) item {
                            LazyRow(contentPadding = PaddingValues(horizontal = 22.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                items(k.volumes) { (t, p) -> Chip(if (t.all(Char::isDigit)) "الجزء ${ar(t)}" else t, false) { n.read(b, p - 1) } }
                            }
                        }
                        item { Box(side) { Contents(b, k, -1) { n.read(b, it - 1) } } }
                    }
                    1 -> item {
                        Column(side, Arrangement.spacedBy(8.dp)) {
                            k.about.split('\n').filter { it.isNotBlank() }.forEach { line -> Txt(ar(line.trim()), 16, P.ink, font = Taha, tall = 1.85f) }
                            Forget(b)
                        }
                    }
                    else -> item { Column(side, Arrangement.spacedBy(12.dp)) { Feed(b) } }
                }
            }
        } else if (b.club) item { Column(side, Arrangement.spacedBy(12.dp)) { Section("آراء القرّاء"); Feed(b) } }
        if (b.sh > 0) {
            val same = Shamela.rows.filter { it.author == b.author && it.id != b.id }.take(14)
            val near = kin(b)
            if (near.isNotEmpty()) item { Column(Modifier.padding(top = 8.dp), Arrangement.spacedBy(12.dp)) { Box(side) { Section("شروحه وطبعاته وما يقاربه") }; ShelfRow(near, 88.dp, 22.dp) { n.open("book", it) } } }
            if (same.isNotEmpty()) item { Column(Modifier.padding(top = 8.dp), Arrangement.spacedBy(12.dp)) { Box(side) { Section("للمؤلف نفسه", "كلها") { n.open("author", text = b.author) } }; ShelfRow(same, 88.dp, 22.dp) { n.open("book", it) } } }
        }
        if (s.admin && b.sh > 0) item { Big("اجعله كتاب المبادرة", I.Event, fill.then(side), 1) { n.open("admin", b) } }
        item { Spacer(Modifier.navigationBarsPadding()) }
    }
}

@Composable
private fun Small(title: String, icon: androidx.compose.ui.graphics.vector.ImageVector, mod: Modifier, act: () -> Unit) {
    Column(mod.press(act = act).background(P.card, RoundedCornerShape(18.dp)).padding(vertical = 11.dp), Arrangement.spacedBy(3.dp), Alignment.CenterHorizontally) {
        Icon(icon, null, Modifier.size(20.dp), P.link)
        Txt(title, 12, P.ink, lines = 1)
    }
}

/** الفهرس كاملًا، والفروع تُجلب حين تُفتح. */
@Composable
fun Contents(b: Book, k: ShCard, now: Int, open: (Int) -> Unit) {
    val scope = rememberCoroutineScope()
    var extra by remember(b.id) { mutableStateOf<Map<Int, List<Chapter>>>(emptyMap()) }
    var opened by remember(b.id) { mutableStateOf(setOf<Int>()) }
    var limit by remember(b.id) { mutableIntStateOf(60) }
    val rows = ArrayList<Chapter>()
    fun walk(list: List<Chapter>) { list.forEach { c -> rows.add(c); if (c.branch in opened) extra[c.branch]?.let { walk(it) } } }
    walk(k.toc)
    if (rows.isEmpty()) { Txt("ليس لهذا الكتاب فهرس. ابدأ من أول صفحة.", 15, P.muted); return }
    val here = rows.lastOrNull { it.page <= now }
    Column(fill) {
        rows.take(limit).forEach { c ->
            val on = c === here && now > 0
            Row(fill.press { open(c.page) }.background(if (on) P.soft else Color.Transparent, RoundedCornerShape(14.dp)).padding(start = ((if (on) 12 else 0) + c.depth * 16).dp), verticalAlignment = Alignment.CenterVertically) {
                Txt(c.title, 15, if (c.depth == 0) P.ink else P.muted, on, Modifier.weight(1f).padding(vertical = 11.dp), lines = 3)
                Txt(ar(c.page), 12, P.muted)
                if (c.branch > 0) Box(Modifier.size(42.dp).press {
                    if (c.branch in opened) opened = opened - c.branch
                    else {
                        opened = opened + c.branch
                        if (c.branch !in extra) scope.launch { runCatching { Shamela.children(b.sh, c) }.onSuccess { extra = extra + (c.branch to it) }.onFailure { opened = opened - c.branch } }
                    }
                }.semantics { contentDescription = "الفروع" }, Alignment.Center) { Icon(if (c.branch in opened) I.ExpandLess else I.ExpandMore, null, Modifier.size(19.dp), tint = P.link) }
                else Spacer(Modifier.width(8.dp))
            }
            if (!on) Hair()
        }
        if (rows.size > limit) Big("بقية الفهرس ${ar(rows.size - limit)}", kind = 1, mod = fill.padding(top = 12.dp)) { limit += 150 }
    }
}

/** لمن أراد مساحة: يحذف ما حُفظ من هذا الكتاب وحده. */
@Composable
private fun Forget(b: Book) {
    val scope = rememberCoroutineScope()
    var kept by remember { mutableIntStateOf(Shamela.stored(b.sh)) }
    if (kept > 0) Txt("احذف المحفوظ منه على الهاتف (${pagesWord(kept)})", 14, P.link, true, Modifier.press { scope.launch { withContext(Dispatchers.IO) { Shamela.forget(b.sh) }; kept = 0 } }.padding(vertical = 10.dp))
}

@Composable
fun PlanSheet(b: Book, total: Int) {
    val s = lib
    val n = nav
    val plan = s.plan(b)
    val left = (total - s.int("pos-" + b.id)).coerceAtLeast(1)
    var days by remember { mutableIntStateOf(plan?.days ?: listOf(7, 14, 30, 60, 90, 180, 365).firstOrNull { left / it <= 12 } ?: 365) }
    Sheet("خطة ختم الكتاب", { n.sheet = null }) {
        if (total <= 1) { Txt("افتح الكتاب مرة واحدة لنعرف عدد صفحاته، ثم عُد إلى هنا.", 16); return@Sheet }
        val per = Math.ceil(left / days.toDouble()).toInt()
        val pace = s.pace(b).let { if (it > 0) it else 75 }
        Head("أختمه في ${daysWord(days)}", 24, P.link)
        Txt("${pagesWord(per)} كل يوم، نحو ${hours((per * pace / 60).coerceAtLeast(1))}", 15, P.ink)
        Slide(days.toFloat(), 1f..365f) { days = it.roundToInt().coerceAtLeast(1) }
        Chips(listOf("أسبوع", "شهر", "شهران", "ثلاثة أشهر", "سنة"), listOf(7, 30, 60, 90, 365).indexOf(days)) { days = listOf(7, 30, 60, 90, 365)[it] }
        Txt("إن فاتك يوم وزّعنا ما بقي على الأيام التالية. لا تتراكم عليك صفحات متأخرة.", 13, P.muted)
        Big(if (plan == null) "ابدأ الخطة" else "حدّث الخطة") { s.setPlan(b, days, total); n.sheet = null; s.notice = "نصيب اليوم ${pagesWord(per)}" }
        if (plan != null) Big("ألغِ الخطة", kind = 1) { s.dropPlan(b); n.sheet = null }
    }
}

@Composable
fun NoteSheet(b: Book) {
    val s = lib
    val n = nav
    var text by remember { mutableStateOf(s.str("note-" + b.id)) }
    fun close() { if (text != s.str("note-" + b.id)) s.note(b, text); n.sheet = null }
    Sheet("فوائدي من الكتاب", { close() }) {
        Txt(b.title, 14, P.muted)
        Field(text, "ماذا بقي معك؟", 2500, multi = true) { text = it }
        Txt("خاصة بك، لا يراها غيرك.", 13, P.muted)
        Big("تمّ") { close() }
    }
}

fun shareText(ctx: android.content.Context, text: String) {
    ctx.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text), null))
}
