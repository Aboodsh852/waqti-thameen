package app.waqti.thameen

import android.app.Activity
import android.content.*
import android.content.ClipboardManager
import android.speech.RecognizerIntent
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.*
import androidx.compose.animation.core.*
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.shape.*
import androidx.compose.foundation.text.*
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.*
import androidx.compose.ui.draw.*
import androidx.compose.ui.focus.*
import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.*
import androidx.compose.ui.semantics.*
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.input.*
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.unit.*
import kotlinx.coroutines.*
import org.json.*
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL

const val ASK = "https://waqti-thameen-ask.abdallahshaqoor8.workers.dev/v1/ask"

// ================================================================ الجواب ومصادره
class Cite(val book: Int, val page: Int, val title: String, val author: String, val at: String, val quote: String, val n: Int, val here: Boolean) {
    val source get() = listOf(title.substringBefore(" - ").substringBefore(" = "), author, at).filter { it.isNotBlank() }.joinToString("، ")
    fun open() = Shamela.book(book) ?: Book("sh-$book", title, author)
}
private fun cite(j: JSONObject, text: String = "quote") = Cite(j.optInt("b"), j.optInt("p"), j.optString("title"), j.optString("author"), ar(j.optString("at")), j.optString(text), j.optInt("n"), j.optBoolean("here"))
private fun JSONObject.strings(key: String) = optJSONArray(key)?.let { a -> List(a.length()) { a.optString(it) } }.orEmpty()
class Point(val text: String, val cites: List<Cite>)
class Poser(val q: String, val right: String, val wrong: List<String>, val cite: Cite)
class Reply(j: JSONObject) {
    val lead: String = j.optString("lead")
    val points = arr(j.optJSONArray("points")).map { Point(it.optString("text"), arr(it.optJSONArray("cites")).map(::cite)) }
    val quiz = arr(j.optJSONArray("quiz")).map { Poser(it.optString("q"), it.optString("right"), it.strings("wrong"), cite(it.getJSONObject("cite"))) }
    val follow = j.strings("follow")
    val seen = arr(j.optJSONArray("seen")).map { cite(it, "text") }
    val none = j.optBoolean("none")
    val outside = j.optBoolean("outside")
    /** مواضع من الشاملة بلا صياغة: حين لا يكون خادم الذكاء متاحًا. */
    val plain = j.optBoolean("plain")
    /** انتهت الحصة المشتركة، فعُرضت المواضع وحدها. */
    val spent = j.optBoolean("spent")
    private val stats = j.optJSONObject("stats")
    val pages = stats?.optInt("pages") ?: 0
    val books = stats?.optInt("books") ?: 0
}

/** السؤال كما يُرسل. [page] من صفر. */
private fun String.studyLimit(n: Int): String {
    if (length <= n) return this
    return take(if (n > 0 && this[n - 1].isHighSurrogate()) n - 1 else n)
}

internal fun studyExcerpt(own: String, pick: String): String {
    val text = own.trim()
    val limit = 6800
    val needle = pick.trim().studyLimit(220)
    val hit = if (needle.isEmpty()) -1 else text.indexOf(needle)
    if (text.length <= limit || hit < 0) return text.studyLimit(limit).trim()
    var start = (hit - (limit - 900) / 2).coerceIn(0, text.length - limit)
    if (start > 0 && text[start].isLowSurrogate()) start--
    return text.substring(start).studyLimit(limit).trim()
}

internal fun JSONObject.personalPrompt() = has("text") || has("_book")

fun question(text: String, mode: String = "ask", deep: Boolean = false, hall: Int = 0, only: Book? = null, before: String = "", b: Book? = null, page: Int = -1, pick: String = "", own: String = ""): JSONObject {
    val j = obj("q" to text.trim(), "mode" to mode)
    if (deep) j.put("deep", true)
    if (hall > 0) j.put("scope", obj("cats" to JSONArray(halls[hall - 1].cats.take(12))))
    if (only != null && only.sh > 0) j.put("scope", obj("books" to JSONArray(listOf(only.sh))))
    if (before.isNotBlank()) j.put("before", before.take(700))
    if (b != null) {
        j.put("title", b.title).put("author", b.author)
        if (b.sh > 0 && page >= 0) j.put("page", obj("book" to b.sh, "page" to page + 1))
        else if (b.sh <= 0) {
            j.put("_book",b.id).put("_page",page)
            if (own.isNotBlank()) j.put("text", studyExcerpt(own, pick))
        }
    }
    if (pick.isNotBlank()) j.put("pick", pick.studyLimit(900))
    return j
}

/** Normalize presentation only. Keep numbers, vowels, scope, selected text and conversation intact. */
fun requestId(q: JSONObject): String {
    val copy = JSONObject()
    q.keys().asSequence().toList().sorted().forEach { key ->
        copy.put(key, if (key == "q") q.optString(key).trim().trimEnd('؟', '?', '!', '.')
            .trimEnd().replace(Regex("\\s+"), " ") else q.get(key))
    }
    return copy.toString()
}

object Asker {
    private val places = Regex("^\\[(.*)]\\((.*)\\)$", RegexOption.DOT_MATCHES_ALL)

    /** يسأل الخادم ويتابع مراحله. فإن لم يكن متاحًا عرض المواضع من خدمة الشاملة مباشرة. */
    suspend fun ask(s: Library, q: JSONObject, stage: (JSONObject) -> Unit): JSONObject {
        rehearsal?.let { mock -> return mock("ask") ?: throw ServiceError("off") }
        var why = ""
        try { return stream(s, q, stage) }
        catch (e: CancellationException) { throw e }
        catch (e: ServiceError) { if (e.code in listOf("yours", "question", "page")) throw e; why = e.code }
        catch (_: IOException) { }
        // الشرح والتلخيص والاختبار صياغة لا بحث، فلا بديل لها بلا خادم
        if (q.personalPrompt() || (q.optString("pick").isBlank() && q.optString("q").isBlank())) throw ServiceError(if (why == "spent") why else "off")
        return passages(q, stage).also { if (why == "spent") it.put("spent", true) }
    }

    private suspend fun stream(s: Library, q: JSONObject, stage: (JSONObject) -> Unit): JSONObject = withContext(Dispatchers.IO) {
        val c = URL(ASK).openConnection() as HttpURLConnection
        val job = currentCoroutineContext()[Job]?.invokeOnCompletion { runCatching { c.disconnect() } }
        try {
            c.connectTimeout = 12000; c.readTimeout = 80000; c.doOutput = true
            c.setRequestProperty("Content-Type", "application/json"); c.setRequestProperty("User-Agent", "WaqtiThameen/2.6"); c.setRequestProperty("x-device", s.device)
            val wire = if (!q.has("_book")) q else JSONObject(q.toString()).apply { remove("_book"); remove("_page") }
            val bytes = wire.toString().toByteArray()
            c.setFixedLengthStreamingMode(bytes.size); c.outputStream.use { it.write(bytes) }
            if (c.responseCode !in 200..299) throw ServiceError(runCatching { JSONObject(c.errorStream.bufferedReader().readText()).getString("error") }.getOrDefault("network"))
            c.inputStream.bufferedReader().use { r ->
                while (true) {
                    val l = r.readLine() ?: break
                    if (!l.startsWith("data:")) continue
                    val j = JSONObject(l.substring(5))
                    when (j.optString("t")) {
                        "stage", "quote" -> withContext(Dispatchers.Main) { stage(j) }
                        "answer" -> return@withContext j
                        "error" -> throw ServiceError(j.optString("code"))
                    }
                }
            }
            throw IOException("cut")
        } finally { job?.dispose(); runCatching { c.disconnect() } }
    }

    private suspend fun library(name: String, args: JSONObject): JSONObject = withContext(Dispatchers.IO) {
        var last: Exception = IOException("empty")
        repeat(3) { k ->
            if (k > 0) delay(700L * k)
            val c = URL("https://mcp.shamela.ws").openConnection() as HttpURLConnection
            try {
                c.connectTimeout = 12000; c.readTimeout = 25000; c.doOutput = true
                c.setRequestProperty("Content-Type", "application/json"); c.setRequestProperty("Accept", "application/json, text/event-stream"); c.setRequestProperty("User-Agent", "WaqtiThameen/2.6")
                c.outputStream.use { it.write(obj("jsonrpc" to "2.0", "id" to 1, "method" to "tools/call", "params" to obj("name" to name, "arguments" to args)).toString().toByteArray()) }
                var t = c.inputStream.bufferedReader().use { it.readText() }
                if (t.startsWith("event:") || t.contains("\ndata:") || t.startsWith("data:")) t = t.lines().last { it.startsWith("data:") }.drop(5)
                if (t.isNotBlank()) {
                    val r = JSONObject(t).getJSONObject("result")
                    val out = r.optJSONObject("structuredContent") ?: JSONObject(r.getJSONArray("content").getJSONObject(0).getString("text"))
                    if (out.optString("error") == "busy") delay((out.optJSONObject("details")?.optInt("retry_after_seconds") ?: 3).coerceIn(1, 6) * 1000L) else return@withContext out
                }
            } catch (e: IOException) { last = e } catch (e: JSONException) { last = IOException(e) } finally { c.disconnect() }
        }
        throw last
    }

    private val filler = setOf("ما", "ماذا", "من", "هل", "كيف", "لماذا", "متي", "اين", "كم", "اي", "هو", "هي", "حكم", "معني", "الفرق", "بين", "عن", "كان", "كانوا", "يجوز", "سبب", "اشرح", "لي")
    private suspend fun passages(q: JSONObject, stage: (JSONObject) -> Unit): JSONObject {
        val words = normalize(q.optString("pick").ifBlank { q.optString("q") }).split(Regex("[^\\p{L}\\p{N}]+")).filter { it.length > 1 && it !in filler }
        if (words.isEmpty()) return obj("none" to true, "plain" to true)
        val term = words.take(7).joinToString(" ")
        stage(obj("t" to "stage", "s" to "search", "phrases" to JSONArray(listOf(term))))
        val args = obj("keywords" to JSONArray(listOf(term)), "difficulty" to "medium")
        q.optJSONObject("scope")?.optJSONArray("cats")?.let { args.put("category_ids", it) }
        val only = q.optJSONObject("scope")?.optJSONArray("books")
        val found = if (only != null) library("shamela_find_scoped", obj("queries" to JSONArray(listOf(term)), "book_ids" to only, "limit" to 10)) else library("shamela_find", args)
        val seen = JSONArray()
        val used = HashSet<Int>()
        arr(found.optJSONObject("evidence")?.optJSONArray("sources")).forEach { x ->
            if (seen.length() >= 10 || !used.add(x.getInt("book_id")) && only == null) return@forEach
            val label = places.find(x.optJSONObject("citation")?.optString("markdown").orEmpty())?.groupValues?.get(1).orEmpty()
            val b = Shamela.book(x.getInt("book_id"))
            // أقرب فقرة إلى كلمات السؤال
            val part = x.getString("text").split('\n').filter { it.length > 30 }.maxByOrNull { p -> val k = normalize(p); words.count { it in k } * 1000 - p.length } ?: return@forEach
            if (words.none { it in normalize(part) }) return@forEach
            seen.put(obj("b" to x.getInt("book_id"), "p" to x.getInt("page_id"), "title" to (b?.title ?: label.substringBeforeLast(" (")), "author" to b?.author.orEmpty(), "at" to label.substringAfterLast('(', "").trimEnd(')'), "text" to part.take(420)))
        }
        return if (seen.length() == 0) obj("none" to true, "plain" to true) else obj("plain" to true, "seen" to seen)
    }
}

/** أطول موضع متصل من الاقتباس داخل النص، بتجاهل التشكيل وأشكال الألف. */
fun locate(quote: String, text: String): IntRange? {
    class W(val f: String, val a: Int, val z: Int)
    val form = Regex("[\\p{L}\\p{Mn}ـ]+")
    fun cut(t: String) = form.findAll(t).map { W(normalize(it.value), it.range.first, it.range.last) }.filter { it.f.isNotEmpty() }.toList()
    val q = cut(quote); val x = cut(text)
    if (q.isEmpty() || x.isEmpty()) return null
    var best = 0; var from = 0
    for (i in x.indices) for (j in q.indices) {
        if (x[i].f != q[j].f || i > 0 && j > 0 && x[i - 1].f == q[j - 1].f) continue
        var k = 0
        while (i + k < x.size && j + k < q.size && x[i + k].f == q[j + k].f) k++
        if (k > best) { best = k; from = i }
    }
    return if (best >= minOf(4, q.size)) x[from].a..x[from + best - 1].z else null
}

// ================================================================ تبويب «اسأل»
private val tries = listOf("كيف كان العلماء يحفظون أوقاتهم؟", "ما الفرق بين الحمد والشكر؟", "لماذا سُمّي سيبويه بهذا الاسم؟", "هل يصح حديث «اطلبوا العلم ولو في الصين»؟", "متى يكون الصمت خيرًا من الكلام؟")

@Composable
fun voice(got: (String) -> Unit): () -> Unit {
    val s = lib
    val l = rememberLauncherForActivityResult(ActivityResultContracts.StartActivityForResult()) { r -> if (r.resultCode == Activity.RESULT_OK) r.data?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)?.firstOrNull()?.takeIf { it.isNotBlank() }?.let(got) }
    return { try { l.launch(Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM).putExtra(RecognizerIntent.EXTRA_LANGUAGE, "ar").putExtra(RecognizerIntent.EXTRA_PROMPT, "اسأل الكتب")) } catch (_: ActivityNotFoundException) { s.notice = "لا توجد خدمة تعرّف على الصوت في هذا الهاتف" } }
}

@Composable
private fun Entry(text: String, hint: String, auto: Boolean = false, plain: Boolean = false, send: () -> Unit, change: (String) -> Unit) {
    val focus = remember { FocusRequester() }
    val mic = voice { change(it) }
    if (auto) LaunchedEffect(Unit) { delay(260); runCatching { focus.requestFocus() } }
    Row(
        fill.heightIn(min = 56.dp).then(if (plain) Modifier.border(1.dp, P.line, CircleShape) else Modifier.shadow(16.dp, CircleShape, ambientColor = P.night.copy(.5f), spotColor = P.night.copy(.5f)))
            .background(P.bg, CircleShape).then(if (P.dark && !plain) Modifier.border(1.dp, P.line, CircleShape) else Modifier).padding(start = 20.dp, end = 8.dp), Arrangement.spacedBy(4.dp), Alignment.CenterVertically
    ) {
        Box(Modifier.weight(1f).padding(vertical = 14.dp), Alignment.CenterStart) {
            if (text.isEmpty()) Txt(hint, 15, P.muted, lines = 1)
            BasicTextField(
                text, { change(it.take(500)) }, fill.focusRequester(focus).semantics { contentDescription = hint }, textStyle = TextStyle(fontFamily = Plex, fontSize = 16.sp, lineHeight = 25.sp, color = P.ink, textDirection = TextDirection.ContentOrRtl),
                maxLines = 4, cursorBrush = SolidColor(P.link), keyboardOptions = KeyboardOptions(imeAction = ImeAction.Send), keyboardActions = KeyboardActions(onSend = { if (text.trim().length > 1) send() })
            )
        }
        if (text.isEmpty()) Round(I.Mic, "اسأل بصوتك", P.link, Color.Transparent, 40, mic)
        else Round(I.Close, "مسح", P.muted, Color.Transparent, 36) { change("") }
        Box(Modifier.size(40.dp).press(text.trim().length > 1, act = send).background(if (text.trim().length > 1) P.teal else P.soft, CircleShape).semantics { contentDescription = "اسأل" }, Alignment.Center) { Icon(I.ArrowUp, null, Modifier.size(20.dp), if (text.trim().length > 1) Color.White else P.muted) }
    }
}

/** أربع حبّات: ما بقي من أسئلة اليوم. */
@Composable
private fun Drops(left: Int, quiet: Color = Color.White) {
    Row(Modifier.padding(top = 8.dp).semantics(true) { contentDescription = "بقي لك ${ar(left)} من ٤ أسئلة اليوم" }, Arrangement.spacedBy(7.dp), Alignment.CenterVertically) {
        repeat(4) { i -> Box(Modifier.size(9.dp).then(if (i < left) Modifier.background(goldLeaf, CircleShape) else Modifier.border(1.2.dp, quiet.copy(.5f), CircleShape))) }
        Txt(when (left) { 0 -> "تتجدد أسئلتك غدًا"; 1 -> "بقي لك سؤال اليوم"; 2 -> "بقي لك سؤالان اليوم"; else -> "بقي لك ${ar(left)} أسئلة اليوم" }, 12, quiet.copy(.86f), tall = 1.4f)
    }
}

@Composable
fun AskTab(inner: Boolean = false, start: String = "", only: Book? = null) {
    val s = lib
    val n = nav
    val keys = LocalSoftwareKeyboardController.current
    var text by rememberSaveable { mutableStateOf(start) }
    var deep by rememberSaveable { mutableStateOf(false) }
    var hall by rememberSaveable { mutableIntStateOf(0) }
    var choose by remember { mutableStateOf(false) }
    var books by remember { mutableStateOf<List<Book>>(emptyList()) }
    val saved = s.asks
    val marks = s.quotes
    var matches by remember(s.owner) { mutableStateOf<List<RecallHit>>(emptyList()) }
    LaunchedEffect(s.owner) { s.countAsks() }
    LaunchedEffect(text, saved, marks, only?.id, hall, deep) {
        matches = emptyList()
        if (text.trim().length < 2) return@LaunchedEffect
        val term = text.trim()
        val selectedHall = hall
        val request = question(term, deep=deep, hall=selectedHall, only=only)
        delay(165)
        matches = withContext(Dispatchers.Default) {
            ReadingRecall.find(term,request,saved,marks,only?.id,selectedHall)
        }
    }
    LaunchedEffect(text, s.ready) { delay(140); books = if (text.trim().length < 2 || only != null) emptyList() else withContext(Dispatchers.Default) { Shamela.find(text, 5) } }
    fun go(t: String) { keys?.hide(); n.open("answer", only, text = question(t, deep = deep, hall = hall, only = only).toString()) }
    val list = rememberLazyListState()
    Strip(list)
    LazyColumn(Modifier.fillMaxSize().background(P.bg).imePadding(), list) {
        item {
            Crown(if (inner) (if (only != null) "اسأل هذا الكتاب" else "اسأل الكتب") else "", if (only != null) only.title else "", inner, x = if (inner) -.05f else .5f, y = if (inner) (-14).dp else 96.dp, float = { Entry(text, if (only != null) "عمّ تريد أن تسأله؟" else if (inner) "اسأل، أو اكتب اسم كتاب" else "عمّ تريد أن تسأل؟", inner, send = { go(text) }) { text = it } }) {
                if (!inner) Column(fill.padding(bottom = 6.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                    Box(Modifier.size(116.dp).orbitDial(s.sky, { .42f }, { s.minutes.toFloat()/s.goal }),Alignment.Center) {
                        HourglassView(myGlass(), .42f, Modifier.size(54.dp, 88.dp), true, glow = .8f)
                    }
                    Head("اسأل الكتب", 30, Color.White, Modifier.padding(top = 8.dp), center = true)
                    Txt("الجواب من الكتب وحدها، ومع كل قولٍ موضعه", 14, Color.White.copy(.86f), center = true)
                    Drops(s.asksLeft)
                }
            }
        }
        if (only == null) item {
            Row(fill.padding(horizontal = 20.dp, vertical = 10.dp), Arrangement.spacedBy(8.dp)) {
                Chip(if (hall == 0) "كل الكتب" else halls[hall - 1].title, hall > 0, I.ExpandMore) { choose = true }
                Chip(if (deep) "محقّق" else "سريع", deep, if (deep) I.Verified else I.Bolt) { deep = !deep }
            }
        }
        if (deep) item { Txt("يبحث مرتين ويتوسّع في الأقوال وأدلتها. أبطأ قليلًا.", 13, P.muted, mod = Modifier.padding(horizontal = 22.dp)) }
        if (matches.isNotEmpty()) item {
            RecallResults(matches) { keys?.hide() }
        }
        if (text.trim().length > 1 && only == null) {
            item { Column(Modifier.padding(horizontal = 20.dp)) { Line(I.Ask, "اسأل الكتب: ${text.trim()}") { go(text) }; Line(I.ManageSearch, "ابحث داخل النصوص عن هذه الكلمات") { keys?.hide(); n.open("search", arg = 1, text = text.trim()) } } }
            items(books, key = { it.id }) { Box(Modifier.padding(horizontal = 20.dp)) { BookLine(it) } }
        } else {
            item {
                Column(Modifier.padding(horizontal = 20.dp).padding(top = 8.dp)) {
                    Section(if (only != null) "أسئلة تناسبه" else "جرّب أن تسأل")
                    (if (only != null) listOf("ما موضوع هذا الكتاب؟", "ما أهم ما ينصح به المؤلف؟", "ماذا قال عن العلم والعمل؟") else tries).forEach { q -> Line(null, q) { go(q) } }
                }
            }
            if (s.hasLegacyAnswers && only == null) item {
                Box(fill.padding(horizontal=20.dp)) { Line(I.History, "سجلّ سابق على هذا الجهاز", "مراجعة خيارات الاستيراد") { n.open("asks") } }
            }
            if (s.asks.isNotEmpty() && only == null) item {
                Column(Modifier.padding(horizontal = 20.dp).padding(top = 14.dp)) {
                    Section("أسئلتك", if (s.asks.size > 5) "كلها" else "") { n.open("asks") }
                    s.asks.take(5).forEach { a -> Asked(a) }
                }
            }
        }
        item { Spacer(Modifier.navigationBarsPadding().height(if (inner) 26.dp else 116.dp)) }
    }
    if (choose) Sheet("أين نبحث؟", { choose = false }) {
        Column { Line(null, "كل الكتب", if (hall == 0) "✓" else "") { hall = 0; choose = false }; halls.forEachIndexed { i, h -> Line(null, h.title, if (hall == i + 1) "✓" else "") { hall = i + 1; choose = false } } }
    }
}

private val modeNames = mapOf("explain" to "اشرح الصفحة", "compare" to "قارن بكتب أخرى", "words" to "معاني الكلمات", "people" to "من الأعلام هنا؟", "hadith" to "خرّج الأحاديث", "summary" to "لخّص الصفحة", "quiz" to "اختبر فهمي")
private fun titleOf(q: JSONObject) = q.optString("q").ifBlank { modeNames[q.optString("mode")].orEmpty() }

@Composable
private fun RecallResults(results: List<RecallHit>, hide: () -> Unit) {
    val n = nav
    val s = lib
    Column(fill.padding(horizontal=18.dp,vertical=8.dp).clip(round).background(P.card).border(1.dp,P.line,round)) {
        Row(fill.clockHorizon(s.sky,.84f,.36f,true).padding(horizontal=15.dp,vertical=11.dp),
            Arrangement.spacedBy(8.dp),Alignment.CenterVertically) {
            Icon(I.Bookmark,null,Modifier.size(18.dp),P.honey)
            Head("من قراءاتك",17,Color.White,Modifier.weight(1f))
            Txt("على جهازك  ·  بلا خصم",12, Color.White,true)
        }
        results.forEachIndexed { i,hit ->
            if (i > 0) Box(fill.padding(horizontal=14.dp).height(1.dp).background(P.line))
            Column(fill.press {
                hide()
                val q = hit.saved?.optJSONObject("q")
                if (q != null) n.open("answer",arg=1,text=q.toString())
                else hit.mark?.let { mark ->
                    val book = s.find(mark.optString("b"))
                    when {
                        book == null -> s.notice = "لم يعد الكتاب متاحًا على الجهاز"
                        book.readable -> n.read(book,mark.optInt("p"),mark.optString("x"))
                        else -> n.open("book",book)
                    }
                }
            }.padding(horizontal=14.dp,vertical=11.dp), Arrangement.spacedBy(4.dp)) {
                Row(fill,Arrangement.spacedBy(7.dp),Alignment.CenterVertically) {
                    val what = if(hit.exact) "الجواب نفسه محفوظ" else if(hit.mark != null) "من تظليلاتك" else "جواب محفوظ"
                    Txt(what,12,P.link,true)
                    if(hit.mark != null) Txt(hit.mark.optString("n"),12,P.muted,lines=1)
                    Spacer(Modifier.weight(1f))
                    Icon(I.ChevronLeft,null,Modifier.size(17.dp),P.amber)
                }
                Head(hit.title,16,P.ink,lines=2)
                if (hit.excerpt.isNotBlank()) Txt(hit.excerpt,15,P.muted,lines=2,tall=1.55f)
            }
        }
    }
}

@Composable
private fun Asked(a: JSONObject) {
    val n = nav
    val q = a.getJSONObject("q")
    Line(I.History, titleOf(q), q.optString("title").take(22)) { n.open("answer", arg = 1, text = q.toString()) }
}

@Composable
fun AsksPage() {
    val s = lib
    var confirm by remember { mutableStateOf(false) }
    var legacy by remember { mutableStateOf(false) }
    Page("أسئلتك", extra = {
        if (s.asks.isNotEmpty() || s.hasLegacyAnswers)
            Round(I.DeleteOutline, "امسح الأسئلة", Color.White, Color.White.copy(.13f)) { confirm=true }
    }, gap = 0) {
        if (s.hasLegacyAnswers) Line(I.History, "سجلّ سابق على هذا الجهاز", "قرّر إن كنت تريد ضمّه إلى حسابك") { legacy = true }
        if (s.asks.isEmpty()) Txt("لا أسئلة محفوظة في هذا الملف الشخصي.", 15, P.muted)
        s.asks.forEach { Asked(it) }
    }
    if (legacy) Sheet("سجلّ سابق على هذا الجهاز", { legacy=false }) {
        Txt("كانت النسخة السابقة تحفظ أسئلة كل من استخدم هذا الجهاز في ملف واحد. استوردها فقط إذا كانت تخصّك. لن تُرفع إلى الخادم.",15,P.muted)
        Big("استيراد أسئلتي إلى هذا الملف") { s.importAnswers(); legacy=false }
        Big("اتركها منفصلة",kind=1) { legacy=false }
    }
    if (confirm) Sheet("مسح سجلّ الأسئلة؟", {confirm=false}) {
        Txt(if(s.hasLegacyAnswers) "ستُحذف الأسئلة المحفوظة لهذا الملف والسجلّ القديم المشترك على الجهاز." else "ستُحذف إجابات هذا الملف من الجهاز. ستبقى تظليلاتك وكتبك.",15,P.muted)
        Big("إبقاء الأسئلة") { confirm=false }
        Big("مسح السجلّ",kind=1) { s.forgetAsks();confirm=false }
    }
}

// ================================================================ صفحة الجواب
@Composable
fun AnswerPage(raw: String, only: Book?, savedOnly: Boolean = false) {
    val s = lib
    val n = nav
    val q = remember(raw) { JSONObject(raw) }
    var more by rememberSaveable { mutableStateOf("") }
    var reply by remember { mutableStateOf<Reply?>(null) }
    val ctx = LocalContext.current
    val scroll = rememberScrollState()
    val far = with(LocalDensity.current) { 70.dp.roundToPx() }
    Strip { scroll.value > far }
    Box(Modifier.fillMaxSize().background(P.bg)) {
        Column(Modifier.fillMaxSize().verticalScroll(scroll).imePadding()) {
            Crown(if (q.optString("mode") == "ask") "سؤالك" else q.optString("title"), extra = { reply?.takeIf { it.points.isNotEmpty() }?.let { r -> Round(I.Share, "شارك الجواب", Color.White, Color.White.copy(.13f)) { shareText(ctx, spoken(titleOf(q), r)) } } }) {
                Head(titleOf(q), if (titleOf(q).length > 60) 20 else 24, Color.White, Modifier.padding(top = 8.dp, end = 10.dp), tall = 1.5f)
            }
            Column(fill.padding(horizontal = 22.dp)) {
                Answer(q, { reply = it }, savedOnly = savedOnly) { c ->
                    when {
                        c.book > 0 && c.page > 0 -> n.read(c.open(),c.page - 1,c.quote)
                        q.has("_book") && s.find(q.optString("_book"))?.readable == true ->
                            s.find(q.optString("_book"))?.let { n.read(it, q.optInt("_page", -1), c.quote) }
                        else -> s.notice = "هذا شاهد من نصّك المحفوظ. افتح الكتاب من مكتبتك."
                    }
                }
            }
            Spacer(Modifier.navigationBarsPadding().height(96.dp))
        }
        if (reply != null && !reply!!.plain) Box(Modifier.align(Alignment.BottomCenter).fillMaxWidth().background(Brush.verticalGradient(listOf(P.bg.copy(0f), P.bg, P.bg))).navigationBarsPadding().imePadding().padding(horizontal = 18.dp).padding(top = 22.dp, bottom = 12.dp)) {
            Entry(more, "أكمل السؤال", plain = true, send = { val t = more; more = ""; n.open("answer", only, text = question(t, before = titleOf(q) + ". " + reply!!.lead, only = only).toString()) }) { more = it }
        }
    }
}

fun spoken(title: String, r: Reply) = buildString {
    append(title).append("\n\n"); if (r.lead.isNotBlank()) append(r.lead).append("\n\n")
    r.points.forEach { p -> append("• ").append(p.text).append('\n'); p.cites.forEach { append("«").append(it.quote).append("» [").append(it.source).append("]\n") }; append('\n') }
    append("من تطبيق وقتي ثمين، والنصوص من المكتبة الشاملة")
}

/** يسأل ثم يعرض: المراحل، فالجواب، فالمواضع. */
@Composable
fun Answer(q: JSONObject, got: (Reply?) -> Unit = {}, savedOnly: Boolean = false, open: (Cite) -> Unit) {
    val s = lib
    val id = remember(q) { requestId(q) }
    val previous = remember(id,s.owner) { s.answerTo(id) }
    var reply by remember(id, s.owner) { mutableStateOf(previous?.let { Reply(it) }) }
    var stage by remember(id, s.owner) { mutableStateOf(listOf<JSONObject>()) }
    var error by remember(id, s.owner) { mutableStateOf("") }
    var code by remember(id, s.owner) { mutableStateOf("") }
    var go by remember(id, s.owner) { mutableIntStateOf(0) }
    var approved by remember(id, s.owner) { mutableStateOf(false) }
    val consent = q.personalPrompt() && !approved
    LaunchedEffect(id, s.owner, go, approved, savedOnly) {
        if (reply != null) { got(reply); return@LaunchedEffect }
        if (savedOnly || consent) return@LaunchedEffect
        error = ""; stage = emptyList()
        try {
            val j = s.askOnce(q, retry = go > 0, localApproved = approved) { stage = stage + it }
            val r = Reply(j); reply = r; got(r)
        } catch (e: CancellationException) { throw e } catch (e: Exception) { code = (e as? ServiceError)?.code.orEmpty(); error = message(e) }
    }
    val r = reply
    when {
        error.isNotEmpty() -> Column(Modifier.padding(top = 12.dp)) { if (code == "yours") { Head("انتهت أسئلتك الأربعة اليوم", 20); Txt("تتجدد غدًا. وأجوبتك السابقة محفوظة في «أسئلتك».", 15, P.muted) } else Oops(error) { go++ } }
        savedOnly && r == null -> Txt("لم يعُد هذا الجواب في سجلّك. لم يُرسل أي سؤال.",15,P.muted)
        r == null && consent -> Column(fill, Arrangement.spacedBy(10.dp)) {
            Head("راجع النص قبل إرساله", 20)
            Txt("نشارك مع خدمة الأسئلة سؤالك وعنوان الكتاب واسم المؤلّف والنص أدناه. لن نرفع الملف.", 14, P.muted)
            val shared = listOf(q.optString("text"), q.optString("pick"), q.optString("before"))
                .filter { it.isNotBlank() }.distinct().joinToString("\n\n")
            if (shared.isNotBlank()) Box(fill.heightIn(max = 178.dp).background(P.cream, RoundedCornerShape(16.dp))
                    .verticalScroll(rememberScrollState()).padding(14.dp)) {
                Txt(shared, 16, P.ink, font = Taha, tall = 1.7f)
            }
            Big("أرسل السؤال مع النص") { approved = true }
        }
        r == null -> Seeking(stage, open)
        else -> {
            if (previous != null) Txt("من أسئلتك المحفوظة · لم تُخصم من حصتك", 13, P.link, true)
            Shown(q, r, open)
        }
    }
}

@Composable
private fun Arriving(wait: Long = 0, block: @Composable () -> Unit) {
    var on by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) { delay(wait); on = true }
    AnimatedVisibility(on, enter = fadeIn(tween(420)) + expandVertically(tween(420))) { block() }
}

/** الانتظار: المراحل كما تجري، ثم الاقتباسات واحدًا بعد واحد فور مطابقتها. */
@Composable
private fun Seeking(list: List<JSONObject>, open: (Cite) -> Unit) {
    val last = list.lastOrNull { it.optString("t") == "stage" }?.optString("s").orEmpty()
    val phrases = list.filter { it.optString("s") == "search" }.flatMap { it.strings("phrases") }
    val read = list.lastOrNull { it.optString("s") == "read" }
    val quotes = list.filter { it.optString("t") == "quote" }.map { cite(it) }
    Column(fill.padding(top = 18.dp).animateContentSize(), Arrangement.spacedBy(14.dp), Alignment.CenterHorizontally) {
        Cased(116, 116, 58) { TurningGlass(Modifier.size(57.dp, 92.dp), myGlass()) }
        Head(when (last) { "search" -> "نبحث في الكتب"; "read" -> "نقرأ ما وجدنا"; "write" -> if (quotes.isEmpty()) "نكتب من النصوص" else "وجدنا هذا، ونكتب الجواب"; "check" -> "نطابق الاقتباسات بنص الصفحات"; "page" -> "نقرأ الصفحة"; else -> "نفهم سؤالك" }, 18, P.link, center = true)
        if (read != null && read.optInt("books") > 1) Txt("${pagesWord(read.optInt("pages"))} من ${booksWord(read.optInt("books"))}", 14, P.muted)
        else if (read == null && phrases.isNotEmpty()) Txt(phrases.take(4).joinToString("، "), 14, P.muted, center = true, lines = 3)
        if (quotes.isNotEmpty()) Column(fill) { quotes.forEach { q -> key(q.quote) { Arriving { Box(Modifier.padding(bottom = 10.dp)) { Quoted(q, open) } } } } }
        else Column(fill) {
            arr(read?.optJSONArray("list")).distinctBy { it.optInt("b") }.take(6).forEachIndexed { i, b ->
                Arriving(i * 170L) {
                    Row(fill.padding(vertical = 8.dp), Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
                        Icon(I.AutoStories, null, Modifier.size(17.dp), P.gold); Txt(b.optString("title").substringBefore(" - "), 14, P.ink, lines = 1, mod = Modifier.weight(1f)); Txt(b.optString("author"), 13, P.muted, lines = 1, mod = Modifier.widthIn(max = 120.dp))
                    }
                }
            }
        }
    }
}

@Composable
private fun Shown(q: JSONObject, r: Reply, open: (Cite) -> Unit) {
    val s = lib
    val n = nav
    val ctx = LocalContext.current
    val mode = q.optString("mode")
    Column(fill.padding(top = 4.dp), Arrangement.spacedBy(18.dp)) {
        if (r.none) {
            Head(if (r.outside) "هذا خارج ما تتناوله هذه الكتب" else if (r.plain) "لم نجد موضعًا بهذه الكلمات" else "لم نجد جوابه في الكتب", 20)
            Txt(if (r.outside) "اسأل عمّا في كتب التفسير والحديث والفقه والتاريخ والأدب واللغة." else "لا نكتب لك جوابًا بلا نص يدل عليه. جرّب صياغة أخرى أو كلمات أقرب إلى لفظ الكتب.", 15, P.muted)
        }
        if (r.plain && !r.none) Txt("هذه مواضع تتصل بسؤالك من المكتبة الشاملة. " + if (r.spent) "انتهت حصة الصياغة الذكية لليوم، وتتجدد غدًا." else "الصياغة الذكية غير متاحة الآن.", 14, P.muted)
        if (r.points.isNotEmpty() && r.pages > 0) {
            val proofs = r.points.flatMap { it.cites }.distinctBy { Triple(it.book, it.page, it.quote) }
            Row(fill.background(P.soft,round).padding(horizontal=13.dp,vertical=11.dp), Arrangement.spacedBy(9.dp), Alignment.CenterVertically) {
                Icon(I.Verified,null,Modifier.size(22.dp), P.link)
                Column(Modifier.weight(1f)) {
                    Txt(when (proofs.size) { 1 -> "شاهد من النص"; 2 -> "شاهدان من النص"; in 3..10 -> ar(proofs.size) + " شواهد من النصوص"; else -> ar(proofs.size) + " شاهدًا" },14,P.link,true)
                    Txt("شمل البحث " + pagesWord(r.pages) + " من " + booksWord(r.books),12,P.muted)
                }
            }
        }
        if (r.lead.isNotBlank()) SelectionContainer { Txt(r.lead, 20, P.ink, font = Taha, tall = 1.85f) }
        Ages(r)
        r.points.forEachIndexed { i, p ->
            val tag = listOf("يوافق", "يخالف", "يزيد").firstOrNull { mode == "compare" && p.text.startsWith(it) }
            val named = mode in listOf("words", "people", "hadith") && ':' in p.text
            Column(fill, Arrangement.spacedBy(9.dp)) {
                if (named) { if (i == 0 || r.points[i - 1].text.substringBefore(':') != p.text.substringBefore(':')) Head(p.text.substringBefore(':').trim(), 19, P.link); Txt(p.text.substringAfter(':').trim(), 15, tall = 1.75f) }
                else Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    if (tag != null) Box(Modifier.padding(top = 2.dp).background(if (tag == "يزيد") P.cream else P.soft, CircleShape).padding(horizontal = 11.dp, vertical = 3.dp)) { Txt(tag, 12, if (tag == "يزيد") P.amber else P.link, true, tall = 1.5f) }
                    else Box(Modifier.padding(top = 2.dp).size(23.dp).border(1.2.dp, P.gold, CircleShape), Alignment.Center) { Txt(ar(i + 1), 12, P.amber, true, tall = 1.15f) }
                    Txt(if (tag != null && p.text.startsWith("$tag:")) p.text.removePrefix("$tag:").trim() else p.text, 15, bold = true, tall = 1.75f, mod = Modifier.weight(1f))
                }
                p.cites.forEach { Quoted(it, open) }
            }
        }
        if (r.quiz.isNotEmpty()) Exam(r.quiz, open)
        if (r.plain) r.seen.forEach { Quoted(it, open) }
        else if (r.seen.isNotEmpty() && mode !in listOf("quiz", "summary", "words")) {
            var all by remember { mutableStateOf(false) }
            Column { Section(if (r.none) "مواضع قريبة من سؤالك" else "مواضع أخرى قد تفيدك", if (all || r.none) "" else "اعرضها") { all = true }; AnimatedVisibility(all || r.none) { Column(Modifier.padding(top = 10.dp), Arrangement.spacedBy(10.dp)) { r.seen.take(6).forEach { Quoted(it, open) } } } }
        }
        if (r.follow.isNotEmpty()) Column { Section("تابع السؤال"); r.follow.forEach { f -> Line(I.Ask, f) { n.open("answer", text = question(f, before = titleOf(q) + ". " + r.lead).toString()) } } }
        if (r.points.isNotEmpty()) {
            Row(fill, Arrangement.spacedBy(8.dp)) {
                Chip("انسخ مع المصادر", false, I.ContentCopy) { (ctx.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager).setPrimaryClip(ClipData.newPlainText("وقتي ثمين", spoken(titleOf(q), r))); s.notice = "نُسخ الجواب ومصادره" }
                Chip("شارك", false, I.Share) { shareText(ctx, spoken(titleOf(q), r)) }
            }
            Txt("صاغ الجواب ذكاء اصطناعي من هذه النصوص وحدها. ليس فتوى، فراجع الموضع واسأل أهل العلم في مسألتك.", 12, P.muted, tall = 1.7f)
        }
    }
}

@Composable
private fun Quoted(c: Cite, open: (Cite) -> Unit) {
    Column(fill.press { open(c) }.background(P.cream, RoundedCornerShape(18.dp)).padding(start = 16.dp, end = 14.dp, top = 11.dp, bottom = 11.dp), Arrangement.spacedBy(5.dp)) {
        Txt(c.quote, 18, P.ink, font = Taha, tall = 1.82f, lines = 9)
        Row(fill, Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
            Txt(c.source, 12, P.amber, mod = Modifier.weight(1f), lines = 2, tall = 1.5f)
            Txt(if (c.here) "في صفحتك" else "افتح", 12, P.link, true); Icon(I.ChevronLeft, null, Modifier.size(15.dp), P.link)
        }
    }
}

/** أصحاب الأقوال على خط القرون، من تاريخ وفاة كل مؤلف. */
@Composable
private fun Ages(r: Reply) {
    val men = r.points.flatMap { it.cites }.filter { it.author != "من مقدمة التحقيق" }.mapNotNull { c -> Shamela.book(c.book)?.takeIf { it.death in 1..1500 } }.distinctBy { it.author }.sortedBy { it.death }
    if (men.size < 3) return
    Column(fill, Arrangement.spacedBy(6.dp)) {
        Txt("أصحاب هذه الكتب عبر القرون", 12, P.muted)
        val line = P.line
        LazyRow(fill, horizontalArrangement = Arrangement.spacedBy(0.dp)) {
            itemsIndexed(men) { i, b ->
                Column(Modifier.width(104.dp).drawBehind {
                    val y = 7.dp.toPx(); val x = size.width - 7.dp.toPx()
                    drawLine(line, Offset(if (i == men.lastIndex) x else 0f, y), Offset(if (i == 0) x else size.width, y), 1.5.dp.toPx())
                    drawCircle(P.gold, 5.dp.toPx(), Offset(x, y)); drawCircle(Color.White, 2.dp.toPx(), Offset(x, y))
                }.padding(top = 18.dp, end = 10.dp)) { Txt(b.author, 13, P.ink, true, lines = 1); Txt("ت ${ar(b.death)} هـ", 12, P.muted) }
            }
        }
    }
}

@Composable
private fun Exam(list: List<Poser>, open: (Cite) -> Unit) {
    val picked = remember(list) { mutableStateMapOf<Int, String>() }
    list.forEachIndexed { i, x ->
        val options = remember(x) { (x.wrong + x.right).shuffled(java.util.Random(x.q.hashCode().toLong())) }
        val mine = picked[i]
        Column(fill, Arrangement.spacedBy(8.dp)) {
            Head(x.q, 18, tall = 1.55f)
            options.forEach { o ->
                val right = mine != null && o == x.right
                val wrong = mine == o && o != x.right
                Row(fill.press(mine == null) { picked[i] = o }.background(if (right) P.teal else if (wrong) P.cream else P.card, RoundedCornerShape(16.dp)).padding(horizontal = 16.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                    Txt(o, 15, if (right) Color.White else P.ink, right, Modifier.weight(1f)); if (right) Icon(I.Check, null, Modifier.size(19.dp), P.honey) else if (wrong) Icon(I.Close, null, Modifier.size(18.dp), P.amber)
                }
            }
            AnimatedVisibility(mine != null) { Quoted(x.cite, open) }
        }
    }
    if (picked.size == list.size) Head("أصبت ${ar(picked.count { (i, o) -> list[i].right == o })} من ${ar(list.size)}", 19, P.link)
}

// ================================================================ السؤال من داخل الكتاب
private class Tool(val mode: String, val title: String, val icon: ImageVector)
private val tools = listOf(
    Tool("explain", "اشرح", I.Explain), Tool("compare", "قارن بكتب أخرى", I.Compare), Tool("words", "معاني الكلمات", I.Words), Tool("people", "من الأعلام هنا؟", I.Users),
    Tool("hadith", "خرّج الأحاديث", I.Scroll), Tool("summary", "لخّص", I.Summary), Tool("quiz", "اختبر فهمي", I.Quiz)
)

/** [page] من صفر. [own] نص الصفحة إن كان الكتاب من جهاز القارئ. */
@Composable
fun AskSheet(b: Book, page: Int, place: String, pick: String, own: String, first: String = "", close: () -> Unit, jump: (Cite) -> Unit) {
    val n = nav
    var text by remember { mutableStateOf("") }
    var q by remember { mutableStateOf(if (first.isEmpty()) null else question("", first, b = b, page = page, pick = pick, own = own)) }
    Sheet("", close) {
        val now = q
        Row(fill, Arrangement.spacedBy(12.dp), Alignment.CenterVertically) {
            if (now != null) Round(I.ArrowForward, "أدوات أخرى", size = 38) { q = null }
            Column(Modifier.weight(1f)) {
                Head(if (now != null) titleOf(now) else if (pick.isBlank()) "اسأل عن هذه الصفحة" else "اسأل عن هذه العبارة", 21)
                Txt(listOf(b.title, place).filter { it.isNotBlank() }.joinToString("، "), 13, P.muted, lines = 1)
            }
        }
        if (pick.isNotBlank()) Box(fill.background(P.cream, RoundedCornerShape(16.dp)).padding(horizontal = 14.dp, vertical = 8.dp)) { Txt(pick, 17, P.ink, font = Taha, tall = 1.75f, lines = if (now == null) 3 else 2) }
        if (now == null) {
            val st = lib
            LaunchedEffect(Unit) { st.countAsks() }
            Drops(st.asksLeft, P.ink)
            tools.chunked(2).forEachIndexed { i, row ->
                Row(fill, Arrangement.spacedBy(10.dp)) {
                    row.forEach { t ->
                        Row(Modifier.weight(1f).heightIn(min = 54.dp).press { q = question("", t.mode, b = b, page = page, pick = pick, own = own) }.background(if (i == 0) P.teal else P.card, RoundedCornerShape(17.dp)).padding(horizontal = 14.dp, vertical = 8.dp), Arrangement.spacedBy(11.dp), Alignment.CenterVertically) {
                            Icon(t.icon, null, Modifier.size(20.dp), if (i == 0) P.honey else P.link); Txt(t.title, 14, if (i == 0) Color.White else P.ink, true, tall = 1.4f, lines = 2)
                        }
                    }
                    if (row.size == 1) Spacer(Modifier.weight(1f))
                }
            }
            Entry(text, "اكتب سؤالك عنها", plain = true, send = { q = question(text, "page", b = b, page = page, pick = pick, own = own) }) { text = it }
        } else {
            Answer(now) { c -> if (c.here || c.book == b.sh && b.sh > 0) jump(c) else { close(); n.read(c.open(), c.page - 1, c.quote) } }
            Entry(text, "اسأل أكثر", plain = true, send = { q = question(text, "page", b = b, page = page, pick = pick, own = own); text = "" }) { text = it }
        }
    }
}
