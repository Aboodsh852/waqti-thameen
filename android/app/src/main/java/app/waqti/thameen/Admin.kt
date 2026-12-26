package app.waqti.thameen

import androidx.compose.foundation.layout.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.*
import kotlinx.coroutines.CancellationException
import org.json.JSONObject
import java.time.LocalDate

@Composable
fun Dashboard(book: Book?, first: Int = 0) {
    val s = lib
    val n = nav
    var update by remember { mutableIntStateOf(0) }
    var data by remember { mutableStateOf<JSONObject?>(null) }
    var error by remember { mutableStateOf("") }
    var tab by rememberSaveable { mutableIntStateOf(if (book == null) first.coerceIn(0, 3) else 1) }
    var confirm by remember { mutableStateOf<JSONObject?>(null) }
    var path by remember { mutableStateOf("") }
    var title by remember { mutableStateOf("") }
    fun ask(text: String, endpoint: String, input: JSONObject) { title = text; path = endpoint; confirm = input }
    LaunchedEffect(update) {
        if (!s.admin) return@LaunchedEffect
        error = ""
        try { data = request("admin", token = s.token) } catch (e: CancellationException) { throw e } catch (e: Exception) { error = message(e) }
    }
    Page("إدارة المبادرة", extra = { Round(I.Refresh, "حدّث", androidx.compose.ui.graphics.Color.White, androidx.compose.ui.graphics.Color.White.copy(.13f)) { update++ } }) {
        val j = data
        if (!s.admin) Txt("هذه الصفحة لمدير المبادرة.")
        else if (error != "") Oops(error) { update++ }
        else if (j == null) Wait("نجمع الأرقام")
        else {
            Chips(listOf("الأرقام", "مجلس جديد", "المجالس", "البلاغات"), tab) { tab = it }
            when (tab) {
                0 -> {
                    val m = j.getJSONObject("metrics")
                    listOf("members" to "حسابات", "today" to "قرؤوا اليوم", "active" to "قرؤوا هذا الأسبوع", "fresh" to "حسابات جديدة هذا الأسبوع", "minutes" to "دقائق مسجّلة", "completed" to "كتب خُتمت", "books" to "كتب فُتحت", "answers" to "إجابات اليوم", "posts" to "مشاركات", "reports" to "بلاغات").chunked(2).forEach { line ->
                        Row(fill, Arrangement.spacedBy(12.dp)) { line.forEach { (k, v) -> Tile(Modifier.weight(1f), gap = 2) { Txt(ar(m.optLong(k)), 25, P.link, true); Txt(v, 14, P.muted) } } }
                    }
                    val quiz = arr(j.optJSONArray("quiz"))
                    val today = LocalDate.parse(j.getString("today"))
                    Tile {
                        Txt("سؤال اليوم خلال الأسبوع", 16, P.ink, true)
                        val high = quiz.maxOfOrNull { it.optInt("count") }?.coerceAtLeast(1) ?: 1
                        (6L downTo 0L).forEach { i ->
                            val d = today.minusDays(i).toString()
                            val c = quiz.find { it.optString("day") == d }?.optInt("count") ?: 0
                            Row(fill, Arrangement.spacedBy(12.dp), androidx.compose.ui.Alignment.CenterVertically) { Txt(ar(d.takeLast(2).toInt()) + " " + monthName(d).substringBeforeLast(' '), 13, P.muted, lines = 1, mod = Modifier.width(96.dp)); Box(Modifier.weight(1f)) { Meter(c.toFloat() / high) }; Txt(ar(c), 14, P.link, true) }
                        }
                    }
                    j.optJSONObject("asks")?.let { a ->
                        val days = arr(a.optJSONArray("days"))
                        val week = days.sumOf { it.optInt("count") }
                        Tile {
                            Txt("«اسأل الكتب» خلال الأسبوع", 16, P.ink, true)
                            Txt("${ar(week)} من الأسئلة، منها ${ar(days.find { it.optString("day") == today.toString() }?.optInt("count") ?: 0)} اليوم", 14, P.muted)
                            val top = days.maxOfOrNull { it.optInt("count") }?.coerceAtLeast(1) ?: 1
                            (6L downTo 0L).forEach { i ->
                                val d = today.minusDays(i).toString()
                                val c = days.find { it.optString("day") == d }?.optInt("count") ?: 0
                                Row(fill, Arrangement.spacedBy(12.dp), androidx.compose.ui.Alignment.CenterVertically) { Txt(ar(d.takeLast(2).toInt()) + " " + monthName(d).substringBeforeLast(' '), 13, P.muted, lines = 1, mod = Modifier.width(96.dp)); Box(Modifier.weight(1f)) { Meter(c.toFloat() / top) }; Txt(ar(c), 14, P.link, true) }
                            }
                            listOf("sure" to "أجوبة جازمة", "books" to "مواضع من الكتب بلا جزم", "none" to "لم يوجد لها جواب", "failed" to "تعطّلت").forEach { (k, v) ->
                                Row(fill, Arrangement.SpaceBetween) { Txt(v, 14, P.muted); Txt(ar(a.optInt(k)), 15, P.link, true) }
                            }
                            Txt("استُهلك ${ar(a.optInt("spent"))}٪ من حدّ الخادم اليوم. والكلفة التقديرية لهذا الأسبوع ${ar("%.2f".format(java.util.Locale.ROOT, a.optInt("cents") / 100f).replace('.', '٫'))} دولار.", 13, P.muted)
                        }
                    }
                    Txt("الأرقام من آخر مزامنة للحسابات. لا تظهر هنا أسماء القرّاء ولا ملاحظاتهم.", 13, P.muted)
                }
                1 -> NewMajlis(book, j.getString("today"))
                2 -> {
                    val plans = arr(j.optJSONArray("plans"))
                    if (plans.isEmpty()) Txt("لم يُعقد مجلس بعد.", 15, P.muted)
                    plans.forEach { p ->
                        Tile(act = { n.open("desk", text = p.getString("id")) }) {
                            Txt(p.getString("title"), 17, P.ink, true)
                            Txt("من ${ar(p.getString("start"))}، ${daysWord(p.getInt("parts"))}، الصفحات ${ar(p.getInt("first_page"))} – ${ar(p.getInt("last_page"))}", 14, P.muted)
                        }
                    }
                }
                else -> {
                    val flags = arr(j.optJSONArray("flags"))
                    val doubted = arr(j.optJSONObject("asks")?.optJSONArray("flagged"))
                    if (flags.isEmpty() && doubted.isEmpty()) Txt("لا بلاغات تنتظرك.", 15, P.muted)
                    if (doubted.isNotEmpty()) Head("أجوبة أبلغ عنها القرّاء", 17)
                    doubted.forEach { a ->
                        Tile {
                            Txt(a.optString("q"), 15, P.link, true); Txt(a.optString("lead"), 16, lines = 8)
                            val why = mapOf("matter" to "ليس عن السؤال", "wrong" to "خطأ", "improper" to "غير لائق", "other" to "سبب آخر")
                            Txt("البلاغات: ${ar(a.optInt("flags"))}، ${a.optString("reasons").split(',').mapNotNull { why[it] }.joinToString("، ")}", 13, P.muted)
                            Row(fill, Arrangement.spacedBy(10.dp)) {
                                Big("سليم", mod = Modifier.weight(1f), kind = 1) { ask("إبقاء الجواب وإغلاق البلاغ؟", "admin/answer", obj("id" to a.getString("id"), "action" to "keep")) }
                                Big("أزله", mod = Modifier.weight(1f)) { ask("إزالة هذا الجواب، ليُبحث عنه من جديد إن سُئل؟", "admin/answer", obj("id" to a.getString("id"), "action" to "remove")) }
                            }
                        }
                    }
                    if (flags.isNotEmpty() && doubted.isNotEmpty()) Head("مشاركات أبلغ عنها القرّاء", 17)
                    flags.forEach { p ->
                        Tile {
                            Txt(p.getString("title"), 15, P.link, true); Txt(p.getString("body"), 16); Txt("البلاغات: ${ar(p.getInt("flags"))}", 13, P.muted)
                            Row(fill, Arrangement.spacedBy(10.dp)) {
                                Big("أبقِها", mod = Modifier.weight(1f), kind = 1) { ask("إبقاء المشاركة وإغلاق البلاغ؟", "admin/moderate", obj("id" to p.getString("id"), "action" to "keep")) }
                                Big("احذفها", mod = Modifier.weight(1f)) { ask("حذف المشاركة؟", "admin/moderate", obj("id" to p.getString("id"), "action" to "remove")) }
                            }
                            Txt("احذفها وأوقف كاتبها عن الكتابة", 14, P.amber, true, Modifier.press { ask("حذف المشاركة وإيقاف كاتبها؟", "admin/moderate", obj("id" to p.getString("id"), "action" to "mute")) }.padding(vertical = 6.dp))
                        }
                    }
                }
            }
        }
    }
    confirm?.let { payload ->
        Sheet("تأكيد", { confirm = null }) {
            Txt(title, 16)
            Big("أكّد", enabled = !s.busy) { s.runTask { confirm = null; request(path, payload, s.token); update++; s.notice = "تمّ" } }
            Big("تراجع", kind = 1) { confirm = null }
        }
    }
}
