package app.waqti.thameen

import org.json.JSONObject

/** A discovery result, never an answer inferred from a similar question. Original text stays intact. */
internal data class RecallHit(
    val title: String,
    val excerpt: String,
    val score: Int,
    val mark: JSONObject? = null,
    val saved: JSONObject? = null,
    val exact: Boolean = false
)

/** Light Arabic matching for this profile's bookmarks and checked evidence. No API or model. */
internal object ReadingRecall {
    private val symbols = Regex("[^\\p{L}\\p{N}]+")
    private val stops = setOf("من","في","عن","ما","ماذا","كيف","لماذا","متي","اين","اي","هل","الي","علي","هذا","هذه","ذلك","هو","هي","لي","كان","كانت","ان","اذ","بين","ثم","مع","ماهو","ماهي","قال","اشرح","لم","لن","لا","ولا","الا","غير","ليس")
    private val negative = setOf("لم","لن","لا","ولا","فلا","ليس","ليست","الا","غير","دون","ولم")
    private val prefixes = listOf("وال","فال","بال","كال","لل","ال")
    private fun folded(text:String) = symbols.replace(buildString {
        for(c in normalize(text)) append(if (c.isDigit()) c.digitToIntOrNull()?.digitToChar() ?: c else c)
    }," ").trim()

    private fun root(word:String): String {
        if (word.length < 5 || word.any(Char::isDigit)) return word
        val prefix = prefixes.firstOrNull { word.length-it.length >= 3 && word.startsWith(it) }
        return if (prefix != null) word.drop(prefix.length) else word
    }

    private fun keys(text:String) = text.split(' ').asSequence()
        .filter { it !in stops && (it.length > 1 || it.firstOrNull()?.isDigit()==true) }
        .map(::root).distinct().toList()

    private class Needle(text:String) {
        private val phrase = folded(text)
        private val words = keys(phrase).take(12)
        private val digits = phrase.split(' ').filter { it.any(Char::isDigit) }
        private val polarity = phrase.split(' ').filter { it in negative }
        val available = phrase.length >= 2 && words.isNotEmpty()
        fun score(text: String, title: Boolean = false): Int {
            if (!available || text.isBlank()) return 0
            val plain = folded(text.take(1260))
            val all = plain.split(' ')
            if (!all.containsAll(digits)) return 0
            // A question with reversed polarity should never look like a saved answer.
            if (title && polarity != all.filter { it in negative }) return 0
            if (!title && polarity.isNotEmpty() && !all.containsAll(polarity)) return 0
            if (plain == phrase) return 140
            if (" $plain ".contains(" $phrase ")) return 105
            val index = keys(plain)
            var count = 0
            var close = 0
            var previous = -10
            for (word in words) {
                val k = index.indexOfFirst { token ->
                    token == word || word.length >= 4 && !word.any(Char::isDigit) && token.startsWith(word) && token.length <= word.length+2
                }
                if (k >= 0) { count++; if (k == previous+1) close++; previous = k }
            }
            if (count == 0 || (words.size > 1 && count < 2) || count * 3 < words.size * 2) return 0
            return 76 * count / words.size + minOf(12, close * 4)
        }
    }

    fun find(query:String, source:JSONObject, history:List<JSONObject>, quotes:List<JSONObject>, only:String? = null, hall:Int=0):List<RecallHit> {
        val needle = Needle(query)
        val id = requestId(source)
        val results = mutableListOf<RecallHit>()
        val seen = mutableSetOf<String>()
        for (entry in history.take(60)) {
            val q = entry.optJSONObject("q") ?: continue
            val r = entry.optJSONObject("r") ?: continue
            if (r.optBoolean("none") || r.optBoolean("plain")) continue
            val exact = id == entry.optString("i").ifEmpty { requestId(q) }
            if (!exact && (hall > 0 || !needle.available)) continue
            val scoped = q.optJSONObject("scope")?.optJSONArray("books")?.optInt(0) ?: 0
            val question = q.optString("q")
            val sameBook = only == null || scoped > 0 && only == "sh-$scoped" || q.optString("_book") == only
            val score = if (sameBook) needle.score(question, true) else 0
            var best = 0
            var excerpt = ""
            var name = ""
            val points = r.optJSONArray("points")
            for (i in 0 until minOf(12, points?.length() ?: 0)) {
                val citations = points?.optJSONObject(i)?.optJSONArray("cites") ?: continue
                for (j in 0 until minOf(4,citations.length())) {
                    val c = citations.optJSONObject(j) ?: continue
                    val book = c.optInt("b")
                    if (only != null && only != "sh-$book" && !(book == 0 && q.optString("_book") == only)) continue
                    val quote = c.optString("quote")
                    val rank = needle.score(quote)
                    if (rank > best) { best = rank; excerpt = quote; name = c.optString("title") }
                }
            }
            if (!exact && best == 0 && score == 0) continue
            val label = question.ifBlank { name.ifBlank { q.optString("title","جواب محفوظ") } }
            val line = excerpt.ifBlank { r.optString("lead").ifBlank { points?.optJSONObject(0)?.optString("text").orEmpty() } }
            if (!seen.add("r|" + (line.ifBlank { label })) && !exact) continue
            results.add(RecallHit(label,line,if (exact) 500 else maxOf(score + 9,best),saved=entry,exact=exact))
        }
        if (hall == 0 && needle.available) for (q in quotes.take(160)) {
            if (only != null && q.optString("b") != only) continue
            val excerpt = q.optString("x")
            val score = maxOf(needle.score(excerpt),needle.score(q.optString("k")) - 5)
            if (score > 0 && seen.add("m|$excerpt")) results.add(RecallHit(q.optString("t"),excerpt,score+4,mark=q))
        }
        return results.sortedByDescending { it.score }.take(3)
    }
}
