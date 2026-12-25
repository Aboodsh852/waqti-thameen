package app.waqti.thameen

import android.content.*
import android.content.ClipboardManager
import androidx.compose.animation.*
import androidx.compose.animation.core.*
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.shape.*
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.*
import androidx.compose.ui.draw.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.platform.*
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.*
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.*
import kotlinx.coroutines.*

// ================================================================ ما اخترته من النص: كلمة أو جملة أو فقرة
private val stops = ".!؟?؛:\n"

fun scopeOf(text: String, at: Int, level: Int): IntRange {
    val i = at.coerceIn(0, (text.length - 1).coerceAtLeast(0))
    fun grow(stop: (Char) -> Boolean): IntRange {
        var a = i; var b = i
        while (a > 0 && !stop(text[a - 1])) a--
        while (b < text.length && !stop(text[b])) b++
        while (a < b && text[a].isWhitespace()) a++
        return a until maxOf(b, a + 1).coerceAtMost(text.length)
    }
    return when (level) {
        0 -> grow { it.isWhitespace() }.let { r -> // الكلمة بلا علامات ترقيم
            var a = r.first; var b = r.last
            fun junk(c: Char) = !c.isLetterOrDigit() && Character.getType(c) != Character.NON_SPACING_MARK.toInt()
            while (a < b && junk(text[a])) a++
            while (b > a && junk(text[b])) b--
            a..b
        }
        1 -> grow { it in stops }
        else -> text.indices
    }
}

/** أين نبحث عن الكلمة: مجموعات من أقسام الشاملة. */
private class Desk(val title: String, val cats: List<Int>)
private val desks = listOf(Desk("المعاجم", listOf(30, 29)), Desk("التفسير", listOf(3)), Desk("كتب السنّة", listOf(6)), Desk("شروح الحديث", listOf(7)), Desk("الأدب", listOf(32, 34)), Desk("كل المكتبة", emptyList()))

@Composable
fun PassageSheet(b: Book, page: ShPage, para: Int, at: Int, index: Int, pick: Pick? = null, ask: (String, String) -> Unit, close: () -> Unit) {
    val s = lib
    val n = nav
    val ctx = LocalContext.current
    val p = page.paras.getOrNull(para) ?: return
    val full = p.text
    var level by remember { mutableIntStateOf(if (pick != null) (if (pick.text.any(Char::isWhitespace)) 3 else 0) else if (at < 0) 2 else 0) }
    val range = remember(level) { scopeOf(full, at.coerceAtLeast(0), level) }
    val chosen = remember(level) { pick?.takeIf { level == 3 } ?: Pick(mapOf(index to page), Spot(index, para, range.first), Spot(index, para, range.last + 1)) }
    val text = chosen.text
    val old = s.quotes.filter { it.optString("b") == b.id && shards(it).any(chosen::meets) }
    val source = listOf(b.title, b.author, page.place).filter { it.isNotBlank() }.joinToString("، ")
    var desk by remember { mutableIntStateOf(-1) }
    Sheet("", close) {
        Row(fill, Arrangement.spacedBy(8.dp)) {
            if (pick != null) Chip("التحديد", level == 3) { level = 3; desk = -1 }
            listOf("الكلمة", "الجملة", "الفقرة").forEachIndexed { i, t -> Chip(t, level == i) { level = i; desk = -1 } }
        }
        SelectionContainer { Txt(text, if (level == 0) 30 else 20, P.ink, level == 0, font = Taha, tall = 1.8f, lines = 12) }
        Txt(source, 12, P.amber, lines = 2)
        Row(fill.horizontalScroll(rememberScrollState()), Arrangement.spacedBy(8.dp)) {
            Chip("اسأل عنها", true, I.Ask) { ask(text, "") }
            if (level == 0) Chip("معناها من المعاجم", false, I.MenuBook) { ask(text, "words") }
            else { Chip("اشرح", false, I.Explain) { ask(text, "explain") }; Chip("قارن بكتب أخرى", false, I.Compare) { ask(text, "compare") }; Chip("خرّج الحديث", false, I.Scroll) { ask(text, "hadith") } }
        }
        Row(fill, Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
            Txt("ظلّل", 15, mod = Modifier.weight(1f))
            inks.forEachIndexed { i, c ->
                Box(Modifier.size(36.dp).press { if (s.highlight(b, chosen, i)) close() }.background(c, CircleShape).semantics { contentDescription = "لون ${ar(i + 1)}" })
            }
        }
        Row(fill, Arrangement.spacedBy(8.dp)) {
            Mini("انسخ", I.ContentCopy, Modifier.weight(1f)) {
                (ctx.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager).setPrimaryClip(ClipData.newPlainText("وقتي ثمين", "$text\n[$source]"))
                s.notice = "نُسخ النص ومصدره"; close()
            }
            Mini("بطاقة", I.Image, Modifier.weight(1f)) { shareCard(text, b.title, listOf(b.author, page.place).filter { it.isNotBlank() }.joinToString("، ")); close() }
            Mini("شارك", I.Share, Modifier.weight(1f)) { shareText(ctx, "$text\n[$source]"); close() }
            if (old.isNotEmpty()) Mini("أزل", I.DeleteOutline, Modifier.weight(1f)) { old.forEach { s.dropQuote(it.optString("i")) }; close() }
        }
        Head(if (level == 0) "أين وردت هذه الكلمة؟" else "أين ورد هذا أيضًا؟", 17)
        Chips(desks.map { it.title }, desk) { desk = it }
        if (desk >= 0) {
            val term = remember(text) { Shamela.bare(text).split(Regex("[^\\p{L}\\p{N}]+")).filter { it.isNotBlank() }.take(7).joinToString(" ") }
            var hits by remember(desk, term) { mutableStateOf<List<Hit>?>(null) }
            var error by remember(desk, term) { mutableStateOf("") }
            LaunchedEffect(desk, term) { try { hits = Shamela.search(term, cats = desks[desk].cats).hits } catch (e: CancellationException) { throw e } catch (e: Exception) { error = message(e) } }
            if (error.isNotEmpty()) Txt(error, 15, P.muted)
            else if (hits == null) Wait("نبحث في ${desks[desk].title}")
            else if (hits!!.isEmpty()) Txt("لم ترد هنا. جرّب قسمًا آخر أو كلمة أقصر.", 15, P.muted)
            else hits!!.forEach { h -> HitTile(h) { close(); (Shamela.book(h.book) ?: Book("sh-${h.book}", h.title, h.author)).let { n.read(it, h.page - 1) } } }
        }
    }
}

@Composable
fun Mini(title: String, icon: androidx.compose.ui.graphics.vector.ImageVector, mod: Modifier = Modifier, act: () -> Unit) {
    Column(mod.press(act = act).background(P.card, RoundedCornerShape(16.dp)).padding(vertical = 10.dp), Arrangement.spacedBy(4.dp), Alignment.CenterHorizontally) {
        Icon(icon, null, Modifier.size(20.dp), P.link)
        Txt(title, 12, P.ink, lines = 1, tall = 1.35f)
    }
}

// ================================================================ الحواشي وتراجم الرواة
private val mark = Regex("\\(([٠-٩0-9]{1,3})\\)")

/** نص الحاشية التي تشير إليها العلامة عند هذا الموضع، إن وُجدت. */
fun footnoteAt(page: ShPage, para: Int, at: Int): String? {
    val p = page.paras.getOrNull(para)?.takeIf { !it.foot } ?: return null
    val m = mark.findAll(p.text).firstOrNull { at >= it.range.first - 1 && at <= it.range.last + 2 } ?: return null
    val feet = page.paras.filter { it.foot }.map { it.text }
    val i = feet.indexOfFirst { it.trimStart().startsWith(m.value) }
    if (i < 0) return null
    return (listOf(feet[i]) + feet.drop(i + 1).takeWhile { !mark.matchesAt(it.trimStart(), 0) }).joinToString("\n")
}

fun narratorAt(page: ShPage, para: Int, at: Int): Int? = page.paras.getOrNull(para)?.spans?.firstOrNull { it.kind.startsWith("n") && at in it.from..it.to }?.kind?.drop(1)?.toIntOrNull()

@Composable
fun FootnoteSheet(text: String, close: () -> Unit) {
    Sheet("الحاشية", close) { SelectionContainer { Txt(text, 18, P.ink, font = Taha, tall = 1.9f) } }
}

@Composable
fun NarratorSheet(id: Int, close: () -> Unit) {
    var rows by remember { mutableStateOf<List<Pair<String, String>>?>(null) }
    var error by remember { mutableStateOf("") }
    LaunchedEffect(id) { try { rows = Shamela.narrator(id) } catch (e: CancellationException) { throw e } catch (e: Exception) { error = message(e) } }
    Sheet("ترجمة الراوي", close) {
        if (error.isNotEmpty()) Txt(error, 15, P.muted)
        else rows?.let { list ->
            val facts = list.filter { it.first.isNotBlank() }
            facts.firstOrNull()?.let { Head(it.second, 21) }
            Column(fill, Arrangement.spacedBy(12.dp)) { facts.drop(1).forEach { (k, v) -> Column { Txt(k, 13, P.link, true); Txt(v, 16, P.ink, font = Taha, tall = 1.75f) } } }
            val said = list.filter { it.first.isBlank() }
            if (said.isNotEmpty()) { Head("أقوال العلماء فيه", 17); said.take(24).forEach { Tile(gap = 4) { Txt(it.second, 16, P.ink, font = Taha, tall = 1.75f) } } }
        } ?: Wait("نجلب الترجمة")
    }
}

// ================================================================ مراجعة المقتطفات
@Composable
fun Review() {
    val s = lib
    val n = nav
    val list = remember { s.due() }
    var i by remember { mutableIntStateOf(0) }
    var open by remember { mutableStateOf(false) }
    Page("مراجعة المقتطفات") {
        val q = list.getOrNull(i)
        if (q == null) {
            Column(fill.padding(top = 70.dp), Arrangement.spacedBy(14.dp), Alignment.CenterHorizontally) {
                Cased(150, 206) { HourglassView(myGlass(), 1f, Modifier.size(112.dp, 181.dp), false) }
                Head(if (list.isEmpty()) "لا شيء للمراجعة اليوم" else "راجعت ${ar(list.size)}", 21, center = true)
                Txt("يعود إليك كل مقتطف بعد يوم، ثم ثلاثة، ثم أسبوع، وتتباعد المدة كلما رسخ.", 15, P.muted, center = true)
                Big("رجوع", kind = 1, mod = Modifier) { n.back() }
            }
        } else {
            Meter(i.toFloat() / list.size)
            AnimatedContent(i, label = "card", transitionSpec = { (slideInHorizontally(tween(320)) { -it } + fadeIn()) togetherWith (slideOutHorizontally(tween(280)) { it } + fadeOut()) }) { k ->
                val x = list.getOrNull(k) ?: return@AnimatedContent
                val words = x.optString("x").split(' ')
                Tile(fill.press { open = true }, pad = 24, gap = 14) {
                    Txt(x.optString("t"), 14, P.link, true)
                    Txt(if (open) x.optString("x") else words.take((words.size / 3).coerceIn(3, 12)).joinToString(" ") + " …", 23, P.ink, font = Taha, tall = 1.95f)
                    if (!open) Txt("تذكّر بقيته، ثم المس البطاقة", 14, P.muted)
                    else {
                        if (x.optString("k").isNotBlank()) Txt(x.optString("k"), 15, P.link)
                        Txt(listOf(x.optString("a"), x.optString("n")).filter { it.isNotBlank() }.joinToString("، "), 13, P.muted)
                    }
                }
            }
            if (open) Row(fill, Arrangement.spacedBy(10.dp)) {
                Big("أعده غدًا", I.Refresh, Modifier.weight(1f), 1) { s.reviewed(q.optString("i"), false); open = false; i++ }
                Big("رسخ", I.Check, Modifier.weight(1f)) { s.reviewed(q.optString("i"), true); open = false; i++ }
            }
        }
    }
}

// ================================================================ الكتاب الورقي والرفوف الخاصة والمؤلف
@Composable
fun OwnBookSheet(close: () -> Unit, made: (Book) -> Unit) {
    val s = lib
    var t by remember { mutableStateOf("") }
    var a by remember { mutableStateOf("") }
    var p by remember { mutableStateOf("") }
    Sheet("كتاب ورقي", close) {
        Txt("أضف كتابًا من مكتبتك في البيت، وتابع وقتك وصفحاتك فيه.", 15, P.muted)
        Field(t, "عنوان الكتاب", 120) { t = it }
        Field(a, "المؤلف", 80) { a = it }
        Field(p, "عدد الصفحات", 5, keyboard = KeyboardType.Number) { p = it.filter(Char::isDigit) }
        Big("أضف الكتاب", I.Add, enabled = t.isNotBlank()) { made(s.own(t.trim(), a.trim(), p.toIntOrNull() ?: 0)) }
    }
}

@Composable
fun ReachSheet(b: Book) {
    val s = lib
    val n = nav
    var p by remember { mutableStateOf("") }
    Sheet("أين وصلت؟", { n.sheet = null }) {
        Field(p, if (b.length > 0) "رقم الصفحة من ${ar(b.length)}" else "رقم الصفحة", 5, keyboard = KeyboardType.Number) { p = it.filter(Char::isDigit) }
        Big("احفظ", enabled = p.isNotBlank()) { s.reach(b, p.toInt()); n.sheet = null }
    }
}

@Composable
fun RackSheet(b: Book) {
    val s = lib
    val n = nav
    var name by remember { mutableStateOf("") }
    Sheet("أضِفه إلى رف", { n.sheet = null }) {
        s.racks.forEach { r -> Pick(I.Shelf, r.name, booksWord(r.books.size).let { if (r.books.isEmpty()) "فارغ" else it }, b.id in r.books) { s.rack(r.name, b) } }
        Field(name, "اسم رف جديد، مثل «قراءات الشتاء»", 40) { name = it }
        Big("أنشئ الرف وأضِف الكتاب", I.Add, kind = if (name.isBlank()) 1 else 0, enabled = name.isNotBlank()) { s.rack(name.trim(), b); name = "" }
    }
}

@Composable
fun AuthorPage(name: String) {
    val s = lib
    val list = remember(s.ready) { Shamela.rows.filter { it.author == name } }
    val d = list.maxOfOrNull { it.death } ?: 0
    Page(name, line = listOfNotNull(if (d > 0) "توفي سنة ${ar(d)} هـ" else null, booksWord(list.size)).joinToString("، "), gap = 0) {
        list.take(120).forEach { BookLine(it) }
    }
}

/** كتب قريبة: شروح الكتاب نفسه ومختصراته وطبعاته. */
fun kin(b: Book): List<Book> {
    val core = normalize(b.title.substringBefore(" - ").substringBefore(" = ").substringBefore(" ط ").substringBefore(" ت ")).removePrefix("كتاب ").trim()
    if (core.length < 5) return emptyList()
    return Shamela.find(core, 14).filter { it.id != b.id }
}
