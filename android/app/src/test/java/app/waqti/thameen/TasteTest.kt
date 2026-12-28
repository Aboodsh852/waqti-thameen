package app.waqti.thameen

import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import java.io.File

/** المقترحات توافق ما قاله القارئ، وهي نفسها في النظامين. */
class TasteTest {
    private val text = File("src/main/assets/picks.tsv").readText()
    private val all = choices(text)
    private val pages = File("src/main/assets/shamela.tsv").readLines().associate { it.split('\t').let { f -> f[0].toInt() to f[5].toInt() } }
    private fun time(c: Choice) = bookMinutes(pages.getValue(c.id))
    private fun offered(t: Taste, turn: Int) = suggest(all, t, turn, 8, ::time).map { it.id }

    @Test fun theListIsWhole() {
        assertEquals(text, File("../../ios/Content/picks.tsv").readText())
        assertEquals(text.trim().lines().size, all.size)
        assertEquals("no book twice", all.size, all.map { it.id }.toSet().size)
        for (c in all) assertTrue("${c.id} is in the library and its length is known", (pages[c.id] ?: 0) > 0 && c.line.length in 8..60)
        for (h in halls.indices) for (level in 1..3) assertTrue("hall $h, level $level", all.any { it.hall == h && it.level == level })
        assertEquals(halls.size, likings.size)
    }

    /** The same numbers stand in the iPhone's PlaceTests: the two apps offer the same books. */
    @Test fun bothAppsOfferTheSame() {
        assertEquals(listOf(11068, 20364, 26382, 21564, 5418, 9821, 6583, 7528), offered(Taste(setOf(2, 4), 1, 1), 6900))
        assertEquals(listOf(12096, 12997, 8180, 7564, 21719, 6465, 124336, 8642), offered(Taste(setOf(5, 6), 3, 2), 6900))
        assertEquals(listOf(17665, 22726, 12718, 12991, 1407, 9820, 13296, 38185), offered(Taste(setOf(), 1, 0), 6901))
    }

    @Test fun theOffersFitTheReader() {
        for (turn in 6900..6930) for (h in halls.indices) {
            val new = suggest(all, Taste(setOf(h), 1, 0), turn, 8, ::time)
            assertEquals(8, new.size)
            assertTrue("a beginner is not given dense books", new.none { it.level == 3 })
            assertEquals("his own field comes first", h, new.first().hall)
            assertTrue("short ones for who asked for them", suggest(all, Taste(setOf(h), 0, 1), turn, 4, ::time).all { lengthClass(time(it)) < 3 })
        }
        val two = suggest(all, Taste(setOf(2, 4), 2, 0), 6900, 8, ::time).map { it.hall }
        assertEquals("the fields take turns", 4, two.count { it == 2 })
        assertTrue("other books come with the days", (6900..6910).map { offered(Taste(setOf(3), 2, 0), it) }.toSet().size > 5)
        assertTrue(suggest(emptyList(), Taste(), 1, 8, ::time).isEmpty())
    }

    @Test fun whatIsKeptIsReadWithCare() {
        val t = Taste.of(JSONObject("""{"taste-likes":"2,4,9,x","taste-reader":7,"taste-span":"1"}"""))
        assertEquals(setOf(2, 4), t.likes); assertEquals(3, t.reader); assertEquals(1, t.span); assertTrue(t.told)
        assertFalse(Taste.of(JSONObject()).told)
        assertEquals("اخترناها من السيرة والتاريخ، والأدب واللغة", tasteSaid(t))
        assertEquals("اخترناها من ٤ مجالات تحبها", tasteSaid(Taste(setOf(0, 1, 2, 3))))
        assertEquals("كتب سهلة تبدأ بها", tasteSaid(Taste(reader = 1)))
    }
}
