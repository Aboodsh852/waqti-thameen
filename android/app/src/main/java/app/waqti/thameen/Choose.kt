package app.waqti.thameen

import androidx.compose.animation.*
import androidx.compose.animation.core.*
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.*
import androidx.compose.material3.Icon
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.*
import androidx.compose.ui.draw.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.*
import androidx.compose.ui.unit.*

/** كتاب مختار: مجاله، ودرجته من السهل (١) إلى المتين (٣)، وسطر يصفه. القائمة في picks.tsv، وهي نفسها في الآيفون. */
class Choice(val id: Int, val hall: Int, val level: Int, val line: String)

fun choices(text: String) = text.lineSequence().map { it.split('\t') }.filter { it.size == 4 }
    .mapNotNull { f -> f[0].toIntOrNull()?.let { Choice(it, f[1].toIntOrNull() ?: 0, (f[2].toIntOrNull() ?: 2).coerceIn(1, 3), f[3]) } }.toList()

/** دقائق قراءة الكتاب بالسرعة المعتادة، أو بسرعة القارئ فيه إن عُرفت. */
fun bookMinutes(pages: Int, pace: Int = 0) = (pages.toLong() * (if (pace > 0) pace else 75) / 60).toInt().coerceAtLeast(1)
/** ٠ أي طول، ١ إلى ساعتين ونصف، ٢ إلى خمس ساعات، ٣ ما فوقها. */
fun lengthClass(minutes: Int) = if (minutes <= 150) 1 else if (minutes <= 300) 2 else 3
fun daysAt(minutes: Int, goal: Int) = (minutes + goal - 1) / goal.coerceAtLeast(1)
val lengths = listOf("أي طول", "قصير", "متوسط", "طويل")

@Composable
fun rememberChoices(): List<Choice> {
    val ctx = LocalContext.current
    return remember { runCatching { choices(ctx.assets.open("picks.tsv").bufferedReader().use { it.readText() }) }.getOrDefault(emptyList()) }
}

/** «اختر لي كتابًا»: سؤالان، ثم كتاب واحد لا قائمة طويلة. */
@Composable
fun ChoosePage() {
    val s = lib
    val n = nav
    val all = rememberChoices()
    var hall by rememberSaveable { mutableIntStateOf(-1) }
    var length by rememberSaveable { mutableIntStateOf(0) }
    var turn by rememberSaveable { mutableIntStateOf(0) }
    val list = remember(all, s.ready, hall, length, s.day) {
        if (!s.ready) emptyList() else all.mapNotNull { c -> Shamela.book(c.id)?.let { c to it } }
            .filter { (c, b) -> (hall < 0 || c.hall == hall) && (length == 0 || lengthClass(bookMinutes(b.length)) == length) && !s.done(b) }
            .shuffled(kotlin.random.Random(s.day.toEpochDay()))
            // ما لم يفتحه القارئ أولى بالاقتراح، ثم ما وافق ميوله إن قالها
            .sortedBy { (c, b) -> (if (s.progress(b) > 0f) 100 else 0) + (if (hall < 0 && s.taste.likes.isNotEmpty() && c.hall !in s.taste.likes) 20 else 0) + away(c.level, bookMinutes(b.length), if (length == 0) s.taste else Taste(reader = s.taste.reader)) }
    }
    Page("اختر لي كتابًا", line = "قل لنا ما تحب وكم يطول، ونقترح كتابًا واحدًا", gap = 14) {
        Txt("ماذا تحب أن تقرأ؟", 14, P.muted)
        Row(Modifier.layoutWide(20.dp).horizontalScroll(rememberScrollState()).padding(horizontal = 20.dp), Arrangement.spacedBy(8.dp)) {
            Chip("أي مجال", hall < 0) { hall = -1; turn = 0 }
            halls.forEachIndexed { i, h -> Chip(h.title, hall == i) { hall = i; turn = 0 } }
        }
        Txt("كم يطول؟", 14, P.muted)
        Chips(lengths, length) { length = it; turn = 0 }
        Spacer(Modifier.height(2.dp))
        if (list.isEmpty()) {
            if (s.ready) Tile { Txt("ليس في المختارات كتاب بهذا الطول في هذا المجال.", 15, P.muted); Big("أي طول", kind = 1) { length = 0; turn = 0 } }
        } else AnimatedContent(list[turn % list.size], label = "choice", transitionSpec = {
            (fadeIn(tween(320)) + slideInHorizontally(tween(360, easing = FastOutSlowInEasing)) { -it / 9 }) togetherWith (fadeOut(tween(160)) + slideOutHorizontally(tween(240)) { it / 9 })
        }) { (c, b) -> Proposal(c, b, if (list.size > 1) ({ turn++ }) else null) }
        Line(I.LocalLibrary, "تصفّح المكتبة كلها", if (s.ready) booksWord(Shamela.rows.size) else "") { n.go(1) }
    }
}

@Composable
private fun Proposal(c: Choice, b: Book, other: (() -> Unit)?) {
    val s = lib
    val n = nav
    val shape = RoundedCornerShape(26.dp)
    val color = if (P.dark) P.card else Color(0xFFF8F5EC)
    val minutes = bookMinutes(b.length, s.pace(b))
    Column(fill.clip(shape).background(Brush.verticalGradient(listOf(color, P.bg, color))).border(1.dp, P.amber.copy(.17f), shape).padding(horizontal = 18.dp, vertical = 22.dp),
        Arrangement.spacedBy(6.dp), Alignment.CenterHorizontally) {
        Binding(b, Modifier.width(126.dp).shadow(12.dp, RoundedCornerShape(5.dp)).press { n.open("book", b) })
        Spacer(Modifier.height(10.dp))
        Head(b.title.substringBefore(" - ").substringBefore(" = "), 23, center = true, lines = 3)
        Txt(b.author, 14, P.muted, center = true, lines = 1)
        Txt(c.line, 17, P.ink, center = true, font = Taha, tall = 1.75f, mod = Modifier.padding(horizontal = 6.dp, vertical = 4.dp))
        Row(Modifier.background(P.soft, CircleShape).padding(horizontal = 15.dp, vertical = 8.dp).semantics(true) {}, Arrangement.spacedBy(7.dp), Alignment.CenterVertically) {
            Icon(I.HourglassTop, null, Modifier.size(16.dp), P.link)
            Txt("بوِردك تختمه في ${daysWord(daysAt(minutes, s.goal)).bent()}", 13, P.link, true)
        }
        Txt("${pagesWord(b.length)}، نحو ${roughly(minutes)}", 13, P.muted)
        Spacer(Modifier.height(8.dp))
        Row(fill, Arrangement.spacedBy(10.dp)) {
            Big(if (s.progress(b) > 0f) "أكمل القراءة" else "ابدأ القراءة", I.AutoStories, Modifier.weight(1f)) { n.read(b) }
            if (other != null) Round(I.Refresh, "اقترح غيره", size = 50, act = other)
            Round(if (s.saved(b)) I.Bookmark else I.BookmarkBorder, if (s.saved(b)) "محفوظ" else "احفظه لوقت آخر", if (s.saved(b)) P.gold else P.link, size = 50) { s.save(b); if (s.saved(b)) s.notice = "حُفظ في كتبك" }
        }
    }
}

/** المدخل إلى الاقتراح: ثلاثة أغلفة وسطر. */
@Composable
fun ChooseLine(title: String = "اختر لي كتابًا", line: String = "سؤالان، ثم كتاب يناسب وقتك", act: (() -> Unit)? = null) {
    val s = lib
    val n = nav
    val all = rememberChoices()
    val three = remember(all, s.ready, s.day) { if (!s.ready || all.isEmpty()) emptyList() else all.shuffled(kotlin.random.Random(s.day.toEpochDay())).mapNotNull { Shamela.book(it.id) }.distinctBy { clothOf(it).a }.take(3) }
    Row(fill.heightIn(min = 84.dp).press { act?.invoke() ?: n.open("choose") }.clip(RoundedCornerShape(24.dp)).clockHorizon(s.sky, .84f, .3f, true, allWords, null).padding(start = 18.dp, end = 14.dp).semantics(true) {},
        Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
        Column(Modifier.weight(1f).padding(vertical = 14.dp), Arrangement.spacedBy(2.dp)) {
            Head(title, 19, Color.White)
            Txt(line, 13, Color.White.copy(.86f), lines = 2)
        }
        Box(Modifier.size(86.dp, 66.dp)) {
            three.forEachIndexed { i, b -> Binding(b, Modifier.align(Alignment.Center).offset(x = ((i - 1) * 21).dp, y = (if (i == 1) 0 else 4).dp).rotate((i - 1) * -9f).width(40.dp)) }
        }
        Icon(I.ChevronLeft, null, Modifier.size(19.dp), P.honey)
    }
}
