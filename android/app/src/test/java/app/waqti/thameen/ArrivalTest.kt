package app.waqti.thameen

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

/** ما قُرئ بلا حساب ينتقل إلى الحساب كاملًا، ولا يُحسب مرتين. المثال نفسه في اختبارات الآيفون. */
class ArrivalTest {
    private val mine = """{"bonus":10,"cat-23":20,"custom":[{"id":"sh-1","title":"أ"},{"id":"sh-3","title":"ج"}],"done-sh-2":true,"goal":30,"hello":true,"last":"sh-1","long-2026-12-28":15,"longest":900,"marks-sh-1":"3,9","min-2026-12-01":20,"min-2026-12-02":1400,"note-sh-1":"أولى","pg-2026-12-01":8,"pos-sh-1":10,"pos-sh-3":50,"quotes":[{"b":"sh-1","i":"a","p":3,"q":0,"x":"نص"}],"racks":[{"b":["sh-1"],"n":"رفّي"}],"recent":"sh-1,sh-3","saved-sh-1":true,"spot-sh-1":{"p":10,"q":2},"taste-asked":true,"taste-likes":"2","theme":1,"total-sh-1":100,"total-sh-3":100}"""
    private val guest = """{"bonus":5,"cat-23":25,"custom":[{"id":"sh-1","title":"أ"},{"id":"pdf-9","title":"ملفي"},{"id":"sh-4","title":"د"}],"done-sh-1":false,"glass":3,"goal":20,"goals":1,"hello":true,"last":"pdf-9","long-2026-12-28":22,"longest":600,"marks-sh-1":"2,9","min-2026-12-02":60,"min-2026-12-03":25,"note-sh-1":"ثانية","note-sh-4":"رابعة","own-g1":true,"pg-2026-12-03":9,"plan-sh-4":{"d":10,"s":"2026-12-28","t":99},"pos-pdf-9":4,"pos-sh-1":40,"pos-sh-3":20,"quest-2026-12-28-0":true,"quotes":[{"b":"sh-4","i":"b","p":7,"q":1,"x":"آخر"},{"b":"sh-1","i":"a","p":3,"q":0,"x":"نص"}],"racks":[{"b":["sh-4","sh-1"],"n":"رفّي"},{"b":["pdf-9"],"n":"ثانٍ"}],"recent":"pdf-9,sh-1","rustle":0,"saved-sh-4":true,"spot-sh-3":{"p":20,"q":0},"taste-likes":"5","taste-reader":1,"theme":2,"total-pdf-9":12,"total-sh-1":100,"total-sh-3":100}"""
    private val both = """{"bonus":15,"cat-23":45,"custom":[{"id":"sh-1","title":"أ"},{"id":"sh-3","title":"ج"},{"id":"pdf-9","title":"ملفي"},{"id":"sh-4","title":"د"}],"done-sh-1":false,"done-sh-2":true,"glass":3,"goal":30,"goals":1,"hello":true,"last":"pdf-9","long-2026-12-28":22,"longest":900,"marks-sh-1":"2,3,9","min-2026-12-01":20,"min-2026-12-02":1440,"min-2026-12-03":25,"note-sh-1":"أولى\nثانية","note-sh-4":"رابعة","own-g1":true,"pg-2026-12-01":8,"pg-2026-12-03":9,"plan-sh-4":{"d":10,"s":"2026-12-28","t":99},"pos-pdf-9":4,"pos-sh-1":40,"pos-sh-3":50,"quest-2026-12-28-0":true,"quotes":[{"b":"sh-4","i":"b","p":7,"q":1,"x":"آخر"},{"b":"sh-1","i":"a","p":3,"q":0,"x":"نص"}],"racks":[{"b":["sh-1","sh-4"],"n":"رفّي"},{"b":["pdf-9"],"n":"ثانٍ"}],"recent":"pdf-9,sh-1,sh-3","rustle":0,"saved-sh-1":true,"saved-sh-4":true,"taste-asked":true,"taste-likes":"2","theme":1,"total-pdf-9":12,"total-sh-1":100,"total-sh-3":100}"""
    /** المفاتيح مرتّبة، فيُقارن المضمون وحده. */
    private fun flat(v: Any?): String = when (v) {
        is JSONObject -> v.keys().asSequence().sorted().joinToString(",", "{", "}") { it + ":" + flat(v.get(it)) }
        is JSONArray -> (0 until v.length()).joinToString(",", "[", "]") { flat(v.get(it)) }
        else -> v.toString()
    }

    @Test fun twoShelvesBecomeOne() = assertEquals(flat(JSONObject(both)), flat(joined(JSONObject(mine), JSONObject(guest))))

    @Test fun aNewAccountReceivesEverything() = assertEquals(flat(JSONObject(guest)), flat(joined(JSONObject(), JSONObject(guest))))

    @Test fun nothingIsLeftToBeCountedAgain() {
        val left = emptied(JSONObject(guest))
        assertEquals(flat(JSONObject("""{"goal":20,"hello":true,"rustle":0,"theme":2}""")), flat(left))
        assertFalse(hasReading(left)); assertTrue(hasReading(JSONObject(guest)))
        assertEquals(flat(JSONObject(both)), flat(joined(JSONObject(both), left)))
        assertEquals("85-3-2", trace(JSONObject(guest)))
    }
}
