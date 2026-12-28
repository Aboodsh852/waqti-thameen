package app.waqti.thameen

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class RecallTest {
    @Test fun legacyFatwaCanOnlyBeSupplementary() {
        val source = obj("of" to "fatwa", "quote" to "نص محفوظ")
        val raw = obj("lead" to "نص محفوظ", "level" to "sure", "from" to source)
        val shown = Reply(raw)
        assertEquals("books",shown.level)
        assertNull(shown.from)
        assertEquals("fatwa",shown.points.single().kind)
        assertEquals("sure",raw.optString("level"))
        for (c in listOf(obj("at" to "فتوى ١١٩١"),obj("author" to "إسلام ويب"),obj("b" to 27107))) {
            val old = Reply(obj("level" to "sure","from" to c,"lead" to "نص محفوظ"))
            assertNull(old.from)
            assertEquals("fatwa",old.points.single().kind)
        }
    }
    private fun saved(ask:String, evidence:String, book:Int=81, deep:Boolean=false):JSONObject {
        val q=question(ask,deep=deep)
        val cite=obj("b" to book,"p" to 3,"title" to "دفتر القراءة", "quote" to evidence)
        val point=obj("text" to "من كلام المؤلف", "cites" to JSONArray().put(cite))
        return obj("i" to requestId(q),"q" to q, "r" to obj("points" to JSONArray().put(point)))
    }
    @Test fun exactIsFirstAndOnlyPresentationIsNormalized() {
        val a=saved("ما قيمة الوقت؟","للوقت شأن عظيم")
        val b=saved("كيف أحسن القراءة؟","قيمة الوقت في القراءة")
        val query="ما قيمة الوقت"
        val list=ReadingRecall.find(query,question(query),listOf(b,a),emptyList())
        assertTrue(list.first().exact)
        assertSame(a,list.first().saved)
        val deep=ReadingRecall.find(query,question(query,deep=true),listOf(a),emptyList())
        assertFalse(deep.first().exact)
        assertNotEquals(requestId(question("فهم ٧ أيام")),requestId(question("فهم ٨ أيام")))
        assertNotEquals(requestId(question("هل أفهم")),requestId(question("هل لا أفهم")))
    }

    @Test fun originalEvidenceRetainsVowelsAndLinks() {
        val line="وهذه فَائِدَةٌ من كِتابِ الأَدَبِ."
        val q=saved("ماذا وجدت في الفصل؟",line)
        val v=ReadingRecall.find("فائدة كتاب الادب",question("فائدة كتاب الادب"),listOf(q),emptyList())
        assertEquals(line,v.single().excerpt)
        assertSame(q,v.single().saved)
        assertFalse(v.single().exact)
    }

    @Test fun scopesProtectAgainstCrossBookSuggestions() {
        val a=saved("أين أجد الدرس؟","حفظ الوقت غاية",81)
        val q=question("حفظ الوقت")
        assertTrue(ReadingRecall.find("حفظ الوقت",q,listOf(a),emptyList(),only="sh-11").isEmpty())
        assertTrue(ReadingRecall.find("حفظ الوقت",q,listOf(a),emptyList(),hall=2).isEmpty())
        assertEquals(1,ReadingRecall.find("حفظ الوقت",q,listOf(a),emptyList(),only="sh-81").size)
    }

    @Test fun marksAndTheirNotesAreLocalEvidence() {
        val mark=obj("t" to "على مهل","x" to "أضيء أول مصباح في الطريق", "k" to "أهمية وقت الصباح","b" to "txt-book", "p" to 4)
        val q=question("وقت الصباح")
        val items=ReadingRecall.find("وقت الصباح",q,emptyList(),listOf(mark,mark))
        assertSame(mark,items.single().mark)
        assertEquals("أضيء أول مصباح في الطريق",items.single().excerpt)
        assertTrue(ReadingRecall.find("وقت الصباح",q,emptyList(),listOf(mark),"txt-other").isEmpty())
        assertTrue(ReadingRecall.find("ما معنى الضوء",q,emptyList(),listOf(mark)).isEmpty())
    }

    @Test fun missesDoNotAppearAndDigitsMustMatch() {
        val a=saved("لماذا أقرأ؟","كان يقرأ ٢٧ صفحة في اليوم")
        assertEquals(1,ReadingRecall.find("٢٧ صفحة",question("٢٧ صفحة"),listOf(a),emptyList()).size)
        assertTrue(ReadingRecall.find("37 صفحة",question("37 صفحة"),listOf(a),emptyList()).isEmpty())
        a.getJSONObject("r").put("none",true)
        assertTrue(ReadingRecall.find("٢٧ صفحة",question("٢٧ صفحة"),listOf(a),emptyList()).isEmpty())
    }
}
