package app.waqti.thameen

import org.junit.Assert.*
import org.junit.Test

class ReaderToolsTest {
    @Test fun questionContextSurvivesCosmeticCleanup() {
        fun key(s: String, deep: Boolean = false) = requestId(question(s, deep = deep))
        assertEquals(key("ما   معنى البلاغة؟"), key("ما معنى البلاغة"))
        assertNotEquals(key("ما معنى البِر؟"), key("ما معنى البَر؟"))
        assertNotEquals(key("عام ١٤٠٠"), key("عام ١٤٢٠"))
        assertNotEquals(key("هل يجوز"), key("هل يجوز", true))
        val b = Book("sh-1", "كتاب", "مؤلف")
        assertNotEquals(requestId(question("", "summary", b=b, page=2)), requestId(question("", "summary", b=b, page=3)))
    }
    @Test fun localSearchPreservesOriginalOffsets() {
        val text = "   مِن أَجْمَلِ فُصُولِ الكِتَابِ ١٤٠٠"
        assertEquals("أَجْمَلِ فُصُولِ", text.substring(printedMatch(text,normalize("اجمل فصول"))!!))
        assertEquals("١٤٠٠", text.substring(printedMatch(text,"١٤٠٠")!!))
        assertNull(printedMatch(text, "١٤١٠"))
        assertNull(printedMatch(text, ""))
    }
    @Test fun twoHitsInOneParagraph() {
        val text = "  في   الكِتابِ، في الكتاب"
        assertEquals(listOf("في   الكِتابِ","في الكتاب"), printedMatches(text,searchKey("في الكتاب")).map { text.substring(it) }.toList())
        assertTrue(printedMatches(text, " ").none())
    }
    @Test fun paperPresetValidation() {
        val values = listOf(3, 1, 22, 19, 22, 0)
        assertEquals(values, paperValues(values)!!.values.toList())
        assertNull(paperValues(values.dropLast(1)))
        assertNull(paperValues(listOf(4, 1, 88, 0, -5, 1)))
    }
    @Test fun notebookExportsInReadingOrder() {
        val first = obj("p" to 0, "x" to "الأول", "k" to "تعليق")
        val last = obj("p" to 4, "x" to "الأخير")
        val export = notebookText(Book("txt-a","عنوان","كاتب"),"فائدة",listOf(last, first),listOf(1))
        assertTrue(export.indexOf("الأول") < export.indexOf("الأخير"))
        assertTrue(export.contains("تعليق"))
        assertTrue(export.contains("فائدة"))
        assertTrue(export.contains("الفواصل"))
    }
}
