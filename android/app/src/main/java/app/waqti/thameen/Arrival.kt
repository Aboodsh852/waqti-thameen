package app.waqti.thameen

import androidx.compose.runtime.Composable
import org.json.JSONArray
import org.json.JSONObject

// من قرأ بلا حساب ثم دخل: قراءته تنتقل إلى حسابه، ولا تُحسب مرتين. الجمع نفسه في الآيفون (Arrival.swift)، ويختبران بالمثال نفسه.

private val sums = listOf("min-", "pg-", "cat-", "cen-", "bs-", "bp-", "qt-")
private val totals = setOf("bonus", "goals", "sits", "quests", "reviews", "words", "wsec")
private val marks = listOf("saved-", "done-", "own-", "quest-")
private val places = listOf("pos-", "total-", "spot-")
private val others = listOf("long-", "marks-", "note-", "plan-", "open-", "taste-")
private val lists = setOf("custom", "quotes", "racks", "recent", "last", "longest", "ladder", "timer-receipt", "glass", "readingSand", "readingSky")

/** أفيها قراءة؟ إعدادات وحدها لا تُنقل. */
fun hasReading(j: JSONObject) = j.keys().asSequence().any { it.startsWith("min-") && j.optInt(it) > 0 } || (j.optJSONArray("custom")?.length() ?: 0) > 0 || (j.optJSONArray("quotes")?.length() ?: 0) > 0

/** أثر القراءة: من ترك قراءته منفصلة لا يُسأل عنها ثانية ما لم تزد. */
fun trace(j: JSONObject) = listOf(j.keys().asSequence().filter { it.startsWith("min-") }.sumOf { j.optInt(it) }, j.optJSONArray("custom")?.length() ?: 0, j.optJSONArray("quotes")?.length() ?: 0).joinToString("-")

/** ما يبقى لمن يقرأ بلا حساب بعد أن انتقلت القراءة: مظهر الصفحة وإعداداتها، لا وقت ولا كتب. */
fun emptied(guest: JSONObject) = JSONObject().apply {
    val gone = sums + marks + places + others
    guest.keys().forEach { k -> if (k !in totals && k !in lists && gone.none { k.startsWith(it) }) put(k, guest.get(k)) }
    put("hello", true)
}

private fun JSONObject.words(key: String) = optString(key).split(',').filter { it.isNotBlank() }
private fun JSONObject.done(book: String) = optInt("total-$book").let { if (it > 0) (optInt("pos-$book") + 1.0) / it else 0.0 }

/** [guest] يُضاف إلى [mine]: الوقت والصفحات تُجمع، والكتب تتحد، والموضع الأبعد يبقى، والإعدادات لصاحب الحساب. */
fun joined(mine: JSONObject, guest: JSONObject): JSONObject {
    val out = JSONObject(); mine.keys().forEach { out.put(it, mine.get(it)) }
    for (k in guest.keys()) when {
        k in totals || sums.any { k.startsWith(it) } -> out.put(k, (mine.optInt(k) + guest.optInt(k)).let { if (k.startsWith("min-")) it.coerceAtMost(1440) else it })
        k == "longest" || k.startsWith("long-") -> out.put(k, maxOf(mine.optInt(k), guest.optInt(k)))
        k == "hello" || k == "taste-asked" || marks.any { k.startsWith(it) } -> out.put(k, mine.optBoolean(k) || guest.optBoolean(k))
        places.any { k.startsWith(it) } -> {
            val book = k.substringAfter('-')
            if (!mine.has("pos-$book") || guest.done(book) > mine.done(book)) places.forEach { p -> if (guest.has(p + book)) out.put(p + book, guest.get(p + book)) else out.remove(p + book) }
        }
        k.startsWith("marks-") -> out.put(k, (mine.words(k) + guest.words(k)).mapNotNull { it.toIntOrNull() }.toSortedSet().toList().takeLast(100).joinToString(","))
        k.startsWith("note-") -> {
            val a = mine.optString(k); val b = guest.optString(k)
            out.put(k, if (a.isBlank()) b else if (b.isBlank() || b in a) a else "$a\n$b")
        }
        k == "recent" -> out.put(k, (guest.words(k) + mine.words(k)).distinct().take(16).joinToString(","))
        k == "last" -> out.put(k, guest.optString(k).ifBlank { mine.optString(k) })
        k == "custom" -> { val a = arr(mine.optJSONArray(k)); out.put(k, JSONArray(a + arr(guest.optJSONArray(k)).filter { b -> a.none { it.optString("id") == b.optString("id") } })) }
        k == "quotes" -> { val a = arr(mine.optJSONArray(k)); out.put(k, JSONArray((arr(guest.optJSONArray(k)).filter { b -> a.none { it.optString("i") == b.optString("i") } } + a).take(500))) }
        k == "racks" -> {
            val a = arr(mine.optJSONArray(k)); val b = arr(guest.optJSONArray(k))
            fun books(r: JSONObject?) = r?.optJSONArray("b")?.let { x -> List(x.length()) { x.getString(it) } }.orEmpty()
            val same = a.map { r -> obj("n" to r.optString("n"), "b" to JSONArray((books(r) + books(b.find { it.optString("n") == r.optString("n") })).distinct().takeLast(200))) }
            out.put(k, JSONArray((same + b.filter { r -> a.none { it.optString("n") == r.optString("n") } }).take(30)))
        }
        k.startsWith("taste-") -> if (!Taste.of(mine).told) out.put(k, guest.get(k))
        !mine.has(k) -> out.put(k, guest.get(k))
    }
    return out
}

/** حسابه فيه قراءة من قبل، وقرأ هنا قبل الدخول: لا يُضاف شيء إلا برضاه. */
@Composable
fun ArrivalSheet(guest: JSONObject) {
    val s = lib
    val minutes = guest.keys().asSequence().filter { it.startsWith("min-") }.sumOf { guest.optInt(it) }
    val books = guest.optJSONArray("custom")?.length() ?: 0
    val read = when {
        minutes > 0 && books > 0 -> "قرأت ${minutesWord(minutes).bent()}، وعلى رفّك ${booksWord(books)}"
        minutes > 0 -> "قرأت " + minutesWord(minutes).bent()
        books > 0 -> "كان على رفّك " + booksWord(books)
        else -> "حفظت مقتطفات"
    }
    Sheet("قراءتك قبل الدخول", { s.keepApart() }) {
        Txt("على هذا الهاتف وقبل دخولك $read. أنضيفها إلى حسابك؟", 16)
        Big("أضفها إلى حسابي", I.Check) { s.adopt() }
        Big("اتركها منفصلة", kind = 1) { s.keepApart() }
        Txt("إن تركتها تجدها هنا حين تسجّل الخروج.", 13, P.muted)
    }
}
