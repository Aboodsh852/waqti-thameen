package app.waqti.thameen

import android.app.Application
import android.util.LruCache
import kotlinx.coroutines.*
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import org.json.*
import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.text.Normalizer
import java.util.concurrent.ConcurrentHashMap

/** أقسام المكتبة الشاملة بأرقامها في الموقع، وجناح كل قسم في مكتبة التطبيق. */
class Hall(val title: String, val line: String, val cats: List<Int>)

val categories = listOf(
    "", "العقيدة", "الفرق والردود", "التفسير", "علوم القرآن", "التجويد والقراءات", "كتب السنة", "شروح الحديث", "التخريج والأطراف",
    "العلل والسؤالات", "علوم الحديث", "أصول الفقه", "القواعد الفقهية", "المنطق", "الفقه الحنفي", "الفقه المالكي", "الفقه الشافعي",
    "الفقه الحنبلي", "الفقه العام", "مسائل فقهية", "السياسة الشرعية", "الفرائض والوصايا", "الفتاوى", "الرقائق والآداب",
    "السيرة النبوية", "التاريخ", "التراجم والطبقات", "الأنساب", "البلدان والرحلات", "كتب اللغة", "الغريب والمعاجم", "النحو والصرف",
    "الأدب", "العروض والقوافي", "الدواوين الشعرية", "البلاغة", "الجوامع", "فهارس الكتب", "الطب", "كتب عامة", "علوم أخرى"
)
val halls = listOf(
    Hall("القرآن وعلومه", "تفسيره وعلومه وقراءاته", listOf(3, 4, 5)),
    Hall("الحديث الشريف", "متونه وشروحه ورجاله", listOf(6, 7, 10, 8, 9)),
    Hall("السيرة والتاريخ", "سِيَر الناس وأخبار البلدان", listOf(24, 25, 26, 28, 27)),
    Hall("الرقائق والآداب", "ما يليّن القلب ويهذّب النفس", listOf(23)),
    Hall("الأدب واللغة", "الشعر والنثر ومفاتيح العربية", listOf(32, 34, 35, 29, 30, 31, 33)),
    Hall("الفقه وأصوله", "المذاهب والمسائل والفتاوى", listOf(18, 14, 15, 16, 17, 19, 22, 11, 12, 20, 21)),
    Hall("العقيدة والفِرق", "أصول الإيمان وما كُتب فيها", listOf(1, 2)),
    Hall("معارف عامة", "الطب والمنطق والجوامع وغيرها", listOf(39, 36, 38, 13, 40, 37))
)

fun hallOf(cat: Int) = halls.indexOfFirst { cat in it.cats }.coerceAtLeast(0)

class Trail(val title: String, val line: String, val books: List<Int>)

val paths = listOf(
    Trail("قيمة الوقت", "كيف نظر العلماء إلى أعمارهم", listOf(96882, 12028, 9884, 765, 22367)),
    Trail("أول الطريق", "كتب قصيرة تُختم في أيام", listOf(12836, 96882, 31457, 11371, 9246)),
    Trail("صحبة النبي ﷺ", "سيرته وشمائله وهديه", listOf(9820, 23647, 31457, 21713)),
    Trail("زاد القلب", "رقائق تُقرأ على مهل", listOf(98093, 212, 98087, 18128, 6944, 199)),
    Trail("أرض الله الواسعة", "رحلات كتبها أصحابها", listOf(11203, 11769, 37031, 21564)),
    Trail("مجلس الأدب", "نوادر وحِكَم وبيان", listOf(26537, 10501, 10518, 23790, 11755, 11253)),
    Trail("مع السنّة", "من الأربعين إلى رياض الصالحين", listOf(12836, 21812, 12014, 12991))
)

private val strip = Regex("[\\p{Mn}ـ\\u200e\\u200f]")
fun normalize(v: String): String {
    val s = StringBuilder(strip.replace(Normalizer.normalize(v.lowercase(), Normalizer.Form.NFKD), ""))
    for (i in s.indices) when (s[i]) {
        'أ', 'إ', 'آ', 'ٱ' -> s.setCharAt(i, 'ا')
        'ى', 'ئ' -> s.setCharAt(i, 'ي')
        'ة' -> s.setCharAt(i, 'ه')
        'ؤ' -> s.setCharAt(i, 'و')
    }
    return s.trim().toString()
}

/** كم حرفًا يفصل كلمتين: زيادة أو نقص أو إبدال أو تقديم حرف على جاره. يتوقف حين يتجاوز [most]. */
fun apart(a: String, b: String, most: Int): Int {
    if (kotlin.math.abs(a.length - b.length) > most) return most + 1
    var two = IntArray(b.length + 1); var last = IntArray(b.length + 1) { it }
    for (i in 1..a.length) {
        val row = IntArray(b.length + 1); row[0] = i; var low = i
        for (j in 1..b.length) {
            val same = a[i - 1] == b[j - 1]
            var v = minOf(last[j] + 1, row[j - 1] + 1, last[j - 1] + if (same) 0 else 1)
            if (i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1]) v = minOf(v, two[j - 2] + 1)
            row[j] = v; if (v < low) low = v
        }
        if (low > most) return most + 1
        two = last; last = row
    }
    return last[b.length]
}

/** أقرب المفاتيح إلى ما كُتب مع خطأ إملائي: حرف في الكلمة، وحرفان في الطويلة، والقصيرة كما هي. */
fun nearKeys(keys: List<String>, q: String, limit: Int): List<Int> {
    val words = normalize(q).split(' ').filter { it.length > 1 }
    if (words.isEmpty()) return emptyList()
    return keys.indices.mapNotNull { i ->
        var sum = 0; var parts: List<String>? = null
        for (w in words) {
            if (keys[i].contains(w)) continue
            val bare = w.removePrefix("ال"); val most = if (bare.length < 4) 0 else if (bare.length < 7) 1 else 2
            val all = parts ?: keys[i].split(' ').map { it.removePrefix("ال") }.also { parts = it }
            val best = all.minOf { apart(bare, it, most) }
            if (best > most) return@mapNotNull null
            sum += best
        }
        Triple(sum, keys[i].length, i)
    }.sortedWith(compareBy({ it.first }, { it.second })).take(limit).map { it.third }
}

fun century(death: Int) = if (death <= 0) 0 else (death - 1) / 100 + 1
val centuryNames = listOf(
    "", "الأول", "الثاني", "الثالث", "الرابع", "الخامس", "السادس", "السابع", "الثامن", "التاسع", "العاشر",
    "الحادي عشر", "الثاني عشر", "الثالث عشر", "الرابع عشر", "الخامس عشر"
)

/** نمط جزء من النص كما علّمه محرّرو الشاملة. */
class Span(val from: Int, val to: Int, val kind: String)
class Para(val text: String, val spans: List<Span>, val foot: Boolean, val head: Boolean)
class ShPage(val id: Int, val part: String, val num: Int, val title: String, val paras: List<Para>) {
    val words = paras.filter { !it.foot }.sumOf { p -> p.text.count { it == ' ' } + 1 }
    val place
        get() = listOfNotNull(
            part.takeIf { it.isNotBlank() && it != "null" && it != "0" }?.let { if (it.all(Char::isDigit)) "ج ${ar(it)}" else it },
            if (num > 0) "ص ${ar(num)}" else null
        ).joinToString(" · ")
}

class Chapter(val page: Int, val title: String, val branch: Int, val depth: Int = 0)
class ShCard(val pages: Int, val about: String, val toc: List<Chapter>, val volumes: List<Pair<String, Int>>)
class Hit(val book: Int, val page: Int, val title: String, val author: String, val place: String, val parts: List<Pair<String, Boolean>>)

object Shamela {
    const val SITE = "https://shamela.ws/"
    private val gate = Semaphore(3)
    private val memory = LruCache<String, ShPage>(90)
    private val cards = ConcurrentHashMap<Int, ShCard>()
    private lateinit var root: File

    @Volatile
    var rows: List<Book> = emptyList()
        private set
    private var keys: List<String> = emptyList()
    private var byId: Map<String, Book> = emptyMap()
    val counts = IntArray(41)

    @Synchronized
    fun prepare(app: Application) {
        root = File(app.filesDir, "shamela").apply { mkdirs() }
        if (rows.isNotEmpty()) return
        val list = ArrayList<Book>(8700)
        val k = ArrayList<String>(8700)
        app.assets.open("shamela.tsv").bufferedReader().useLines { lines ->
            lines.forEach {
                val f = it.split('\t')
                val cat = f[3].toInt()
                list.add(Book("sh-" + f[0], f[1], f[2], topic = categories[cat], cat = cat, death = f[4].toInt(), length = f[5].toInt(), volumes = f[6].toInt()))
                k.add(normalize(f[1] + " " + f[2]))
                counts[cat]++
            }
        }
        keys = k
        byId = list.associateBy { it.id }
        rows = list
    }

    fun book(id: String) = byId[id]
    fun book(id: Int) = byId["sh-$id"]

    fun find(q: String, limit: Int = 60): List<Book> {
        val words = normalize(q).split(' ').filter { it.isNotBlank() }
        if (words.isEmpty()) return emptyList()
        val whole = words.joinToString(" ")
        return keys.indices.filter { i -> words.all { keys[i].contains(it) } }
            .sortedBy { i -> (when { keys[i].startsWith(whole) -> 0; keys[i].contains(whole) -> 1; else -> 2 }) * 1000 + rows[i].title.length }
            .take(limit).map { rows[it] }
    }

    /** حين لا يطابق شيء ما كُتب: أقرب العناوين والأسماء إليه. */
    fun near(q: String, limit: Int = 8): List<Book> = nearKeys(keys, q, limit).map { rows[it] }

    private fun open(path: String, form: String? = null): String {
        val c = URL(SITE + path).openConnection() as HttpURLConnection
        c.connectTimeout = 12000
        c.readTimeout = 25000
        c.setRequestProperty("User-Agent", "WaqtiThameen/1.0 (Android reading app)")
        c.setRequestProperty("X-Requested-With", "XMLHttpRequest")
        try {
            if (form != null) {
                val b = form.toByteArray()
                c.doOutput = true
                c.setRequestProperty("Content-Type", "application/x-www-form-urlencoded; charset=UTF-8")
                c.setFixedLengthStreamingMode(b.size)
                c.outputStream.use { it.write(b) }
            }
            if (c.responseCode == 404) throw ServiceError("missing")
            if (c.responseCode !in 200..299) throw IOException("HTTP ${c.responseCode}")
            return c.inputStream.bufferedReader().use { it.readText() }
        } finally {
            c.disconnect()
        }
    }

    /** للاختبار وحده: شبكة تمثيلية بطيئة أو مقطوعة. */
    internal var wire: ((String) -> String)? = null

    private suspend fun get(path: String, form: String? = null): String = withContext(Dispatchers.IO) {
        wire?.let { return@withContext it(path) }
        gate.withPermit {
            try {
                open(path, form)
            } catch (e: ServiceError) {
                throw e
            } catch (e: IOException) {
                delay(700)
                open(path, form)
            }
        }
    }

    private fun dir(book: Int) = File(root, book.toString()).apply { mkdirs() }
    // Searches must never start a download, even if a file is removed while walking the directory.
    suspend fun available(book: Int): List<Int> = withContext(Dispatchers.IO) {
        File(root, book.toString()).list().orEmpty().mapNotNull {
            if (it.endsWith(".json")) it.removeSuffix(".json").toIntOrNull()?.takeIf { n -> n > 0 } else null
        }.sorted()
    }
    suspend fun offlineText(book: Int, page: Int, marks: Boolean): List<String> = withContext(Dispatchers.IO) {
        val f = File(File(root, book.toString()), "$page.json")
        if (!f.isFile) return@withContext emptyList()
        memory.get("$book/$page/$marks")?.let { return@withContext it.paras.map { p -> p.text } }
        try { paragraphs(JSONObject(f.readText()).getString("nass"), marks).map { it.text } }
        catch (_: IOException) { emptyList() }
        catch (_: JSONException) { emptyList() }
    }
    fun has(book: Int, page: Int) = File(File(root, book.toString()), "$page.json").isFile
    fun stored(book: Int) = File(root, book.toString()).list()?.count { it.endsWith(".json") && it != "card.json" } ?: 0
    fun forget(book: Int) { File(root, book.toString()).deleteRecursively() }
    fun size() = root.walkBottomUp().filter { it.isFile }.sumOf { it.length() }
    fun clear() {
        root.listFiles()?.forEach { it.deleteRecursively() }
        memory.evictAll()
        cards.clear()
    }

    private fun save(f: File, text: String) {
        val t = File.createTempFile("page", ".tmp", f.parentFile)
        t.writeText(text)
        if (!t.renameTo(f)) t.delete()
    }

    // The reading surface and its tools often ask for exactly the same uncached page.
    private val pageLocks = Array(48) { Mutex() }
    suspend fun page(book: Int, id: Int, marks: Boolean = true): ShPage {
        val key = "$book/$id/$marks"
        memory.get(key)?.let { return it }
        return pageLocks[Math.floorMod(book * 31 + id, pageLocks.size)].withLock {
            memory.get(key) ?: loadPage(book, id, marks).also { memory.put(key, it) }
        }
    }

    private suspend fun loadPage(book: Int, id: Int, marks: Boolean): ShPage {
        val f = File(File(root, book.toString()), "$id.json")
        val raw = withContext(Dispatchers.IO) { if (f.isFile) f.readText() else null } ?: get("ajax/pageContent/$book/$id").also { text ->
            if (!JSONObject(text).has("nass")) throw ServiceError("missing")
            withContext(Dispatchers.IO) { dir(book); save(f, text) }
        }
        return withContext(Dispatchers.Default) {
            val j = JSONObject(raw)
            ShPage(id, j.optString("part"), j.optInt("pageNum"), plain(j.optString("title").takeIf { it != "null" }.orEmpty()), paragraphs(j.getString("nass"), marks))
        }
    }

    suspend fun card(book: Int): ShCard {
        cards[book]?.let { return it }
        val f = File(File(root, book.toString()), "card.json")
        val cached = withContext(Dispatchers.IO) {
            if (f.isFile) runCatching { JSONObject(f.readText()) }.getOrNull() else null
        }
        val old = cached?.takeIf { System.currentTimeMillis() - f.lastModified() < 30L * 86400000 }
        val j = old ?: try { coroutineScope {
            val a = async { get("book/$book") }
            val b = async { get("book/$book/1") }
            val made = buildCard(a.await(), b.await())
            withContext(Dispatchers.IO) { dir(book); save(f, made.toString()) }
            made
        } } catch (e: CancellationException) { throw e } catch (e: Exception) { cached ?: throw e }
        return ShCard(
            j.getInt("pages"), j.getString("about"),
            arr(j.getJSONArray("toc")).map { Chapter(it.getInt("p"), it.getString("t"), it.getInt("b")) },
            arr(j.getJSONArray("vols")).map { it.getString("t") to it.getInt("p") }
        ).also { cards[book] = it }
    }

    fun buildCard(home: String, first: String): JSONObject {
        val last = Regex("/(\\d+)#p1\" class=\"btn btn-default\" aria-label=\"الصفحة الأخيرة").find(first)?.groupValues?.get(1)?.toInt() ?: 1
        val card = home.substringAfter("فهرس الموضوعات</h2>", "").substringBefore("<hr>").substringBefore("<div class=\"betaka-index\"")
        val about = plain(card.replace(Regex("<br ?/?>"), "\n"))
        val toc = JSONArray()
        chapters(home.substringAfter("betaka-index", "").substringAfter("<ul>", "").substringBefore("</article>"))
            .forEach { toc.put(obj("p" to it.page, "t" to it.title, "b" to it.branch)) }
        val vols = JSONArray()
        Regex("<li><a href=\"[^\"]*/(\\d+)#p1\"[^>]*>(.*?)</a></li>").findAll(first.substringAfter("رقم الجزء</li>", "").substringBefore("</ul>"))
            .forEach { vols.put(obj("p" to it.groupValues[1].toInt(), "t" to plain(it.groupValues[2]))) }
        return obj("pages" to last, "about" to about, "toc" to toc, "vols" to vols)
    }

    private val chapterLink = Regex("(?:<button[^>]*data-id=\"(\\d+)\"[^>]*></button>)?<a href=\"[^\"]*/book/\\d+/(\\d+)[^\"]*\"[^>]*>(.*?)</a>", RegexOption.DOT_MATCHES_ALL)
    private fun chapters(html: String, depth: Int = 0) =
        chapterLink.findAll(html).map { Chapter(it.groupValues[2].toInt(), plain(it.groupValues[3]), it.groupValues[1].toIntOrNull() ?: 0, depth) }.toList()

    suspend fun children(book: Int, c: Chapter) = chapters(get("ajax/titlechilds/$book/${c.branch}"), c.depth + 1)

    /** ترجمة الراوي: أزواج (العنوان، القيمة)، وأقوال الجرح والتعديل بلا عنوان. */
    suspend fun narrator(id: Int): List<Pair<String, String>> {
        val html = get("ajax/tarjama/$id")
        return Regex("<p>(.*?)</p>", RegexOption.DOT_MATCHES_ALL).findAll(html).map { it.groupValues[1] }.mapNotNull { p ->
            val m = Regex("^\\s*<b>([^<]{2,40}):</b>(.*)$", RegexOption.DOT_MATCHES_ALL).find(p)
            if (m != null) ar(plain(m.groupValues[1])) to ar(plain(m.groupValues[2])) else plain(p).takeIf { it.length > 3 }?.let { "" to ar(it) }
        }.filter { it.second.isNotBlank() }.toList()
    }
    /** صفحة التطبيق التي تقابل الجزء والصفحة المطبوعين. */
    suspend fun printed(book: Int, part: String, page: Int) = get("ajax/pagenum2id/$book/${URLEncoder.encode(part, "UTF-8")}/$page").trim().toIntOrNull()

    class Found(val hits: List<Hit>, val more: Boolean)

    suspend fun search(term: String, book: Int? = null, cats: List<Int> = emptyList(), page: Int = 1): Found {
        val form = buildString {
            append("term=").append(URLEncoder.encode(term.trim(), "UTF-8"))
            if (book != null) append("&books%5B%5D=$book")
            cats.forEach { append("&aqsam%5B%5D=$it") }
            if (page > 1) append("&page=$page")
        }
        val html = get("ajax/search", form)
        return withContext(Dispatchers.Default) { results(html) }
    }

    fun results(html: String): Found {
        val hits = html.split("<article class=\"srch-result\">").drop(1).mapNotNull { a ->
            val ref = Regex("/book/(\\d+)/(\\d+)").find(a) ?: return@mapNotNull null
            val head = a.substringBefore("</div>")
            val snip = a.substringAfter("srch-snippet-text\">", "").substringBefore("</span> <button").substringBefore("</p>")
            val parts = ArrayList<Pair<String, Boolean>>()
            snip.split("<em>").forEachIndexed { i, s ->
                if (i == 0) parts.add(plain(s, false).replace("***", " … ").trimStart(' ', ':', '،', '.', '؛', '-', '*', ')', ']') to false)
                else {
                    parts.add(plain(s.substringBefore("</em>"), false) to true)
                    parts.add(plain(s.substringAfter("</em>", ""), false).replace("***", " … ") to false)
                }
            }
            Hit(
                ref.groupValues[1].toInt(), ref.groupValues[2].toInt(),
                plain(head.substringAfter("text-primaryy\">").substringBefore("</span>")),
                plain(head.substringAfter("text-gray\">", "").substringBefore("</span>")).trim('[', ']'),
                ar(plain(head.substringAfter("srch-page-ref\">", "").substringBefore("</span>")).trim('(', ')')),
                parts.filter { it.first.isNotEmpty() }
            )
        }
        return Found(hits, html.contains("bu_srch_more"))
    }

    private val tag = Regex("<[^>]+>")
    private val entity = Regex("&(#x?[0-9a-fA-F]+|[a-z]+);")
    private fun decode(s: String) = if ('&' !in s) s else entity.replace(s) { m ->
        val v = m.groupValues[1]
        when {
            v == "nbsp" -> " "
            v == "amp" -> "&"
            v == "lt" -> "<"
            v == "gt" -> ">"
            v == "quot" -> "\""
            v == "laquo" -> "«"
            v == "raquo" -> "»"
            v.startsWith("#x") -> v.drop(2).toIntOrNull(16)?.let { String(Character.toChars(it)) } ?: ""
            v.startsWith("#") -> v.drop(1).toIntOrNull()?.let { String(Character.toChars(it)) } ?: ""
            else -> ""
        }
    }

    fun plain(s: String, trim: Boolean = true) = decode(tag.replace(s, "")).let { if (trim) it.trim() else it }
    private val vowels = Regex("[\\u064B-\\u0652\\u0656-\\u065F]")
    fun bare(s: String) = vowels.replace(s, "")
    private val copyButton = Regex("<a [^>]*btn_tag[^>]*>.*?</a>", RegexOption.DOT_MATCHES_ALL)
    private val piece = Regex("<[^>]+>|[^<]+")
    private val className = Regex("class=\"([a-z0-9]+)")
    private val narratorLink = Regex("/narrator/(\\d+)")

    /** يحوّل صفحة الشاملة إلى فقرات بأنماطها. الحواشي بعد الخط الفاصل تُعلّم وحدها. */
    fun paragraphs(html: String, marks: Boolean = true): List<Para> {
        val out = ArrayList<Para>()
        val text = StringBuilder()
        val spans = ArrayList<Span>()
        val stack = ArrayList<Pair<String, Int>>()
        var foot = false
        fun flush() {
            while (text.isNotEmpty() && text.last().isWhitespace()) text.deleteCharAt(text.length - 1)
            stack.forEach { (k, s) -> if (k.isNotEmpty() && k != "anchor" && s < text.length) spans.add(Span(s, text.length, k)) }
            if (text.any { it.isLetter() || it in '﵀'..'﷿' }) {
                val t = text.toString()
                val good = spans.mapNotNull { s -> Span(s.from, minOf(s.to, t.length), s.kind).takeIf { it.from < it.to } }
                val head = !foot && t.length < 110 && good.any { it.kind in listOf("c4", "title") && it.to - it.from >= t.length - 2 }
                out.add(Para(t, good, foot, head))
            }
            text.clear()
            spans.clear()
            for (i in stack.indices) stack[i] = stack[i].first to 0
        }
        piece.findAll(copyButton.replace(html, "")).forEach { m ->
            val v = m.value
            if (v[0] != '<') {
                var t = decode(v).replace('\n', ' ').replace('\r', ' ').replace('⦗', '[').replace('⦘', ']')
                if (!marks) t = vowels.replace(t, "")
                if (text.isEmpty()) t = t.trimStart()
                text.append(t)
            } else when {
                v.startsWith("<p") -> { flush(); stack.clear(); if (v.contains("hamesh")) foot = true }
                v.startsWith("</p") -> { flush(); stack.clear() }
                v.startsWith("<hr") -> { flush(); foot = true }
                v.startsWith("<br") -> flush()
                v.startsWith("<span") -> stack.add((className.find(v)?.groupValues?.get(1) ?: "") to text.length)
                v.startsWith("<h") -> stack.add("title" to text.length)
                v.startsWith("<b>") || v.startsWith("<strong") -> stack.add("" to text.length)
                v.startsWith("<a") -> stack.add((narratorLink.find(v)?.let { "n" + it.groupValues[1] } ?: "") to text.length)
                v.startsWith("</span") || v.startsWith("</h") || v.startsWith("</b>") || v.startsWith("</a") || v.startsWith("</strong") -> if (stack.isNotEmpty()) {
                    val (k, s) = stack.removeAt(stack.lastIndex)
                    if (k.isNotEmpty() && k != "anchor" && s < text.length) spans.add(Span(s, text.length, k))
                }
            }
        }
        flush()
        return out
    }
}
