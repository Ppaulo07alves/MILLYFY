package dev.lelonio.square.data

import dev.lelonio.square.data.Taste.Release
import dev.lelonio.square.playback.SmartQueue
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class TasteTest {
    private fun song(id: String, artist: String) = CatalogTrack(uri = "ytmusic:track:$id", name = id, artist = artist)

    @Test fun theSingersPlayedMostAndLatelyComeFirst() {
        val recent = listOf(song("1", "Aline"), song("2", "Gabriela"), song("3", "Gabriela")) +
            List(4) { song("x$it", "Jorge & Mateus") }.let { old -> List(30) { song("f$it", "") } + old }
        assertEquals(listOf("2", "1"), Taste.seeds(recent, 2).map { it.name })
    }

    @Test fun nothingPlayedNoSeeds() = assertEquals(emptyList<CatalogTrack>(), Taste.seeds(emptyList(), 3))

    private fun r(name: String, singer: Int, year: Int, place: Int = 0) = Release(name, name, singer, year, place)

    @Test fun newestAreOfTheseTwoYearsAndNoSingerFillsThem() {
        val all = listOf(r("old", 0, 2019), r("last", 1, 2025)) + List(5) { r("n$it", 0, 2026, it) }
        assertEquals(listOf("n0", "n1", "n2", "last"), Taste.newest(all, 2026, 12))
    }

    @Test fun classicsTakeTurnsOldestFirst() {
        val all = listOf(r("a05", 0, 2005), r("a99", 0, 1999), r("b10", 1, 2010), r("b24", 1, 2024))
        assertEquals(listOf("a99", "b10", "a05"), Taste.classics(all, 2026, 12))
    }

    @Test fun aSongByItselfGoesOnEvenWithTheQueueRepeating() {
        assertTrue(SmartQueue.carriesOn(repeatOne = false, repeatAll = true, chosen = 1))
        assertFalse(SmartQueue.carriesOn(repeatOne = false, repeatAll = true, chosen = 12))
        assertTrue(SmartQueue.carriesOn(repeatOne = false, repeatAll = false, chosen = 12))
        assertFalse(SmartQueue.carriesOn(repeatOne = true, repeatAll = false, chosen = 1))
    }
}
