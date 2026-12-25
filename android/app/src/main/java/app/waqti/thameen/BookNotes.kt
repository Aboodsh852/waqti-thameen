package app.waqti.thameen

import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.shape.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.*
import androidx.compose.ui.draw.*
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.*
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.*
import kotlinx.coroutines.*
import org.json.JSONObject

private fun reference(q: JSONObject) = q.optString("n").ifBlank { "ص " + ar(q.optInt("p") + 1) }

fun notebookText(book: Book, note: String, quotes: List<JSONObject>, marks: List<Int>): String = buildString {
    appendLine(book.title)
    if (book.author.isNotBlank()) appendLine(book.author)
    if (note.isNotBlank()) { appendLine(); appendLine(note.trim()) }
    quotes.sortedBy { it.optInt("p") }.forEach { q ->
        appendLine()
        appendLine("«" + q.optString("x") + "»")
        appendLine(reference(q))
        if (q.optString("k").isNotBlank()) appendLine(q.optString("k"))
    }
    if (marks.isNotEmpty()) {
        appendLine()
        append("الفواصل  ·  " + marks.joinToString("، ") { ar(it + 1) })
    }
}.trim()

@Composable
fun BookNotes(b: Book) {
    val s = lib
    val n = nav
    val ctx = LocalContext.current
    val pad = Modifier.padding(horizontal = 20.dp)
    val note = s.str("note-" + b.id)
    val marks = s.markers(b)
    val quotes = remember(b.id, s.quotes) {
        s.quotes.filter { it.optString("b") == b.id }.sortedWith(compareBy({ it.optInt("p") }, { it.optInt("q") }, { it.optInt("s") }))
    }
    val pos = s.int("pos-" + b.id)
    val empty = quotes.isEmpty() && note.isBlank() && marks.isEmpty()
    var query by rememberSaveable { mutableStateOf("") }
    var color by rememberSaveable { mutableIntStateOf(-1) }
    val key = normalize(query)
    val visible = quotes.filter {
        (color < 0 || it.optInt("c") == color) && (key.isEmpty() ||
            normalize(it.optString("x") + " " + it.optString("k") + " " + reference(it)).contains(key))
    }
    val list = rememberLazyListState()
    Strip(list)
    LazyColumn(Modifier.fillMaxSize().background(P.bg), list, contentPadding = PaddingValues(bottom = 48.dp), verticalArrangement = Arrangement.spacedBy(17.dp)) {
        item {
            Box(fill.background(P.night)) {
                HourDial(Modifier.matchParentSize().clipToBounds(), s.progress(b))
                Column(fill.statusBarsPadding().padding(start = 20.dp, end = 20.dp, top = 12.dp, bottom = 28.dp), Arrangement.spacedBy(22.dp)) {
                    Row(fill, Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                        Round(I.ArrowForward, "رجوع", Color.White, Color.White.copy(.13f)) { n.back() }
                        Head("دفتر الكتاب", 21, Color.White, Modifier.weight(1f))
                        if (!empty) Round(I.Share, "مشاركة الدفتر كاملًا", Color.White, Color.White.copy(.13f)) {
                            shareText(ctx, notebookText(b, note, quotes, marks))
                        }
                    }
                    Row(fill, Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                        Column(Modifier.weight(1f), Arrangement.spacedBy(7.dp)) {
                            Head(b.title, 22, Color.White, lines = 2)
                            if (b.author.isNotBlank()) Txt(b.author, 13, Color.White.copy(.8f), lines = 1)
                            Txt("مقتطفات  " + ar(quotes.size) + "    ·    فواصل  " + ar(marks.size), 14, P.honey, true)
                            Txt("تابع من ص " + ar(pos + 1) + "  ←", 14, Color.White, true,
                                Modifier.press { n.read(b) }.background(Color.White.copy(.13f), CircleShape).padding(horizontal = 14.dp, vertical = 7.dp))
                        }
                        Binding(b, Modifier.width(94.dp).shadow(9.dp, RoundedCornerShape(5.dp)))
                    }
                }
            }
        }
        item {
            Column(pad, Arrangement.spacedBy(10.dp)) {
                Section("فوائدي", if (note.isBlank()) "اكتب فائدة" else "تعديل") { n.ask("note", b) }
                Column(fill.press { n.ask("note", b) }.background(P.cream, round).drawBehind {
                    val gap = 34.sp.toPx()
                    var y = 16.dp.toPx() + gap
                    while (y < size.height) {
                        drawLine(P.amber.copy(.12f), Offset(0f,y), Offset(size.width,y), 1.dp.toPx())
                        y += gap
                    }
                    val x = size.width - 21.dp.toPx()
                    drawLine(P.amber.copy(.3f),Offset(x,0f),Offset(x,size.height),1.dp.toPx())
                }.padding(start = 34.dp, end = 15.dp, top = 16.dp, bottom = 17.dp)) {
                    Txt(note.ifBlank { "دوّن هنا ما تريد تذكّره من الكتاب…" }, 19, if (note.isBlank()) P.muted else P.ink,
                        font = Taha, tall = 34f/19f, lines = 6)
                }
            }
        }
        if (marks.isNotEmpty()) item {
            Column(pad, Arrangement.spacedBy(9.dp)) {
                Section("فواصلي")
                LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    items(marks) { p ->
                        Row(Modifier.press { n.read(b,p) }.background(P.soft, RoundedCornerShape(14.dp)).padding(horizontal = 14.dp, vertical = 10.dp),
                            Arrangement.spacedBy(7.dp), Alignment.CenterVertically) {
                            Icon(I.Bookmark, null, Modifier.size(17.dp), P.link)
                            Txt("ص " + ar(p + 1), 15, P.link, true)
                        }
                    }
                }
            }
        }
        item { Box(pad) { Section("مقتطفاتي") } }
        if (quotes.isEmpty()) item {
            Txt(if (b.pdf) "احفظ فاصلًا أعلى الصفحة لتصل إليها من دفترك." else "اضغط مطوّلًا على النص ثم اسحب لتحدّد ما شئت، وظلّله لتكتب خاطرتك حوله.", 15, P.muted, mod = pad)
        }
        if (quotes.size >= 2) item {
            Column(pad, Arrangement.spacedBy(9.dp)) {
                Field(query, "ابحث في المقتطفات والخواطر", icon = I.Search) { query = it }
                val used = quotes.map { it.optInt("c") }.filter { it in inks.indices }.distinct()
                if (used.size > 1) Row(fill.horizontalScroll(rememberScrollState()), Arrangement.spacedBy(7.dp), Alignment.CenterVertically) {
                    Chip("الكل",color == -1) { color = -1 }
                    val labels = listOf("ذهبي","فيروزي","أخضر","خوخي")
                    used.forEach { i ->
                        Box(Modifier.press { color = if (color == i) -1 else i }.background(inks[i], CircleShape)
                            .border(if (color == i) 2.dp else 0.dp, if (color == i) P.link else Color.Transparent, CircleShape)
                            .padding(horizontal = 13.dp, vertical = 9.dp)) { Txt(labels[i],13,P.night,true) }
                    }
                }
            }
        }
        if (quotes.isNotEmpty() && visible.isEmpty()) item { Txt("لا توجد مقتطفات مطابقة.", 15, P.muted, mod = pad) }
        items(visible, key = { it.optString("i") }) { q ->
            val ink = inks[q.optInt("c").coerceIn(inks.indices)]
            Tile(pad.fillMaxWidth(), gap = 8, act = { n.ask("quote", text = q.optString("i")) }) {
                Row(fill, Arrangement.spacedBy(9.dp), Alignment.CenterVertically) {
                    Box(Modifier.size(12.dp).background(ink,CircleShape))
                    Txt(reference(q),13,P.link,true,Modifier.weight(1f))
                    Txt("افتح موضعه  ←",13,P.link,true,Modifier.press { n.read(b,q.optInt("p"),q.optString("x")) }.padding(6.dp))
                }
                Txt(q.optString("x"),19,P.ink,font=Taha,tall=1.85f)
                if (q.optString("k").isNotBlank()) {
                    HorizontalDivider(color = P.line)
                    Txt(q.optString("k"),15,P.muted)
                }
            }
        }
        item { Spacer(Modifier.navigationBarsPadding()) }
    }
}
