package app.waqti.thameen

import org.junit.Assert.*
import org.junit.Test

class ShamelaTest {
    private fun read(n: String) = javaClass.getResourceAsStream("/$n")!!.bufferedReader().use { it.readText() }

    @Test fun cardOfBukhari() {
        val c = Shamela.buildCard(read("book.html"), read("first.html"))
        assertEquals(11208, c.getInt("pages"))
        assertTrue(c.getString("about").startsWith("الكتاب: صحيح البخاري"))
        assertFalse(c.getString("about").contains("<"))
        val toc = arr(c.getJSONArray("toc"))
        assertTrue(toc.size > 60)
        assertEquals("كتاب الإيمان", toc[3].getString("t")); assertEquals(17, toc[3].getInt("p")); assertEquals(5, toc[3].getInt("b"))
        assertEquals(10, c.getJSONArray("vols").length())
    }

    @Test fun stylesAndFootnotes() {
        val html = "<p><span class=\"c4\">[الشَّرْحُ]</span><a href=\"#p\" class=\"btn_tag btn\"><span class=\"fa\"></span></a></p>" +
            "<p><span id=\"p3\" class=\"anchor\"></span><span class=\"c5\">قَالَ:</span> حدثنا <a href=\"x\">أبي </a>قال <span class=\"c2\">«أيّ <span class=\"c5\">قال:</span> خير»</span> &amp; كفى</p><hr><p class=\"hamesh\">(١) أولى<br />(٢) ثانية</p>"
        val p = Shamela.paragraphs(html)
        assertEquals(listOf("[الشَّرْحُ]", "قَالَ: حدثنا أبي قال «أيّ قال: خير» & كفى", "(١) أولى", "(٢) ثانية"), p.map { it.text })
        assertTrue(p[0].head); assertFalse(p[1].foot); assertTrue(p[2].foot && p[3].foot)
        val q = p[1].spans.first { it.kind == "c2" }
        assertEquals("«أيّ قال: خير»", p[1].text.substring(q.from, q.to))
        assertEquals("[الشرح]", Shamela.paragraphs(html, false)[0].text)
    }

    @Test fun searchResults() {
        val html = "<article class=\"srch-result\"><div class=\"srch-result-title\"><a href=\"https://shamela.ws/book/660/9165\"><b><span class=\"text-primaryy\">فتح القريب</span></b> <span class=\"text-gray\">[الفيومي]</span></a> <span class=\"text-gray srch-page-ref\">(ج 13، ص 229)</span></div><p class=\"srch-snippet\"> <span class=\"srch-snippet-text\">يعظه: <em>اغتنم</em> <em>خمسا</em> قبل</span> <button type=\"button\">عرض</button></p></article>"
        val h = Shamela.results(html).hits.single()
        assertEquals(660, h.book); assertEquals(9165, h.page); assertEquals("الفيومي", h.author); assertEquals("ج ١٣، ص ٢٢٩", h.place)
        assertEquals("يعظه: اغتنم خمسا قبل", h.parts.joinToString("") { it.first })
        assertEquals(listOf("اغتنم", "خمسا"), h.parts.filter { it.second }.map { it.first })
    }

    @Test fun words() {
        assertEquals("رحله ابن بطوطه", normalize("رِحلة ابن بطّوطة"))
        assertEquals(7, century(676)); assertEquals(1, century(100)); assertEquals(0, century(0))
        assertEquals("٣ أيام", daysWord(3)); assertEquals("١١ يومًا", daysWord(11))
    }

    @Test fun aSlipOfTheFingerStillFinds() {
        assertEquals(1, apart("خاطر", "خاطؤ", 2)); assertEquals(1, apart("النووي", "النوري", 2)); assertEquals(1, apart("سيرة", "سرية", 2)); assertEquals(3, apart("كتاب", "رحلة", 2))
        val keys = listOf("صيد الخاطر ابن الجوزي", "رياض الصالحين النووي", "فتح الباري ابن حجر", "الرحيق المختوم المباركفوري").map(::normalize)
        assertEquals(listOf(0), nearKeys(keys, "صيد الخاطرر", 5)); assertEquals(listOf(1), nearKeys(keys, "رياض الصلحين", 5)); assertEquals(listOf(3), nearKeys(keys, "الرحيق المختم", 5))
        assertEquals(emptyList<Int>(), nearKeys(keys, "طبخ", 5)); assertEquals(emptyList<Int>(), nearKeys(keys, " ", 5))
    }
}
