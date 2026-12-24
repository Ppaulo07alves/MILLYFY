package dev.lelonio.square.playback

import dev.lelonio.square.data.CatalogArtist
import dev.lelonio.square.data.CatalogTrack
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class SmartQueueTest {

    private fun song(id: String, singer: String, name: String = "Song $id", uri: String? = singer) = CatalogTrack(
        uri = "ytmusic:track:$id",
        name = name,
        artist = singer,
        artistUri = uri,
        artists = listOf(CatalogArtist(singer, uri)),
    )

    private val chosen = song("0", "Ana Castela")
    private val hers = (1..30).map { song("a$it", "Ana Castela") }
    private val sertanejo = (1..30).map { song("s$it", "Cantor $it") }

    @Test
    fun `the same singer first, then the related ones`() {
        val next = SmartQueue.next(chosen, emptyList(), listOf(chosen), hers, sertanejo)
        assertEquals(SmartQueue.BATCH, next.size)
        assertTrue(next.take(SmartQueue.SAME_ARTIST).all { it.artist == "Ana Castela" })
        assertTrue(next.drop(SmartQueue.SAME_ARTIST).none { it.artist == "Ana Castela" })
    }

    @Test
    fun `asked again, goes on with the related ones and repeats nothing`() {
        val first = SmartQueue.next(chosen, emptyList(), listOf(chosen), hers, sertanejo)
        val second = SmartQueue.next(chosen, first, listOf(chosen) + first, hers, sertanejo)
        assertTrue(second.isNotEmpty())
        assertTrue(second.none { it.artist == "Ana Castela" })
        assertTrue(second.none { it in first })
    }

    @Test
    fun `with no page for the singer, their songs in the radio come first`() {
        val radio = listOf(sertanejo[0], hers[0], sertanejo[1], hers[1])
        val next = SmartQueue.next(chosen, emptyList(), listOf(chosen), emptyList(), radio)
        assertEquals(listOf(hers[0], hers[1], sertanejo[0], sertanejo[1]), next)
    }

    @Test
    fun `the same song uploaded twice plays once`() {
        val again = song("x", "Ana Castela", name = "Song 0 (Ao Vivo)")
        val next = SmartQueue.next(chosen, emptyList(), listOf(chosen), listOf(again, hers[0]), emptyList())
        assertEquals(listOf(hers[0]), next)
    }

    @Test
    fun `a singer is known by name when the address is missing`() {
        val nameless = song("1", "Ana Castela", uri = null)
        assertTrue(SmartQueue.sameArtist(nameless, song("2", "ana castela", uri = null)))
        assertTrue(SmartQueue.sameArtist(nameless, song("2", "Zé Felipe, Ana Castela", uri = null)))
        assertFalse(SmartQueue.sameArtist(nameless, song("2", "Ana", uri = null)))
    }

    @Test
    fun `a duo is one singer`() {
        val duo = song("1", "Jorge & Mateus", uri = null)
        assertEquals("Jorge & Mateus", SmartQueue.mainArtist(duo))
        assertFalse(SmartQueue.sameArtist(duo, song("2", "Mateus", uri = null)))
    }

    @Test
    fun `nothing to add when nothing was found`() {
        assertTrue(SmartQueue.next(chosen, emptyList(), listOf(chosen), emptyList(), emptyList()).isEmpty())
    }
}
