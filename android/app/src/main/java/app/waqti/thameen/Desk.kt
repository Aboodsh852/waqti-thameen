package app.waqti.thameen

import android.graphics.Bitmap
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import android.util.Base64
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.*
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.*
import kotlinx.coroutines.*
import org.json.*
import java.io.ByteArrayOutputStream
import java.io.File
import java.time.*
import kotlin.math.roundToInt

/** عقد مجلس جديد: كتاب من المكتبة، أو ملف ترفعه الإدارة، أو كتاب ورقي. ثم البداية والمدة. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun NewMajlis(book: Book?, today: String) {
    val s = lib
    val n = nav
    val first = LocalDate.parse(today)
    var kind by rememberSaveable { mutableIntStateOf(0) }
    var title by rememberSaveable { mutableStateOf(book?.title?.take(140).orEmpty()) }
    var author by rememberSaveable { mutableStateOf(book?.author?.take(110).orEmpty()) }
    var start by rememberSaveable { mutableStateOf(today) }
    var from by rememberSaveable { mutableStateOf("1") }
    var to by rememberSaveable { mutableStateOf("") }
    var days by rememberSaveable { mutableIntStateOf(7) }
    var word by rememberSaveable { mutableStateOf("") }
    var path by rememberSaveable { mutableStateOf("") }
    var calendar by remember { mutableStateOf(false) }
    var sure by remember { mutableStateOf(false) }
    var sent by remember { mutableFloatStateOf(-1f) }
    LaunchedEffect(book) { if (book != null && to.isBlank()) runCatching { Shamela.card(book.sh) }.onSuccess { to = it.pages.toString() } }
    val pick = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) s.runTask { val (f, name, pages) = s.draft(uri); path = f.path; to = pages.toString(); from = "1"; if (title.isBlank()) title = name.take(140) }
    }
    if (book == null) {
        Txt("من أين الكتاب؟", 15, P.muted)
        Chips(listOf("ملف أرفعه", "من المكتبة الشاملة", "كتاب ورقي"), kind) { kind = it; if (it == 1) n.open("search") }
    }
    val file = if (book == null && kind == 0) path.takeIf { it.isNotBlank() && File(it).exists() } else null
    if (book != null) Row(fill, Arrangement.spacedBy(15.dp), Alignment.CenterVertically) { Binding(book, Modifier.width(62.dp)); Txt("يقرؤه الجميع داخل التطبيق من المكتبة الشاملة.", 14, P.muted, mod = Modifier.weight(1f)) }
    else if (kind == 0) Row(fill.press(!s.busy) { pick.launch(arrayOf("application/pdf", "text/plain")) }.border(1.5.dp, if (file != null) P.gold else P.line, RoundedCornerShape(20.dp)).padding(18.dp), Arrangement.spacedBy(14.dp), Alignment.CenterVertically) {
        Icon(if (file != null) I.CheckCircle else I.Upload, null, Modifier.size(26.dp), if (file != null) P.gold else P.link)
        Column(Modifier.weight(1f)) {
            Txt(if (file != null) "الملف جاهز" else "اختر ملف PDF أو نصًّا", 16, bold = true)
            Txt(if (file != null) "${pagesWord(to.toIntOrNull() ?: 0)}. المس لتغييره" else "حتى ٤٠ ميغابايت. ارفع ما تملك حق نشره.", 13, P.muted)
        }
    }
    Field(title, "عنوان الكتاب", 140) { title = it }
    Field(author, "المؤلف", 110) { author = it }
    val a = from.toIntOrNull() ?: 0
    val b = to.toIntOrNull() ?: 0
    Row(fill, Arrangement.spacedBy(10.dp)) {
        Box(Modifier.weight(1f)) { Field(from, "من صفحة", 6, keyboard = KeyboardType.Number) { v -> from = v.filter(Char::isDigit) } }
        Box(Modifier.weight(1f)) { Field(to, "إلى صفحة", 6, keyboard = KeyboardType.Number) { v -> to = v.filter(Char::isDigit) } }
    }
    val date = LocalDate.parse(start)
    Line(I.Event, "يبدأ ${dateSaid(date)}", if (date == first) "اليوم" else "") { calendar = true }
    Column {
        Row(fill, Arrangement.SpaceBetween, Alignment.CenterVertically) { Txt("مدة القراءة", 15); Head(daysWord(days), 18, P.link) }
        Slide(days.toFloat(), 1f..60f) { days = it.roundToInt() }
        Chips(listOf("أسبوع", "أسبوعان", "شهر", "أربعون يومًا"), listOf(7, 14, 30, 40).indexOf(days)) { days = listOf(7, 14, 30, 40)[it] }
    }
    Field(word, "كلمة تفتتح بها المجلس (اختياري)", 300, multi = true) { word = it }
    val span = b - a + 1
    val ready = a >= 1 && span >= 1 && days <= span && title.isNotBlank() && author.isNotBlank() && (book != null || kind == 2 || file != null) && !date.isBefore(first)
    if (a >= 1 && span >= 1) {
        if (days > span) Txt("الأيام أكثر من الصفحات. قلّل المدة.", 14, P.amber)
        else Txt("كل ورد نحو ${pagesWord((span + days - 1) / days)}، وآخرها ${dateSaid(date.plusDays(days - 1L))}.", 14, P.link)
    }
    Big("اعقد المجلس", I.EventAvailable, kind = 2, enabled = ready && !s.busy) { sure = true }

    if (calendar) {
        val state = rememberDatePickerState(date.atStartOfDay().toInstant(ZoneOffset.UTC).toEpochMilli(), selectableDates = object : SelectableDates { override fun isSelectableDate(utcTimeMillis: Long) = utcTimeMillis >= first.atStartOfDay().toInstant(ZoneOffset.UTC).toEpochMilli() })
        DatePickerDialog({ calendar = false }, { TextButton({ state.selectedDateMillis?.let { start = Instant.ofEpochMilli(it).atZone(ZoneOffset.UTC).toLocalDate().toString() }; calendar = false }) { Txt("اعتمد", 15, P.link, true) } }, colors = DatePickerDefaults.colors(containerColor = P.bg)) { DatePicker(state, showModeToggle = false, colors = DatePickerDefaults.colors(containerColor = P.bg)) }
    }
    if (sure) Sheet("عقد مجلس «$title»", { if (sent < 0f) sure = false }) {
        Txt("يراه كل القرّاء وينضمون إليه. بعد يوم بدايته لا يُعدَّل ولا يُلغى.", 15)
        if (sent >= 0f) { Meter(sent); Txt(if (sent < 1f) "نرفع الكتاب ${ar((sent * 100).roundToInt())}٪" else "نعقد المجلس", 14, P.muted) }
        Big("اعقده", enabled = !s.busy) {
            s.runTask {
                try {
                    var source = book?.id.orEmpty()
                    if (file != null) { sent = 0f; source = s.uploadBook(File(file)) { sent = it } }
                    val p = request("admin/plan", obj("title" to title.trim(), "author" to author.trim(), "start" to start, "first" to a, "last" to b, "parts" to days, "prompt" to word.trim(), "pdf_id" to source), s.token)
                    path = ""; sure = false; s.loadCircle(); n.back(); n.open("desk", text = p.getString("id")); s.notice = "انعقد المجلس"
                } finally { sent = -1f }
            }
        }
        if (sent < 0f) Big("تراجع", kind = 1) { sure = false }
    }
}

/** صور صفحات من ورد في كتاب مصوَّر، ليقرأها الذكاء فيصوغ سؤاله. */
private suspend fun pictures(f: File, from: Int, to: Int): JSONArray = withContext(Dispatchers.IO) {
    PdfRenderer(ParcelFileDescriptor.open(f, ParcelFileDescriptor.MODE_READ_ONLY)).use { r ->
        JSONArray(listOf(from, (from + to) / 2, to).distinct().filter { it in 1..r.pageCount }.map { i ->
            r.openPage(i - 1).use { p ->
                val k = 1000f / p.width
                val b = Bitmap.createBitmap(1000, (p.height * k).roundToInt().coerceIn(1, 1800), Bitmap.Config.ARGB_8888)
                b.eraseColor(android.graphics.Color.WHITE)
                p.render(b, null, android.graphics.Matrix().apply { setScale(k, k) }, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                ByteArrayOutputStream().also { b.compress(Bitmap.CompressFormat.JPEG, 68, it); b.recycle() }.let { Base64.encodeToString(it.toByteArray(), Base64.NO_WRAP) }
            }
        })
    }
}

/** مكتب المجلس: من قرأ ومن أجاب، وأسئلة الأوراد، وما أُبلغ عنه. */
@Composable
fun MajlisDesk(id: String) {
    val s = lib
    val n = nav
    val scope = rememberCoroutineScope()
    var data by remember { mutableStateOf<JSONObject?>(null) }
    var error by remember { mutableStateOf("") }
    var go by remember { mutableIntStateOf(0) }
    var at by remember { mutableIntStateOf(-1) }
    var failed by remember { mutableStateOf(setOf<Int>()) }
    var edit by remember { mutableStateOf<Pair<Int, JSONObject?>?>(null) }
    var cancel by remember { mutableStateOf(false) }
    LaunchedEffect(go) { error = ""; try { data = request("admin/majlis?id=$id", token = s.token) } catch (e: CancellationException) { throw e } catch (e: Exception) { error = message(e) } }
    val j = data
    val c = remember(j) { j?.let { Circle(it) } }
    fun store(part: Int, q: JSONObject) { data?.let { old -> data = JSONObject(old.toString()).apply { put("questions", JSONArray(arr(getJSONArray("questions")).filter { it.getInt("part") != part } + q)) } } }
    suspend fun compose(c: Circle, part: Int) {
        val b = c.book ?: return
        val d = c.days[part]
        val body = obj("id" to id, "part" to part)
        if (b.pdf) { if (!s.file(b).exists()) { if (!c.joined) request("majlis/join", obj("id" to id), s.token); s.fetchBook(id, b) {} }; body.put("images", pictures(s.file(b), d.from, d.to)) }
        store(part, request("admin/majlis/compose", body, s.token, 100000))
    }
    fun prepare(list: List<Int>) {
        scope.launch {
            failed = emptySet()
            for (p in list) { at = p; try { compose(c!!, p) } catch (e: CancellationException) { throw e } catch (e: Exception) { failed = failed + p; if ((e as? ServiceError)?.code == "limit") { s.notice = message(e); break } } }
            at = -1
        }
    }
    Page("مكتب المجلس", line = c?.let { "${it.title}، ${membersSaid(it.members)}" }.orEmpty(), extra = { Round(I.Refresh, "حدّث", androidx.compose.ui.graphics.Color.White, androidx.compose.ui.graphics.Color.White.copy(.13f)) { go++ } }, gap = 14) {
        if (j == null || c == null) { if (error.isNotEmpty()) Oops(error) { go++ } else Wait("نفتح المكتب"); return@Page }
        val questions = arr(j.optJSONArray("questions")).associateBy { it.getInt("part") }
        val read = arr(j.optJSONArray("wards")).associateBy { it.getInt("part") }
        val missing = c.days.indices.filter { it !in questions }
        if (c.book != null && missing.isNotEmpty()) Column(fill.background(P.cream, RoundedCornerShape(22.dp)).padding(18.dp), Arrangement.spacedBy(10.dp)) {
            if (at >= 0) { Head("نصوغ سؤال ${wardName(at)}", 18); Meter(questions.size.toFloat() / c.days.size); Txt("يستغرق كل سؤال نحو ربع دقيقة. أبقِ الصفحة مفتوحة.", 13, P.muted) }
            else {
                Head(if (questions.isEmpty()) "جهّز أسئلة الأوراد" else "بقي ${ar(missing.size)} بلا سؤال", 18)
                Txt("يقرأ الذكاء صفحات كل ورد ويصوغ منها سؤالًا واحدًا، ثم تراجعه أنت.", 14, P.muted)
                Big("جهّزها الآن", I.Spark) { prepare(missing) }
            }
        }
        Section("الأوراد")
        c.days.forEachIndexed { i, d ->
            val q = questions[i]
            val r = read[i]
            Column(fill.press(at < 0) { edit = i to q }, Arrangement.spacedBy(3.dp)) {
                Row(fill.padding(top = 5.dp), verticalAlignment = Alignment.CenterVertically) { Txt(wardName(i), 15, bold = true, mod = Modifier.weight(1f)); Txt("${dateSaid(d.day)}، ص ${ar(d.from)} – ${ar(d.to)}", 12, P.muted) }
                Txt(q?.getString("question") ?: if (i in failed) "لم نجد سؤالًا منصفًا. المس لتكتبه" else "بلا سؤال بعد", 14, if (q != null) P.ink else if (i in failed) P.amber else P.muted, lines = 2)
                if (r != null) Txt("أتمه ${ar(r.getInt("done"))}، وأجاب ${ar(r.getInt("answered"))}، وأصاب ${ar(r.getInt("correct"))}", 12, P.link)
                Spacer(Modifier.height(5.dp)); Hair()
            }
        }
        val flags = arr(j.optJSONArray("flags"))
        if (flags.isNotEmpty()) Section("بلاغات تنتظرك")
        flags.forEach { x ->
            Tile {
                Txt(x.getString("name"), 13, P.link, true); Txt(x.getString("body"), 16)
                fun act(how: String) = s.runTask { request("admin/majlis/moderate", obj("id" to id, "benefit" to x.getString("id"), "action" to how), s.token); go++ }
                Row(fill, Arrangement.spacedBy(10.dp)) { Big("أبقِها", mod = Modifier.weight(1f), kind = 1) { act("keep") }; Big("احذفها", mod = Modifier.weight(1f)) { act("remove") } }
                Txt("احذفها وأوقف كاتبها عن الكتابة", 14, P.amber, true, Modifier.press { act("mute") }.padding(vertical = 6.dp))
            }
        }
        if (!c.begun(LocalDate.parse(j.getString("today")))) Txt("ألغِ هذا المجلس", 14, P.amber, true, Modifier.press { cancel = true }.padding(vertical = 10.dp))
    }
    edit?.let { (i, q) -> QuestionSheet(i, q, c?.book != null, { edit = null }, { scope.launch { edit = null; prepare(listOf(i)) } }) { body -> s.runTask { store(i, request("admin/majlis/question", body.put("id", id).put("part", i), s.token)); edit = null; s.notice = "حُفظ السؤال" } } }
    if (cancel) Sheet("إلغاء المجلس؟", { cancel = false }) {
        Txt("يُحذف المجلس ومن انضم إليه وملف كتابه.", 15)
        Big("ألغِه", enabled = !s.busy) { s.runTask { request("admin/cancel", obj("id" to id), s.token); cancel = false; s.loadCircle(); n.back() } }
        Big("تراجع", kind = 1) { cancel = false }
    }
}

private fun membersSaid(n: Int) = if (n == 0) "لم ينضم أحد بعد" else "انضم ${ar(n)}"

@Composable
private fun QuestionSheet(part: Int, old: JSONObject?, canCompose: Boolean, close: () -> Unit, again: () -> Unit, save: (JSONObject) -> Unit) {
    val s = lib
    var q by remember { mutableStateOf(old?.optString("question").orEmpty()) }
    val options = remember { mutableStateListOf(*Array(4) { old?.optJSONArray("options")?.optString(it).orEmpty() }) }
    var right by remember { mutableIntStateOf(old?.optInt("correct") ?: 0) }
    Sheet("سؤال ${wardName(part)}", close) {
        Field(q, "السؤال", 300, multi = true) { q = it }
        Txt("المس الدائرة بجانب الجواب الصحيح.", 13, P.muted)
        options.forEachIndexed { i, o ->
            Row(fill, verticalAlignment = Alignment.CenterVertically) {
                Round(if (right == i) I.CheckCircle else I.RadioButtonUnchecked, "الجواب الصحيح ${ar(i + 1)}", if (right == i) P.gold else P.muted, androidx.compose.ui.graphics.Color.Transparent, 44) { right = i }
                Field(o, "الخيار ${ar(i + 1)}", 160, mod = Modifier.weight(1f)) { options[i] = it }
            }
        }
        old?.optString("quote")?.takeIf { it.isNotBlank() }?.let { Txt("الشاهد: «$it»", 16, P.muted, font = Taha, tall = 1.75f) }
        val filled = options.filter { it.isNotBlank() }
        Big("احفظ", enabled = q.trim().length >= 5 && filled.size >= 2 && options[right].isNotBlank() && !s.busy) { save(obj("question" to q.trim(), "options" to JSONArray(filled), "correct" to filled.indexOf(options[right]), "quote" to old?.optString("quote").orEmpty())) }
        if (canCompose) Big("اصنع سؤالًا آخر", I.Spark, kind = 1) { again() }
    }
}
