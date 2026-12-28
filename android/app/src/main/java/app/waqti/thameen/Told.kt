package app.waqti.thameen

import android.content.*
import android.content.ClipboardManager
import androidx.compose.animation.*
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.*
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.*
import androidx.compose.ui.draw.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.platform.*
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.*
import androidx.compose.ui.unit.*
import org.json.JSONObject

// ================================================================ أجوبة الأدوات: القرآن والحديث والأعلام والمعاني والمواريث والصفحة
/** ما يقال حين لا تجد الأداة شيئًا في الصفحة. */
internal val missing = mapOf("words" to "لا كلمة غريبة في هذه الصفحة", "hadith" to "لا حديث في هذه الصفحة", "people" to "لا نعرف أحدًا من المذكورين هنا")

private fun heading(r: Reply) = when (r.kind) {
    "quran" -> "من المصحف وتفاسيره"
    "hadith" -> if (r.hadith.isNotBlank()) "معنى الحديث" else "أحاديث الصفحة"
    "saying" -> if (r.grade.isNotBlank() || r.points.any { it.kind == "grade" }) "ما قاله أهل الحديث" else if (r.saying.isBlank() && r.level != "sure") "مواضع قريبة من بحثك" else "من قائلها؟"
    "people" -> "ترجمته"
    "words" -> "معناها"
    "summary" -> "زبدة الصفحة بلفظها"
    "explain" -> "شرحها من الكتب"
    "page" -> "الجواب في صفحتك"
    "compare" -> "بين هذه الصفحة وغيرها"
    else -> "جواب مسألتك"
}

/** جواب أداة. كل نص فيه منقول، ومعه مصدره. */
@Composable
internal fun Told(q: JSONObject, r: Reply, open: (Cite) -> Unit) {
    val s = lib
    val n = nav
    val ctx = LocalContext.current
    if (r.kind == "heirs") { Shares(r) } else {
        r.verses.forEach { VerseCard(it) }
        if (r.hadith.isNotBlank()) Column(fill.background(P.cream, RoundedCornerShape(22.dp)).padding(horizontal = 18.dp, vertical = 15.dp), Arrangement.spacedBy(8.dp)) {
            SelectionContainer { Txt(r.hadith, 20, P.ink, font = Taha, tall = 1.9f) }
            if (r.grade.isNotBlank()) Verdict(r.grade)
        }
        if (r.saying.isNotBlank()) Column(fill.background(P.cream, RoundedCornerShape(22.dp)).padding(horizontal = 18.dp, vertical = 14.dp)) { Txt("«" + r.saying + "»", 20, P.ink, font = Taha, tall = 1.85f, center = true, mod = fill) }
        r.own?.let { Column(fill, Arrangement.spacedBy(9.dp)) { Section("قول هذه الصفحة"); if (r.issue.isNotBlank()) Txt(r.issue, 14, P.muted); Quoted(it, open) } }
        if (r.lead.isNotBlank()) LeadCard(r, open)
    }
    val rows: @Composable (String, List<Point>) -> Unit = { title, list ->
        if (list.isNotEmpty()) Column(fill, Arrangement.spacedBy(10.dp)) {
            if (title.isNotBlank()) Section(title)
            list.forEach { p ->
                // عنوان البند: الكلمة أو العَلَم أو اسم المذهب، وتحته نصه من كتابه
                if (p.text.isNotBlank() && p.text != title) Row(fill.padding(top = 4.dp), Arrangement.spacedBy(9.dp), Alignment.CenterVertically) {
                    Txt(p.text, if (p.kind == "word" || p.kind == "person") 17 else 14, P.link, true, Modifier.weight(1f, false), tall = 1.6f)
                    if (p.verdict.isNotBlank()) Verdict(p.verdict)
                }
                if (p.note.isNotBlank()) Txt(p.note, 13, P.muted, tall = 1.65f)
                p.cites.forEach { Quoted(it, open) }
            }
        }
    }
    val of = { kind: String -> r.points.filter { it.kind == kind } }
    rows("", of("line"))
    rows("", of("word"))
    rows("", of("person"))
    rows("", of("hadith"))
    rows("معاني الكلمات", of("words"))
    of("rest").groupBy { it.text }.forEach { (title, list) -> rows(title.ifBlank { "تتمة الجواب" }, list) }
    rows(if (r.kind == "heirs") "الدليل" else "الدليل", of("proof"))
    rows("يخالف ما في الصفحة", of("against"))
    rows("على ما في الصفحة أو يزيده", of("with"))
    rows("أحكام العلماء عليه", of("grade"))
    rows("مواضع وروده", of("place"))
    rows("عند المذاهب", of("school"))
    rows(when (r.kind) { "words" -> "في المعاجم الأخرى"; "people" -> "في كتب التراجم"; "quran" -> "من التفاسير"; "hadith" -> "من الشروح"; else -> "من كتب أخرى" }, of("book"))
    rows("", of("other"))
    rows("للاستئناس: من الفتاوى المعاصرة", of("fatwa"))
    Row(fill.background(P.soft, round).padding(horizontal = 13.dp, vertical = 11.dp), Arrangement.spacedBy(9.dp), Alignment.CenterVertically) {
        Icon(I.Verified, null, Modifier.size(21.dp), P.link)
        Txt((if (r.kind == "kin") "الحكم محسوب من درجات القرابة والرضاع، لا رأي فيه للذكاء الاصطناعي." else if (r.kind == "heirs") "القسمة حساب من قواعد الفرائض، لا رأي فيه للذكاء الاصطناعي." else if (r.kind == "quran" && r.points.isEmpty() && r.verses.isEmpty()) "عدد من المصحف نفسه." else "النصوص منقولة من مصادرها بلفظها.") + if (r.free) " ولم يُخصم هذا من أسئلتك." else "", 12, P.muted, mod = Modifier.weight(1f), tall = 1.6f)
    }
    Row(fill, Arrangement.spacedBy(8.dp)) {
        Chip("انسخ مع المصادر", false, I.ContentCopy) { (ctx.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager).setPrimaryClip(ClipData.newPlainText("وقتي ثمين", spoken(titleOf(q), r))); s.notice = "نُسخ الجواب ومصادره" }
        Chip("شارك", false, I.Share) { shareText(ctx, spoken(titleOf(q), r)) }
    }
    if (r.follow.isNotEmpty()) Column { Section("مسائل قريبة"); r.follow.forEach { f -> Line(I.Ask, f) { n.open("answer", text = question(f).toString()) } } }
    if (r.kind == "heirs") Txt("راجع المحكمة أو أهل العلم قبل القسمة: قد يكون في الورثة أو الديون أو الوصايا ما لم يُذكر هنا.", 12, P.muted, tall = 1.7f)
    FlagAnswer(q, r)
}

/** الجواب نفسه في بطاقته، ومن أي كتاب هو. */
@Composable
private fun LeadCard(r: Reply, open: (Cite) -> Unit) {
    val sure = r.level == "sure"
    Column(fill.background(if (P.dark) Brush.verticalGradient(listOf(P.soft, P.card)) else Brush.verticalGradient(listOf(Color(0xffFFFCF3), P.cream)), RoundedCornerShape(26.dp))
        .border(1.2.dp, if (sure) goldLeaf else SolidColor(P.line), RoundedCornerShape(26.dp)).padding(horizontal = 18.dp, vertical = 16.dp), Arrangement.spacedBy(11.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(26.dp).background(if (sure) goldLeaf else SolidColor(P.soft), CircleShape), Alignment.Center) { Icon(if (sure && !r.split) I.Check else I.AutoStories, null, Modifier.size(16.dp), if (sure) Color(0xff3A2903) else P.link) }
            Txt(if (r.split) "اختلف فيه العلماء" else heading(r), 14, if (sure) P.amber else P.link, true)
        }
        if (r.beyond.isNotBlank()) Txt(r.beyond, 13, P.muted, tall = 1.65f)
        if (r.word.isNotBlank() || r.name.isNotBlank()) Head(r.word.ifBlank { r.name }, 24)
        if (r.years.isNotBlank()) Txt(r.years, 13, P.amber, true)
        SelectionContainer { Txt(r.lead, 20, P.ink, font = Taha, tall = 1.9f) }
        if (r.note.isNotBlank()) Txt(r.note, 13, P.muted, tall = 1.65f)
        r.from?.let { c ->
            val browser = LocalUriHandler.current
            Row(fill.press(c.opens) { if (c.here || c.book > 0 && c.page > 0) open(c) else if (c.url.startsWith("https://")) runCatching { browser.openUri(c.url) } }.padding(top = 2.dp), Arrangement.spacedBy(9.dp), Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) { Txt(c.title, 13, P.ink, true, lines = 2, tall = 1.5f); if (c.house.isNotBlank()) Txt(c.house.held(), 12, P.amber, tall = 1.5f); if (c.via.isNotBlank()) Txt("عن " + c.via, 12, P.muted, tall = 1.5f) }
                if (c.opens) { Txt(if (c.here) "في صفحتك" else if (c.book > 0) "افتح الكتاب" else "المصدر", 12, P.link, true); Icon(I.ChevronLeft, null, Modifier.size(15.dp), P.link) }
            }
        }
    }
}

/** آية برسم المصحف. ورقمها تحتها بخط الواجهة: خط حفص يقلب أرقام زخرفته خارج برامجه. */
@Composable
private fun VerseCard(v: Verse) {
    Column(fill.background(P.cream, RoundedCornerShape(22.dp)).padding(horizontal = 18.dp, vertical = 16.dp).semantics(mergeDescendants = true) {}, Arrangement.spacedBy(9.dp), Alignment.CenterHorizontally) {
        SelectionContainer { Text(v.text, fill, color = P.ink, fontSize = 23.sp, lineHeight = 46.sp, fontFamily = Hafs, textAlign = TextAlign.Center) }
        Txt("سورة ${v.name}، الآية ${ar(v.aya)}", 12, P.amber, true)
    }
}

/** حكم على حديث: لونه من معناه، ولفظه يقوله أيضًا. */
@Composable
private fun Verdict(text: String) {
    val weak = Regex("ضعيف|موضوع|منكر|باطل|لا أصل|واه").containsMatchIn(text)
    val rust = if (P.dark) Color(0xffF0A58C) else Color(0xff9C3D22)
    Box(Modifier.background((if (weak) rust else P.link).copy(.11f), CircleShape).padding(horizontal = 11.dp, vertical = 4.dp)) { Txt(text.trimEnd('.'), 12, if (weak) rust else P.link, true, tall = 1.5f) }
}

// ---------------------------------------------------------------- المواريث
private val tints get() = if (P.dark) listOf(Color(0xff79CFD6), Color(0xffF3DDA0), Color(0xff4FA3AC), Color(0xffD9AE45), Color(0xffA9DDE1), Color(0xffB98F37)) else listOf(Color(0xff0B5C65), Color(0xffD9AE45), Color(0xff1F8791), Color(0xffA97C1C), Color(0xff6FB4BA), Color(0xffE9CF8A))

private fun head(e: Heir) = if (e.n > 1) "${e.who} (${ar(e.n)})" else e.who
private fun percent(x: Float) = ar(if (x % 1f < .005f) "%.0f".format(java.util.Locale.ROOT, x) else "%.2f".format(java.util.Locale.ROOT, x).trimEnd('0')).replace('.', '٫') + "٪"

/** قسمة التركة: شريط بمقدار كل نصيب، ثم صف لكل وارث بفرضه وسببه وسهامه وماله. */
@Composable
private fun Shares(r: Reply) {
    val d = r.division ?: return
    Column(fill.background(if (P.dark) Brush.verticalGradient(listOf(P.soft, P.card)) else Brush.verticalGradient(listOf(Color(0xffFFFCF3), P.cream)), RoundedCornerShape(26.dp)).border(1.2.dp, goldLeaf, RoundedCornerShape(26.dp)).padding(horizontal = 18.dp, vertical = 16.dp), Arrangement.spacedBy(13.dp)) {
        Txt("قسمة التركة", 14, P.amber, true)
        if (r.sum.isNotBlank()) Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(6.dp)) { Head(r.sum, 28); Txt(r.unit, 14, P.muted, mod = Modifier.padding(bottom = 4.dp)) }
        if (d.total > 0) Txt("أصل المسألة ${ar(d.total)}", 13, P.muted)
        Portions(d.heirs)
        if (d.heirs.isEmpty()) Txt(r.lead, 17, P.ink, tall = 1.75f)
        d.heirs.forEachIndexed { i, e -> HeirRow(e, tints[i % tints.size], d.total, r.unit) }
        if (r.note.isNotBlank()) Txt(r.note, 13, P.muted, tall = 1.65f)
    }
    if (d.barred.isNotEmpty() || r.womb.isNotEmpty()) Column(fill, Arrangement.spacedBy(7.dp)) {
        Section("من لا يرث هنا")
        d.barred.forEach { (who, why) -> Row(fill, Arrangement.spacedBy(8.dp)) { Txt(who, 15, P.ink, true); Txt(why, 14, P.muted, mod = Modifier.weight(1f)) } }
        if (r.womb.isNotEmpty()) Txt(r.womb.joinToString("، ") + ": من ذوي الأرحام أو الأصهار، فلا نصيب لهم مع هؤلاء الورثة.", 14, P.muted, tall = 1.7f)
    }
    if (r.notes.isNotEmpty()) Column(fill, Arrangement.spacedBy(6.dp)) { Section("انتبه"); r.notes.forEach { Txt(it, 14, P.muted, tall = 1.7f) } }
    r.other?.let { o ->
        var all by rememberSaveable(o.name) { mutableStateOf(false) }
        Column(fill.background(P.card, round).padding(horizontal = 16.dp, vertical = 13.dp).animateContentSize(), Arrangement.spacedBy(11.dp)) {
            Row(fill.press { all = !all }, Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) { Txt("وفيها قول آخر", 12, P.muted); Txt(o.name, 15, P.link, true) }
                Icon(I.ExpandMore, if (all) "أخفِ القسمة الأخرى" else "اعرض القسمة الأخرى", Modifier.size(20.dp).rotate(if (all) 180f else 0f), P.link)
            }
            if (all) { Portions(o.heirs); o.heirs.forEachIndexed { i, e -> HeirRow(e, tints[i % tints.size], o.total, r.unit) }; o.barred.forEach { (who, why) -> Txt("$who: $why", 13, P.muted) } }
        }
    }
    if (r.verses.isNotEmpty()) Column(fill, Arrangement.spacedBy(10.dp)) { Section("من القرآن"); r.verses.forEach { VerseCard(it) } }
}

@Composable
private fun Portions(heirs: List<Heir>) {
    if (heirs.sumOf { it.percent.toDouble() } < 1) return
    Row(fill.height(15.dp).clip(CircleShape).clearAndSetSemantics {}, Arrangement.spacedBy(2.dp)) { heirs.forEachIndexed { i, e -> if (e.percent > 0) Box(Modifier.weight(e.percent).fillMaxHeight().background(tints[i % tints.size])) } }
}

@Composable
private fun HeirRow(e: Heir, tint: Color, total: Long, unit: String) {
    Row(fill.semantics(mergeDescendants = true) {}, Arrangement.spacedBy(11.dp)) {
        Box(Modifier.padding(top = 7.dp).size(11.dp).background(tint, CircleShape))
        Column(Modifier.weight(1f)) {
            Txt(head(e), 16, P.ink, true, tall = 1.5f)
            Txt(e.why.ifBlank { e.share }, 13, P.muted, tall = 1.6f)
            if (e.n > 1 && e.moneyEach.isNotBlank()) Txt("لكل واحد ${e.moneyEach} $unit", 13, P.amber, tall = 1.6f)
        }
        Column(horizontalAlignment = Alignment.End) {
            if (e.money.isNotBlank()) Txt("${e.money} $unit", 16, P.ink, true, tall = 1.5f)
            if (e.percent > 0) Txt((if (total > 0) "${ar(e.parts)} من ${ar(total)} · " else "") + percent(e.percent), 12, P.muted, tall = 1.6f)
        }
    }
}

/** باب الاختبار إلى صفحة الجواب كما يراها القارئ. */
@Composable
internal fun ShownForTest(q: JSONObject, r: Reply) = Answered(q, r) {}

// ---------------------------------------------------------------- حاسبة المواريث: الورثة بالعدد، بلا كتابة
private class Kin(val key: String, val name: String, val most: Int)
private val near = listOf(Kin("husband", "الزوج", 1), Kin("wife", "الزوجة", 4), Kin("son:1", "ابن", 30), Kin("dau:1", "بنت", 30), Kin("dad:1", "الأب", 1), Kin("mom:m", "الأم", 1))
private val further = listOf(Kin("son:2", "ابن الابن", 30), Kin("dau:2", "بنت الابن", 30), Kin("dad:2", "الجد أبو الأب", 1), Kin("mom:mm", "الجدة أم الأم", 1), Kin("mom:fm", "الجدة أم الأب", 1), Kin("bro:full", "أخ شقيق", 30), Kin("sis:full", "أخت شقيقة", 30), Kin("bro:pat", "أخ لأب", 30), Kin("sis:pat", "أخت لأب", 30), Kin("bro:mat", "أخ لأم", 30), Kin("sis:mat", "أخت لأم", 30), Kin("neph:full:1", "ابن أخ شقيق", 30), Kin("neph:pat:1", "ابن أخ لأب", 30), Kin("unc:1:full:0", "عم شقيق", 30), Kin("unc:1:pat:0", "عم لأب", 30), Kin("unc:1:full:1", "ابن عم شقيق", 30))

/** ما يُرسل إلى الخادم: الورثة وأعدادهم، والتركة إن كُتبت. */
internal fun estateQuestion(heirs: Map<String, Int>, sum: String, unit: String): JSONObject {
    val names = (near + further).filter { (heirs[it.key] ?: 0) > 0 }.joinToString("، ") { k -> heirs.getValue(k.key).let { if (it > 1) "${k.name} (${ar(it)})" else k.name } }
    val j = question("قسمة تركة: $names", "heirs"); val map = JSONObject(); (near + further).forEach { k -> (heirs[k.key] ?: 0).let { if (it > 0) map.put(k.key, it) } }
    j.put("heirs", map); val n = plainNumber(sum); if (n > 0) j.put("sum", obj("n" to n, "unit" to unit)); return j
}
/** الأرقام العربية والفواصل تُقرأ كما تُكتب. */
internal fun plainNumber(t: String) = t.map { if (it in '٠'..'٩') '0' + (it - '٠') else if (it == '٫') '.' else it }.filter { it.isDigit() || it == '.' }.joinToString("").toDoubleOrNull() ?: 0.0

@Composable
internal fun EstateSheet(close: () -> Unit, ask: (JSONObject) -> Unit) {
    val heirs = remember { mutableStateMapOf<String, Int>() }
    var more by rememberSaveable { mutableStateOf(false) }
    var sum by rememberSaveable { mutableStateOf("") }
    var unit by rememberSaveable { mutableStateOf("دينار") }
    Sheet("قسمة تركة", close) {
        Txt("حدّد من بقي حيًّا من الورثة يوم الوفاة. القسمة حساب، ولا تُخصم من أسئلتك.", 14, P.muted)
        near.forEach { KinRow(it, heirs) }
        if (more) further.forEach { KinRow(it, heirs) } else Big("الجد والجدة والإخوة والأعمام", I.ExpandMore, kind = 1) { more = true }
        Field(sum, "مقدار التركة (اختياري)", limit = 15, keyboard = KeyboardType.Number) { sum = it }
        Row(fill, Arrangement.spacedBy(8.dp)) { listOf("دينار", "ريال", "جنيه", "درهم", "دولار").forEach { u -> Chip(u, unit == u) { unit = u } } }
        Big("اقسم التركة", enabled = heirs.values.any { it > 0 }) { ask(estateQuestion(heirs, sum, unit)) }
        Txt("تُقسم التركة بعد قضاء الديون وتنفيذ الوصية من الثلث.", 12, P.muted)
    }
}

@Composable
private fun KinRow(k: Kin, heirs: MutableMap<String, Int>) {
    val n = heirs[k.key] ?: 0
    // لا يجتمع زوج وزوجة في تركة واحدة
    fun set(x: Int) { heirs[k.key] = x.coerceIn(0, k.most); if (x > 0 && k.key == "husband") heirs["wife"] = 0; if (x > 0 && k.key == "wife") heirs["husband"] = 0 }
    Row(fill, Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
        Txt(k.name, 16, if (n > 0) P.ink else P.muted, n > 0, Modifier.weight(1f))
        Round(I.Remove, "أنقص ${k.name}", size = 38) { set(n - 1) }
        Txt(ar(n), 17, if (n > 0) P.link else P.muted, true, Modifier.width(30.dp).semantics { contentDescription = "${k.name}: ${ar(n)}" }, center = true)
        Round(I.Add, "زد ${k.name}", size = 38) { set(n + 1) }
    }
}
