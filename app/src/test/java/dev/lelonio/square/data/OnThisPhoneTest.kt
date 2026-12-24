package dev.lelonio.square.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class OnThisPhoneTest {

    private fun song(id: String) = CatalogTrack(uri = "ytmusic:track:$id", name = id, artist = "")

    private val played = listOf(song("a"), song("b"), song("c"), song("d"))
    private val downloaded = setOf("ytmusic:track:b", "ytmusic:track:d")

    @Test
    fun `offline only what is on the phone is listed, in the same order`() {
        assertEquals(listOf("b", "d"), OnThisPhone.reachable(played, true, downloaded).map { it.name })
    }

    @Test
    fun `back online everything played is listed again`() {
        assertEquals(played, OnThisPhone.reachable(played, false, downloaded))
    }

    @Test
    fun `a song that is not here never starts another`() {
        val here = OnThisPhone.reachable(played, true, downloaded)
        assertNull(OnThisPhone.startOf(played, 2, here))
        assertEquals(1, OnThisPhone.startOf(played, 3, here))
        assertNull(OnThisPhone.startOf(listOf(song("a")), 0, emptyList()))
    }

    @Test
    fun `playing a whole list starts with the first song that is here`() {
        assertEquals(0, OnThisPhone.startOf(played, 0, OnThisPhone.reachable(played, true, downloaded)))
    }
}
